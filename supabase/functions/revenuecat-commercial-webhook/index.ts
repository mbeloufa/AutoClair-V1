import { createClient } from "npm:@supabase/supabase-js@2";
import { commercialWebhookAction } from "../_shared/revenuecat_event_policy.ts";
import { authorized, listPurchases, matchEventPurchase, obj, string, subscriberFor, syncVerifiedPremium, uuidPattern, validTransaction, type Product } from "../_shared/revenuecat_commercial.ts";

const json=(status:number,body:unknown)=>new Response(JSON.stringify(body),{status,headers:{"Content-Type":"application/json","Cache-Control":"no-store"}});
const columns="code,kind,active,store_product_id,revenuecat_product_id";
const subscriptionEvents=new Set(["INITIAL_PURCHASE","RENEWAL","CANCELLATION","UNCANCELLATION","EXPIRATION","BILLING_ISSUE","SUBSCRIPTION_PAUSED","PRODUCT_CHANGE","SUBSCRIPTION_EXTENDED","REFUND"]);

Deno.serve(async(request)=>{
 if(request.method!=="POST")return json(405,{error:"METHOD_NOT_ALLOWED"});
 const expected=Deno.env.get("REVENUECAT_WEBHOOK_AUTHORIZATION");
 if(!expected||expected.length<32)return json(503,{error:"WEBHOOK_NOT_CONFIGURED"});
 if(!authorized(request.headers.get("authorization"),expected))return json(401,{error:"UNAUTHORIZED"});
 const url=Deno.env.get("SUPABASE_URL"),key=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
 if(!url||!key)return json(503,{error:"SERVER_CONFIGURATION"});
 try{
  const raw=await request.text();
  if(raw.length>256000)return json(413,{error:"PAYLOAD_TOO_LARGE"});
  const event=obj(obj(JSON.parse(raw)).event),type=string(event.type);
  if(type==="TEST")return json(200,{accepted:true,test:true});
  if(event.environment==="SANDBOX")return json(200,{accepted:true,sandbox_ignored:true});
  if(event.environment!=="PRODUCTION"||event.store!=="PLAY_STORE"){
   // Transfers have a different schema and must be reviewed before launch.
   if(type==="TRANSFER"||type==="SUBSCRIBER_ALIAS")return json(503,{error:"TRANSFER_REVIEW_REQUIRED"});
   return json(400,{error:"INVALID_ENVIRONMENT_OR_STORE"});
  }
  const appId=Deno.env.get("REVENUECAT_ANDROID_APP_ID");
  if(!appId||event.app_id!==appId)return json(403,{error:"APP_NOT_APPROVED"});
  const userId=string(event.app_user_id);
  if(!uuidPattern.test(userId))return json(503,{error:"ACCOUNT_REVIEW_REQUIRED"});
  const admin=createClient<any>(url,key,{auth:{persistSession:false,autoRefreshToken:false}});
  const {data:settings,error:settingsError}=await admin.from("commercial_settings").select("billing_ingest_enabled").eq("singleton",true).single();
  if(settingsError||!settings)return json(503,{error:"BILLING_POLICY_UNAVAILABLE"});
  const productId=string(event.product_id);
  const {data:product,error:productError}=await admin.from("commercial_products").select(columns).eq("store_product_id",productId).maybeSingle();
  if(productError)throw Error("CATALOG_UNAVAILABLE");
  if(!product||!product.revenuecat_product_id)return json(503,{error:"PRODUCT_MAPPING_REQUIRED"});
  const {data:account,error:accountError}=await admin.auth.admin.getUserById(userId);
  if(accountError||!account.user)return json(503,{error:"ACCOUNT_REVIEW_REQUIRED"});
  if(product.kind==="consumable"){
   const action=commercialWebhookAction(type,true);
   const tx=event.transaction_id;
   if(!validTransaction(tx))return json(400,{error:"TRANSACTION_ID_REQUIRED"});
   if(action==="refund"){
    // Authenticated provider refund can precede the purchase event.
    // Always retain a tombstone; refunds remain enabled when new grants stop.
    const {error}=await admin.rpc("commercial_revoke_purchase",{p_user_id:userId,p_product_code:product.code,p_store:"play_store",p_transaction_id:tx,p_environment:"PRODUCTION"});
    if(error)throw Error("REFUND_RECONCILIATION_PENDING");
    return json(200,{accepted:true,refunded:true});
   }
   if(action!=="grant")return json(200,{accepted:true,ignored:true});
   if(settings.billing_ingest_enabled!==true||product.active!==true)return json(503,{error:"BILLING_INGEST_DISABLED"});
   const rows=await listPurchases(userId,Deno.env.get("REVENUECAT_PROJECT_ID")??"",Deno.env.get("REVENUECAT_V2_SECRET_API_KEY")??"");
   const proof=matchEventPurchase(rows,product as Product,tx);
   if(!proof)throw Error("PURCHASE_PROOF_PENDING");
   if(proof.status==="refunded"){
    const {error}=await admin.rpc("commercial_revoke_purchase",{p_user_id:userId,p_product_code:product.code,p_store:"play_store",p_transaction_id:tx,p_environment:"PRODUCTION"});
    if(error)throw Error("REFUND_RECONCILIATION_PENDING");
    return json(200,{accepted:true,refunded:true});
   }
   const {error}=await admin.rpc("commercial_grant_verified_purchase",{p_user_id:userId,p_store:"play_store",p_transaction_id:proof.transactionId,p_product_code:product.code,p_environment:"PRODUCTION",p_purchased_at:proof.purchasedAt});
   if(error){
    if(error.message?.includes("PURCHASE_CONFLICT_OR_REFUNDED")){
     // A refund tombstone or account conflict must never be granted; retry
     // rather than silently acknowledge a possibly unpaid account transfer.
     return json(503,{error:"PURCHASE_CONFLICT_REVIEW"});
    }
    throw Error("PURCHASE_GRANT_PENDING");
   }
   return json(200,{accepted:true,granted:true});
  }
  if(!subscriptionEvents.has(type))return json(200,{accepted:true,ignored:true});
  if(settings.billing_ingest_enabled!==true||product.active!==true)return json(503,{error:"BILLING_INGEST_DISABLED"});
  const sub=await subscriberFor(userId,Deno.env.get("REVENUECAT_SECRET_API_KEY")??"");
  await syncVerifiedPremium(admin,userId,sub,product as Product);
  return json(200,{accepted:true,subscription_synced:true});
 }catch(error){
  console.error("Commercial webhook pending",error instanceof Error?error.message:"UNKNOWN");
  return json(503,{error:"RECONCILIATION_RETRY"});
 }
});
