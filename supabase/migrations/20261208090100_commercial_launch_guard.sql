-- Commercial launch gate, initial rollout disabled. Additive only.
alter table public.commercial_products add column if not exists revenuecat_product_id text;
create unique index if not exists commercial_products_rc_product_uidx on public.commercial_products(revenuecat_product_id) where revenuecat_product_id is not null;
alter table public.commercial_settings add column if not exists billing_ingest_enabled boolean not null default false;
alter table public.commercial_settings add column if not exists billing_qa_approved boolean not null default false;
alter table public.commercial_settings add column if not exists billing_qa_reference text not null default '';
create unique index if not exists commercial_subscription_global_cycle_uidx on public.commercial_credit_lots(kind,source_key) where source='subscription';

-- Sales switch cannot bypass the prerequisite controls even if a service role
-- attempts a direct UPDATE. This is intentionally a first Android launch.
create or replace function private.commercial_validate_launch()
returns trigger language plpgsql security invoker set search_path='' as $fn$
begin
 if new.sales_enabled then
   if not (new.document_credits_enabled and new.vehicle360_credits_enabled and new.other_credits_enabled and new.billing_ingest_enabled and new.billing_qa_approved)
     or length(trim(new.billing_qa_reference))=0
     or (select count(*) from public.commercial_products where active and store_product_id is not null and revenuecat_product_id is not null)<>4
   then raise exception 'COMMERCIAL_LAUNCH_NOT_READY';end if;
 end if;
 return new;
end $fn$;
revoke all on function private.commercial_validate_launch() from public,anon,authenticated;
grant execute on function private.commercial_validate_launch() to service_role;
drop trigger if exists commercial_launch_guard on public.commercial_settings;
create trigger commercial_launch_guard before insert or update on public.commercial_settings for each row execute function private.commercial_validate_launch();

-- Sandbox transactions must never enter the same ledger as live credits.
-- The approved store transaction identifier is shared across webhook and restore.
create or replace function private.commercial_validate_transaction()
returns trigger language plpgsql security invoker set search_path='' as $fn$
begin
 if new.environment<>'PRODUCTION' or new.store<>'play_store' then raise exception 'COMMERCIAL_ENVIRONMENT_NOT_ALLOWED';end if;
 if nullif(trim(new.store_transaction_id),'') is null or length(new.store_transaction_id)>255 then raise exception 'COMMERCIAL_TRANSACTION_ID_INVALID';end if;
 if not exists(select 1 from public.commercial_products where code=new.product_code and kind='consumable' and store_product_id is not null and revenuecat_product_id is not null) then raise exception 'COMMERCIAL_PRODUCT_NOT_MAPPED';end if;
 if new.status='confirmed' and not coalesce((select billing_ingest_enabled from public.commercial_settings where singleton),false) then raise exception 'BILLING_INGEST_DISABLED';end if;
 return new;
end $fn$;
revoke all on function private.commercial_validate_transaction() from public,anon,authenticated;
grant execute on function private.commercial_validate_transaction() to service_role;
drop trigger if exists commercial_transaction_guard on public.commercial_store_transactions;
create trigger commercial_transaction_guard before insert or update on public.commercial_store_transactions for each row execute function private.commercial_validate_transaction();

create or replace function public.claim_vehicle360_commercial_trial()
returns jsonb language plpgsql security definer set search_path=''
as $fn$
declare v_uid uuid := auth.uid();
        v_found boolean;
begin
 if v_uid is null then raise exception 'AUTH_REQUIRED'; end if;
 if not coalesce((select vehicle360_credits_enabled from public.commercial_settings where singleton),false) then return jsonb_build_object('success',false,'trial_claimed',false,'error','COMMERCIAL_TRIAL_DISABLED'); end if;
 perform pg_advisory_xact_lock(hashtextextended(v_uid::text||':vehicle360_trial',0));
 select (
   exists (
     select 1 from public.vehicle_analysis_reports
     where user_id=v_uid and status='completed'
   )
   or exists (
     -- The original trial was represented by an immutable credit event.
     -- Migrating an account must NOT hand out a second free Bilan 360.
     select 1 from public.vehicle_report_credit_events
     where user_id=v_uid
       and external_reference=('trial:vehicle_360:'||v_uid::text)
   )
 ) into v_found;
 if v_found then
    return jsonb_build_object('success',false,'trial_claimed',true,
                              'error','TRIAL_ALREADY_CONSUMED');
 end if;
 insert into public.commercial_credit_lots
    (user_id,kind,source,source_key,units_total)
 values(v_uid,'vehicle_360','trial','trial:vehicle360:v1',1)
 on conflict (user_id,kind,source_key) do nothing;
 return jsonb_build_object('success',true,'trial_claimed',true);
end;
$fn$;
create or replace function private.commercial_grant_subscription_cycle(
 p_user_id uuid,p_store_product_id text,p_cycle text,p_expires_at timestamptz
) returns jsonb language plpgsql security definer set search_path=''
as $fn$
declare v_product public.commercial_products%rowtype;
        v_count integer := 0;
        v_row record;
