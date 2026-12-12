-- Run in disposable CI only; every fixture rolled back.
begin;
do $qa$
declare u uuid:='22222222-2222-4222-8222-222222222222'; r jsonb;
begin
 if has_function_privilege('authenticated','public.commercial_try_funded_feature(uuid,text,text)','EXECUTE') or has_function_privilege('anon','public.commercial_try_funded_feature(uuid,text,text)','EXECUTE') then raise exception 'PUBLIC_BUDGET_ACCESS';end if;
 r:=public.commercial_try_funded_feature(u,'document','money-disabled-0001');
 if r->>'reason'<>'COMMERCIAL_MONETARY_BUDGET_DISABLED' then raise exception 'Expected disabled: %',r;end if;
 update public.commercial_settings set other_credits_enabled=true where singleton;
 update private.roadmap_spend_settings set enabled=true,daily_micro_eur=1000000,monthly_micro_eur=1500000,approval_reference='QA ONLY' where singleton;
 r:=public.commercial_try_funded_feature(u,'document','money-no-cost-0001');
 if r->>'reason'<>'COMMERCIAL_COST_UNCONFIGURED' then raise exception 'Expected unknown cost: %',r;end if;
 insert into private.roadmap_spend_costs values('document',500000,'QA ONLY'),('vehicle_360',500000,'QA ONLY');
 delete from public.commercial_ai_rate_events where user_id=u and feature in ('document','vehicle_360');
 r:=public.commercial_try_funded_feature(u,'document','money-reserve-0001');
 if r->>'mode'<>'funded' then raise exception 'Expected funded: %',r;end if;
 r:=public.commercial_try_funded_feature(u,'document','money-reserve-0001');
 if r->>'reason'<>'COMMERCIAL_DUPLICATE_OPERATION' then raise exception 'Expected duplicate refusal: %',r;end if;
 r:=public.commercial_try_funded_feature(u,'vehicle_360','money-reserve-0002');
 if r->>'mode'<>'funded' then raise exception 'Expected funded: %',r;end if;
 r:=public.commercial_try_funded_feature(u,'document','money-reserve-0003');
 if r->>'reason'<>'COMMERCIAL_MONETARY_LIMIT' then raise exception 'Expected daily limit: %',r;end if;
 if (select count(*) from private.roadmap_spend_reservations)<>2 then raise exception 'Unexpected reservation count';end if;
 -- Synthetic prior-month/day test, no date dependence on wall clock.
 update private.roadmap_spend_settings set daily_micro_eur=1500000,monthly_micro_eur=1500000 where singleton;
 r:=public.commercial_try_funded_feature(u,'document','money-reserve-0004');
 if r->>'mode'<>'funded' then raise exception 'Expected last budget: %',r;end if;
 r:=public.commercial_try_funded_feature(u,'document','money-reserve-0005');
 if r->>'reason'<>'COMMERCIAL_MONETARY_LIMIT' then raise exception 'Expected combined limit: %',r;end if;
 -- Isolate monthly cap from daily cap when there is a previous day in this month.
 if extract(day from (now() at time zone 'UTC'))>1 then
   update private.roadmap_spend_reservations set utc_day=(now() at time zone 'UTC')::date-1;
   r:=public.commercial_try_funded_feature(u,'document','money-reserve-0006');
   if r->>'reason'<>'COMMERCIAL_MONETARY_LIMIT' then raise exception 'Expected monthly limit: %',r;end if;
   update private.roadmap_spend_reservations set utc_day=(date_trunc('month',now() at time zone 'UTC')-interval '1 day')::date;
   r:=public.commercial_try_funded_feature(u,'document','money-reserve-0007');
   if r->>'mode'<>'funded' then raise exception 'Prior month must not consume current cap: %',r;end if;
 end if;
end $qa$;
rollback;
