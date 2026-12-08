// Canonical Android purchase verification. Never substitute RevenueCat's internal
// purchase id for the store transaction identifier. Only production purchases
// are eligible in this database; sandbox must use an isolated QA ledger.
export type Obj = Record<string, unknown>;
export type Product = {code:string;kind:string;active:boolean;store_product_id:string|null;revenuecat_product_id:string|null};
export type Purchase = {id:string;customerId:string;productId:string;transactionId:string;purchasedAt:string;status:"owned"|"refunded"};
export const obj=(v:unknown):Obj=>v!==null&&typeof v==="object"&&!Array.isArray(v)?v as Obj:{};
export const string=(v:unknown):string=>typeof v==="string"?v.trim():"";
export const uuidPattern=/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
export const validTransaction=(v:unknown):v is string=>typeof v==="string"&&v.trim()===v&&v.length>0&&v.length<=255;
export function authorized(received:string|null,expected:string|undefined):boolean{
 if(!expected||expected.length<32||received===null)return false;
 const a=new TextEncoder().encode(received),b=new TextEncoder().encode(expected);
 let diff=a.length^b.length;
 for(let i=0;i<b.length;i++)diff|=(a[i]??0)^b[i];
 return diff===0;
}
export function normalizePurchase(value:unknown,userId:string):Purchase|null{
 const r=obj(value);
 if(r.customer_id!==userId||r.original_customer_id!==userId||r.store!=="play_store"||r.environment!=="production"||
 r.ownership!=="purchased"||r.quantity!==1||!validTransaction(r.store_purchase_identifier)||
 !string(r.id)||!string(r.product_id)||(r.status!=="owned"&&r.status!=="refunded"))return null;
 const n=typeof r.purchased_at==="number"?r.purchased_at:NaN;
 if(!Number.isFinite(n)||n<=0||Number.isNaN(new Date(n).valueOf()))return null;
 return {id:string(r.id),customerId:userId,productId:string(r.product_id),transactionId:r.store_purchase_identifier,
 purchasedAt:new Date(n).toISOString(),status:r.status};
}
export function matchEventPurchase(rows:Purchase[],product:Product,transactionId:string):Purchase|null{
 const matches=rows.filter(x=>x.productId===product.revenuecat_product_id&&x.transactionId===transactionId);
 return matches.length===1?matches[0]:null;
}
export function premiumProof(subscriber:unknown,product:Product|null,now=Date.now()):
 {active:false;reason:"missing"|"expired"}|{active:true;productId:string;cycle:string;purchaseAt:string;expiry:string}{
 const sub=obj(subscriber);
 if(!("entitlements" in sub)||!sub.entitlements||typeof sub.entitlements!=="object")throw Error("SUBSCRIBER_PROOF_INVALID");
 const raw=obj(sub.entitlements).premium;
 if(raw===undefined||raw===null)return {active:false,reason:"missing"};
 const e=obj(raw), productId=string(e.product_identifier);
 if(!product?.active||product.kind!=="subscription"||product.store_product_id!==productId||!product.revenuecat_product_id)throw Error("PREMIUM_PRODUCT_UNMAPPED");
 const receipt=obj(obj(sub.subscriptions)[productId]);
 if(receipt.store!=="play_store"||receipt.is_sandbox!==false||receipt.ownership_type!=="PURCHASED"||!validTransaction(receipt.store_transaction_id))throw Error("PREMIUM_PROOF_INVALID");
 const purchase=Date.parse(string(receipt.purchase_date));
 const entitlementPurchase=Date.parse(string(e.purchase_date));
 const expiry=Date.parse(string(e.expires_date));
 const receiptExpiry=Date.parse(string(receipt.expires_date));
 if(!Number.isFinite(purchase)||purchase!==entitlementPurchase||!Number.isFinite(expiry)||!Number.isFinite(receiptExpiry)||expiry!==receiptExpiry)throw Error("PREMIUM_DATES_INVALID");
 let latest=expiry;
 for(const v of [e.grace_period_expires_date,receipt.grace_period_expires_date]){
  if(v!==null&&v!==undefined){const t=Date.parse(string(v));if(!Number.isFinite(t))throw Error("PREMIUM_GRACE_INVALID");latest=Math.max(latest,t);}
 }
 if(receipt.refunded_at!==null&&receipt.refunded_at!==undefined){if(!Number.isFinite(Date.parse(string(receipt.refunded_at))))throw Error("PREMIUM_REFUND_INVALID");return {active:false,reason:"expired"};}
 if(latest<=now)return {active:false,reason:"expired"};
 return {active:true,productId,cycle:"play_store:"+receipt.store_transaction_id,purchaseAt:new Date(purchase).toISOString(),expiry:new Date(latest).toISOString()};
}
export async function listPurchases(userId:string,projectId:string,secret:string,fetcher:typeof fetch=fetch):Promise<Purchase[]>{
 if(!uuidPattern.test(userId)||!/^proj[a-zA-Z0-9_-]{1,250}$/.test(projectId)||!secret)throw Error("BILLING_V2_NOT_CONFIGURED");
 const path="/v2/projects/"+encodeURIComponent(projectId)+"/customers/"+encodeURIComponent(userId)+"/purchases";
 let url=new URL("https://api.revenuecat.com"+path+"?limit=100");
 const seen=new Set<string>(),out:Purchase[]=[];
 for(let page=0;page<10;page++){
  if(seen.has(url.href))throw Error("BILLING_PAGINATION_LOOP");seen.add(url.href);
  const r=await fetcher(url,{headers:{Authorization:"Bearer "+secret,Accept:"application/json"},signal:AbortSignal.timeout(12000),redirect:"error"});
  if(!r.ok)throw Error("BILLING_PROVIDER_UNAVAILABLE");
  const body=obj(await r.json());
  if(!Array.isArray(body.items))throw Error("BILLING_PROVIDER_SCHEMA");
  for(const item of body.items){const p=normalizePurchase(item,userId);if(p)out.push(p);}
  if(body.next_page===null||body.next_page===undefined||body.next_page==="")return out;
  if(typeof body.next_page!=="string")throw Error("BILLING_PAGINATION_INVALID");
  url=new URL(body.next_page,"https://api.revenuecat.com");
  if(url.origin!=="https://api.revenuecat.com"||url.pathname!==path||url.username||url.password||url.hash)throw Error("BILLING_PAGINATION_INVALID");
 }
 throw Error("BILLING_PAGINATION_LIMIT");
}
export async function subscriberFor(userId:string,secret:string):Promise<Obj>{
 if(!secret||!uuidPattern.test(userId))throw Error("BILLING_V1_NOT_CONFIGURED");
 const r=await fetch("https://api.revenuecat.com/v1/subscribers/"+encodeURIComponent(userId),
 {headers:{Authorization:"Bearer "+secret,Accept:"application/json"},signal:AbortSignal.timeout(12000),redirect:"error"});
 if(!r.ok)throw Error("BILLING_PROVIDER_UNAVAILABLE");
 const body=obj(await r.json()),sub=obj(body.subscriber);
 if(!Object.keys(sub).length)throw Error("SUBSCRIBER_PROOF_INVALID");
 return sub;
}
// Called by webhook AND authenticated subscription restore, with identical
// period identity. SQL unique constraint prevents account-transfer double grants.
export async function syncVerifiedPremium(admin:any,userId:string,subscriber:Obj,product:Product|null){
 const proof=premiumProof(subscriber,product);
 if(proof.active){
  const {error}=await admin.rpc("commercial_grant_subscription_cycle",{p_user_id:userId,p_store_product_id:proof.productId,p_cycle:proof.cycle,p_expires_at:proof.expiry});
  if(error)throw Error("PREMIUM_ALLOCATION_PENDING");
 }else{
  const {error}=await admin.rpc("commercial_revoke_subscription",{p_user_id:userId});
  if(error)throw Error("PREMIUM_REVOCATION_PENDING");
 }
 const {error}=await admin.rpc("upsert_vehicle_360_entitlement",{
 p_user_id:userId,p_status:proof.active?"active":proof.reason==="expired"?"expired":"inactive",
 p_source:"revenuecat",p_external_reference:"premium",p_starts_at:proof.active?proof.purchaseAt:new Date().toISOString(),
 p_expires_at:proof.active?proof.expiry:null,
 p_metadata:{provider:"revenuecat",verified_environment:"PRODUCTION",product_identifier:proof.active?proof.productId:null}});
 if(error)throw Error("PREMIUM_SYNC_FAILED");
 return {active:proof.active,expires_at:proof.active?proof.expiry:null};
}
