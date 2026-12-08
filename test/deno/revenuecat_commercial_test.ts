import { assertEquals, assertThrows, assertRejects } from "jsr:@std/assert@1.0.16";
import { authorized, normalizePurchase, matchEventPurchase, premiumProof, listPurchases, type Product } from "../../supabase/functions/_shared/revenuecat_commercial.ts";
const user="11111111-1111-4111-8111-111111111111";
const purchase={id:"rc-internal-id",customer_id:user,original_customer_id:user,store:"play_store",environment:"production",ownership:"purchased",quantity:1,store_purchase_identifier:"GPA.1234-5678-9012-34567",product_id:"prod_pack",purchased_at:Date.parse("2026-01-01T00:00:00Z"),status:"owned"};
const product:Product={code:"pack",kind:"consumable",active:true,store_product_id:"pack_5",revenuecat_product_id:"prod_pack"};
Deno.test("provider receipt uses canonical store transaction, not RevenueCat ID",()=>{
 const p=normalizePurchase(purchase,user)!;
 assertEquals(p.transactionId,purchase.store_purchase_identifier);
 assertEquals(matchEventPurchase([p],product,purchase.id),null);
 assertEquals(matchEventPurchase([p],product,p.transactionId),p);
 assertEquals(matchEventPurchase([p,p],product,p.transactionId),null);
 assertEquals(matchEventPurchase([p],{...product,revenuecat_product_id:"other"},p.transactionId),null);
});
Deno.test("production purchase refuses sandbox, transfer, missing receipt and quantity",()=>{
 for(const patch of [{environment:"sandbox"},{environment:undefined},{customer_id:"other"},{original_customer_id:"other"},{ownership:"family_shared"},{quantity:2},{store_purchase_identifier:""},{store:"app_store"},{purchased_at:NaN},{status:"pending"}]){
 assertEquals(normalizePurchase({...purchase,...patch},user),null);
 }
 assertEquals(normalizePurchase({...purchase,status:"refunded"},user)?.status,"refunded");
});
const premium:Product={code:"annual",kind:"subscription",active:true,store_product_id:"annual",revenuecat_product_id:"prod_annual"};
const receipt={store:"play_store",is_sandbox:false,ownership_type:"PURCHASED",store_transaction_id:"GPA.annual.0",purchase_date:"2026-01-01T00:00:00Z",expires_date:"2027-01-01T00:00:00Z"};
const proof=(patch:Record<string,unknown>={},extra:Record<string,unknown>={})=>({entitlements:{premium:{product_identifier:"annual",purchase_date:receipt.purchase_date,expires_date:receipt.expires_date,...extra}},subscriptions:{annual:{...receipt,...patch}}});
Deno.test("premium uses same store cycle even during grace",()=>{
 const now=Date.parse("2026-12-01T00:00:00Z");
 const a=premiumProof(proof(),premium,now);
 const b=premiumProof(proof({grace_period_expires_date:"2027-01-05T00:00:00Z"}),premium,now);
 if(!a.active||!b.active)throw Error("expected active");
 assertEquals(a.cycle,"play_store:GPA.annual.0");assertEquals(b.cycle,a.cycle);assertEquals(b.expiry,"2027-01-05T00:00:00.000Z");
 assertEquals(premiumProof(proof({refunded_at:"2026-12-01T00:00:00Z"}),premium,now),{active:false,reason:"expired"});
});
Deno.test("premium refuses unverified payment and malformed dates",()=>{
 for(const p of [{is_sandbox:true},{is_sandbox:undefined},{store_transaction_id:""},{ownership_type:"FAMILY_SHARED"},{expires_date:null},{purchase_date:"bad"}])assertThrows(()=>premiumProof(proof(p),premium));
 assertThrows(()=>premiumProof(proof(),null));
 assertEquals(premiumProof({entitlements:{}},premium),{active:false,reason:"missing"});
});
Deno.test("webhook authorization rejects absent and weak secrets",()=>{
 const secret="a".repeat(40);
 assertEquals(authorized(secret,secret),true);assertEquals(authorized(secret+"b",secret),false);assertEquals(authorized(null,secret),false);assertEquals(authorized("test","test"),false);
});
Deno.test("purchase pagination refuses cross-origin redirect",async()=>{
 const fetcher=(()=>Promise.resolve(new Response(JSON.stringify({items:[purchase],next_page:"https://evil.invalid/"}),{status:200}))) as typeof fetch;
 await assertRejects(()=>listPurchases(user,"proj_test","fake-secret",fetcher),Error,"BILLING_PAGINATION_INVALID");
});
Deno.test("purchase list normalizes only confirmed production proof",async()=>{
 const fetcher=(()=>Promise.resolve(new Response(JSON.stringify({items:[purchase,{...purchase,environment:"sandbox"}],next_page:null}),{status:200}))) as typeof fetch;
 assertEquals((await listPurchases(user,"proj_test","fake-secret",fetcher)).map(p=>p.transactionId),[purchase.store_purchase_identifier]);
});
