do $guard$ begin
 if not exists(select 1 from public.commercial_settings where singleton and not sales_enabled and not billing_ingest_enabled and not other_credits_enabled) then raise exception 'DEV_COMMERCIAL_NOT_CLOSED';end if;
 if to_regclass('private.roadmap_spend_settings') is not null then raise exception 'BUDGET_ALREADY_INSTALLED_REVIEW';end if;
end $guard$;
-- Additive read-only client contract. Reviewed on dev in BEGIN/ROLLBACK 2026-12-12.
-- Does not enable anything, alter grants or disclose QA references.
-- Install through a reviewed migration before opening checkout.
create or replace function public.get_commercial_flags()
returns jsonb language sql stable security invoker set search_path='' as $fn$
 select jsonb_build_object(
   'sales_enabled',sales_enabled,
   'document_credits_enabled',document_credits_enabled,
   'vehicle360_credits_enabled',vehicle360_credits_enabled,
   'other_credits_enabled',other_credits_enabled,
   'billing_ingest_enabled',billing_ingest_enabled,
   'billing_qa_approved',billing_qa_approved
 ) from public.commercial_settings where singleton=true;
$fn$;

-- Draft additive monetary ceiling, never enabled by this script.
-- Integer micro-EUR, conservative worst-case reservation per whole request.
-- No user identifiers in spend history; user quotas are separately enforced.
create table if not exists private.roadmap_spend_settings (
 singleton boolean primary key default true check(singleton),
 enabled boolean not null default false,
 daily_micro_eur bigint not null default 0 check(daily_micro_eur between 0 and 1000000000000),
 monthly_micro_eur bigint not null default 0 check(monthly_micro_eur between 0 and 1000000000000),
 approval_reference text not null default '',
 check(not enabled or (daily_micro_eur>0 and monthly_micro_eur>=daily_micro_eur and length(trim(approval_reference))>0))
);
insert into private.roadmap_spend_settings(singleton) values(true) on conflict do nothing;
create table if not exists private.roadmap_spend_costs (
 feature text primary key references public.commercial_ai_daily_limits(feature),
 ceiling_micro_eur bigint not null check(ceiling_micro_eur between 1 and 1000000000000),
 evidence_reference text not null check(length(trim(evidence_reference))>0)
);
create table if not exists private.roadmap_spend_reservations (
 operation_key text primary key check(length(operation_key) between 16 and 120),
 feature text not null references private.roadmap_spend_costs(feature),
 reserved_micro_eur bigint not null check(reserved_micro_eur>0),
 utc_day date not null,
 created_at timestamptz not null default now()
);
create index if not exists roadmap_spend_day_idx on private.roadmap_spend_reservations(utc_day);
alter table private.roadmap_spend_settings enable row level security;
alter table private.roadmap_spend_costs enable row level security;
alter table private.roadmap_spend_reservations enable row level security;
revoke all on private.roadmap_spend_settings,private.roadmap_spend_costs,private.roadmap_spend_reservations from public,anon,authenticated;
grant select on private.roadmap_spend_settings,private.roadmap_spend_costs,private.roadmap_spend_reservations to service_role;
-- Conservative accounting: no refund on timeout, failure, or account deletion.
-- No caller-supplied monetary amount, no duplicate authorization.
create or replace function private.roadmap_try_funded_feature(p_user_id uuid,p_feature text,p_operation_key text)
returns jsonb language plpgsql security definer set search_path='' as $fn$
declare cfg private.roadmap_spend_settings%rowtype;
        cost bigint; day_ date:=(clock_timestamp() at time zone 'UTC')::date;
        month_ date; used_day numeric; used_month numeric; quota jsonb;
begin
 if p_user_id is null or length(coalesce(p_operation_key,'')) not between 16 and 120 then
  return jsonb_build_object('allowed',false,'reason','COMMERCIAL_REQUEST_INVALID');
 end if;
 -- Single lock serializes reservations across all features and both time windows.
 perform pg_advisory_xact_lock(hashtextextended('roadmap-spend-global-v1',0));
 day_:=(clock_timestamp() at time zone 'UTC')::date;
 month_:=date_trunc('month',day_::timestamp)::date;
 select * into cfg from private.roadmap_spend_settings where singleton for share;
 if not found or not cfg.enabled or not coalesce((select other_credits_enabled from public.commercial_settings where singleton),false) then
  return jsonb_build_object('allowed',false,'reason','COMMERCIAL_MONETARY_BUDGET_DISABLED');
 end if;
 select ceiling_micro_eur into cost from private.roadmap_spend_costs where feature=p_feature for share;
 if not found then return jsonb_build_object('allowed',false,'reason','COMMERCIAL_COST_UNCONFIGURED');end if;
 if exists(select 1 from private.roadmap_spend_reservations where operation_key=p_operation_key) then
  return jsonb_build_object('allowed',false,'reason','COMMERCIAL_DUPLICATE_OPERATION');
 end if;
 select coalesce(sum(reserved_micro_eur) filter(where utc_day=day_),0),coalesce(sum(reserved_micro_eur),0)
 into used_day,used_month from private.roadmap_spend_reservations
 where utc_day>=month_ and utc_day<(month_+interval '1 month')::date;
 if used_day+cost>cfg.daily_micro_eur or used_month+cost>cfg.monthly_micro_eur then
  return jsonb_build_object('allowed',false,'reason','COMMERCIAL_MONETARY_LIMIT');
 end if;
 quota:=private.commercial_try_feature(p_user_id,p_feature,p_operation_key);
 if quota->>'mode' is distinct from 'metered' or quota->>'allowed' is distinct from 'true' then
  return jsonb_build_object('allowed',false,'reason',coalesce(quota->>'reason','COMMERCIAL_QUOTA_UNAVAILABLE'));
 end if;
 insert into private.roadmap_spend_reservations(operation_key,feature,reserved_micro_eur,utc_day)
 values(p_operation_key,p_feature,cost,day_);
 return jsonb_build_object('allowed',true,'mode','funded');
end $fn$;
revoke all on function private.roadmap_try_funded_feature(uuid,text,text) from public,anon,authenticated;
grant execute on function private.roadmap_try_funded_feature(uuid,text,text) to service_role;
create or replace function public.commercial_try_funded_feature(p_user_id uuid,p_feature text,p_operation_key text)
returns jsonb language sql security invoker set search_path='' as $fn$
 select private.roadmap_try_funded_feature(p_user_id,p_feature,p_operation_key)
$fn$;
revoke all on function public.commercial_try_funded_feature(uuid,text,text) from public,anon,authenticated;
grant execute on function public.commercial_try_funded_feature(uuid,text,text) to service_role;
