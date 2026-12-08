import { createClient } from "npm:@supabase/supabase-js@2";
import { listPurchases, type Product } from "../_shared/revenuecat_commercial.ts";
const json=(status:number,body:unknown)=>new Response(JSON.stringify(body),{status,headers:{"Content-Type":"application/json","Cache-Control":"no-store"}});
Deno.serve(async(req)=>{
 if(req.method!=="POST")return json(405,{error:"METHOD_NOT_ALLOWED"});
 const url=Deno.env.get("SUPABASE_URL"),key=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
 if(!url||!key)return json(503,{error:"BILLING_UNAVAILABLE"});
 const auth=req.headers.get("Authorization");
 if(!auth?.startsWith("Bearer "))return json(401,{error:"AUTH_REQUIRED"});
 const admin=createClient<any>(url,key,{auth:{persistSession:false,autoRefreshToken:false}});
 const {data:{user},error:userError}=await admin.auth.getUser(auth.slice(7));
 if(userError||!user)return json(401,{error:"AUTH_REQUIRED"});
 try{
  const {data:settings,error:settingsError}=await admin.from("commercial_settings").select("billing_ingest_enabled").eq("singleton",true).single();
  if(settingsError||!settings)return json(503,{error:"BILLING_POLICY_UNAVAILABLE"});
  if(settings.billing_ingest_enabled!==true)return json(503,{error:"BILLING_INGEST_DISABLED"});
  const {data:products,error:productError}=await admin.from("commercial_products").select("code,kind,active,store_product_id,revenuecat_product_id").eq("kind","consumable").not("revenuecat_product_id","is",null);
  if(productError)throw Error("CATALOG_UNAVAILABLE");
  const mapped=new Map<string,Product>((products??[]).map((p:Product)=>[p.revenuecat_product_id!,p]));
  const rows=await listPurchases(user.id,Deno.env.get("REVENUECAT_PROJECT_ID")??"",Deno.env.get("REVENUECAT_V2_SECRET_API_KEY")??"");
  let linked=0,refunded=0;
  for(const proof of rows){
   const product=mapped.get(proof.productId);if(!product)continue;
   if(proof.status==="refunded"){
    const {error}=await admin.rpc("commercial_revoke_purchase",{p_user_id:user.id,p_product_code:product.code,p_store:"play_store",p_transaction_id:proof.transactionId,p_environment:"PRODUCTION"});
    if(error)throw Error("REFUND_RECONCILIATION_PENDING");
    refunded++;continue;
   }
   if(!product.active)continue;
   const {error}=await admin.rpc("commercial_grant_verified_purchase",{p_user_id:user.id,p_store:"play_store",p_transaction_id:proof.transactionId,p_product_code:product.code,p_environment:"PRODUCTION",p_purchased_at:proof.purchasedAt});
   if(error){
    if(error.message?.includes("PURCHASE_CONFLICT_OR_REFUNDED"))continue;
    throw Error("RECOVERY_WRITE_FAILED");
   }
   linked++;
  }
  const {data:balances,error:balanceError}=await admin.from("commercial_credit_lots").select("kind,source,units_total,units_reserved,units_used,expires_at,revoked_at").eq("user_id",user.id);
  if(balanceError)throw Error("RECOVERY_BALANCE_FAILED");
  const result:Record<string,Record<string,number>>={};
  for(const item of balances??[]){
   if(item.revoked_at||item.expires_at&&new Date(item.expires_at)<=new Date())continue;
   const kind=String(item.kind),source=String(item.source);
   result[kind]??={};
   result[kind][source]=(result[kind][source]??0)+item.units_total-item.units_used-item.units_reserved;
  }
  return json(200,{success:true,recovered:linked,refunded,balances:result});
 }catch(error){
  console.error("Commercial purchase reconciliation pending",error instanceof Error?error.message:"UNKNOWN");
  return json(503,{error:"SYNC_PENDING"});
 }
});