begin
 if not coalesce((select billing_ingest_enabled from public.commercial_settings where singleton),false) then raise exception 'BILLING_INGEST_DISABLED'; end if;
 if p_cycle is null or length(p_cycle) not between 12 and 255 or p_cycle not like 'play_store:%' or p_expires_at is null or p_expires_at<=now() then
   raise exception 'SUBSCRIPTION_CYCLE_INVALID';
 end if;
 select * into v_product from public.commercial_products
  where code='premium_annual' and kind='subscription'
    and active=true and store_product_id=p_store_product_id and revenuecat_product_id is not null;
 if not found then return jsonb_build_object('granted',0); end if;
 for v_row in
   select credit_kind,units from public.commercial_subscription_allocations
    where product_code='premium_annual' and enabled and units>0
 loop
  insert into public.commercial_credit_lots
   (user_id,kind,source,source_key,units_total,expires_at)
  values(p_user_id,v_row.credit_kind,'subscription',
         'premium_annual:'||p_cycle,v_row.units,p_expires_at)
  on conflict (user_id,kind,source_key)
  do update set
    -- RevenueCat may extend grace / billing retry within the SAME cycle.
    -- Update expiration, never mint another allocation.
    expires_at=greatest(public.commercial_credit_lots.expires_at,
                       excluded.expires_at);
  v_count := v_count + 1;
 end loop;
 return jsonb_build_object('configured_allocations',v_count);
end;
$fn$;
create or replace function private.commercial_reserve_credit(
 p_user_id uuid,p_kind text,p_request_key text
) returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_op public.commercial_credit_operations%rowtype;
        v_lot public.commercial_credit_lots%rowtype;
begin
 if length(trim(coalesce(p_request_key,'')))<12 then raise exception 'REQUEST_KEY_INVALID'; end if;
 -- Serialize all credits of this account + feature, not just matching requests.
 perform pg_advisory_xact_lock(hashtextextended(p_user_id::text||':'||p_kind,0));
 select * into v_op from public.commercial_credit_operations
 where user_id=p_user_id and kind=p_kind and operation_key=p_request_key for update;
 if found and v_op.status in ('reserved','consumed') then
   return jsonb_build_object('ok',true,'status',v_op.status,'operation_id',v_op.id,'acquired',false);
 end if;
 -- Single complete documentary trial per account. Existing completed
 -- analyses are not retroactively given another free treatment.
 if p_kind='document' and not exists (
   select 1 from public.commercial_credit_lots
   where user_id=p_user_id and kind='document'
     and source='trial' and source_key='trial:document:v1'
 ) and not exists (
   select 1 from public.document_analyses where user_id=p_user_id
 ) then
   insert into public.commercial_credit_lots
    (user_id,kind,source,source_key,units_total)
   values(p_user_id,'document','trial','trial:document:v1',1)
   on conflict (user_id,kind,source_key) do nothing;
 end if;
 select * into v_lot from public.commercial_credit_lots
 where user_id=p_user_id and kind=p_kind and revoked_at is null
 and (expires_at is null or expires_at>now())
 and (units_total-units_used-units_reserved)>0
 order by case source when 'subscription' then 0 when 'trial' then 1 else 2 end,
          expires_at nulls last,created_at
 for update skip locked limit 1;
 if not found then return jsonb_build_object('ok',false,'status','insufficient'); end if;
 update public.commercial_credit_lots set units_reserved=units_reserved+1
 where id=v_lot.id;
 if v_op.id is null then
   insert into public.commercial_credit_operations
    (user_id,kind,operation_key,lot_id,status,reservation_expires_at)
   values(p_user_id,p_kind,p_request_key,v_lot.id,'reserved',now()+interval '45 minutes')
   returning * into v_op;
 else
   update public.commercial_credit_operations
     set lot_id=v_lot.id,status='reserved',
         reservation_expires_at=now()+interval '45 minutes',updated_at=now()
     where id=v_op.id returning * into v_op;
 end if;
 return jsonb_build_object('ok',true,'status','reserved','operation_id',v_op.id,'acquired',true);
end;$$;

-- Two metered paid AI endpoints are included in the global 500/day request
-- ceiling once metering is enabled. Credit balances are still enforced separately.
insert into public.commercial_ai_daily_limits(feature,free_per_day,premium_per_day,free_per_365_days,premium_per_365_days,per_feature_global_per_day,enabled)
values ('document',10,20,1000,2000,100,true),('vehicle_360',5,10,500,1000,50,true) on conflict(feature) do nothing;

create or replace function public.commercial_launch_health()
returns jsonb language sql stable security invoker set search_path='' as $fn$
 select jsonb_build_object('sales_enabled',s.sales_enabled,'billing_ingest_enabled',s.billing_ingest_enabled,'billing_qa_approved',s.billing_qa_approved,
 'document_credits_enabled',s.document_credits_enabled,'vehicle360_credits_enabled',s.vehicle360_credits_enabled,'other_credits_enabled',s.other_credits_enabled,
 'products',(select count(*) from public.commercial_products),'mapped_active_products',(select count(*) from public.commercial_products where active and store_product_id is not null and revenuecat_product_id is not null),
 'transactions',(select count(*) from public.commercial_store_transactions),'credit_lots',(select count(*) from public.commercial_credit_lots),
 'api_features',(select count(*) from public.commercial_ai_daily_limits where enabled),
 'metered_calls_today',(select count(*) from public.commercial_ai_rate_events where utc_day=(now() at time zone 'UTC')::date),
 'pending_reservations',(select count(*) from public.commercial_credit_operations where status='reserved'),
 'expired_reservations',(select count(*) from public.commercial_credit_operations where status='reserved' and reservation_expires_at<now()))
 from public.commercial_settings s where s.singleton
$fn$;
revoke all on function public.commercial_launch_health() from public,anon,authenticated;
grant execute on function public.commercial_launch_health() to service_role;
