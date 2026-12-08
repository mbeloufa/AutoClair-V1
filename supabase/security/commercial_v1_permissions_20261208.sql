-- AUTOCLAIR: reviewed least-privilege migration, based on the 2026-10-19 preview.
-- Generated from Supabase security advisor on 19 October 2026.
-- Restricts 25 legacy public SECURITY DEFINER RPCs from being callable by anon.
-- Existing authenticated access is preserved, EXCEPT privileged maintenance
-- functions that should only be called by service_role or their owner.
-- Ship as a reviewed migration after staging/compatibility testing.
do $security$
declare item record;
begin
  for item in
    select p.oid::regprocedure as signature,p.proname
    from pg_proc p join pg_namespace n on n.oid=p.pronamespace
    where n.nspname='public' and p.prosecdef and p.proname = any(array[
      'autoclair_user_owns_vehicle',
      'build_vehicle_analysis_snapshot',
      'capture_commercial_offer_evidence_v6',
      'commercial_offer_v4_status',
      'commercial_offer_v5_status',
      'commercial_offer_v6_status',
      'enqueue_commercial_offer_notifications_v5',
      'get_commercial_offer_notification_preferences_v5',
      'get_latest_vehicle_analysis_report',
      'get_pending_commercial_offer_notifications_v5',
      'get_vehicle_analysis_report',
      'get_vehicle_commercial_offers_v5',
      'get_vehicle_commercial_offers_v6',
      'get_vehicle_report_access',
      'get_vehicle_value_history',
      'maintain_commercial_offers_v5',
      'maintain_commercial_offers_v6',
      'mark_commercial_offer_notification_delivered_v5',
      'match_commercial_offers_v4',
      'match_commercial_offers_v5',
      'match_commercial_offers_v6',
      'search_vehicle_purchase_offers_v5',
      'search_vehicle_purchase_offers_v6',
      'set_commercial_offer_notification_preferences_v5',
      'set_vehicle_commercial_offer_preference_v5'
    ])
  loop
    execute format('revoke execute on function %s from public, anon',item.signature);
    -- These maintenance write jobs are owned by our backend, never by clients.
    if item.proname = any(array[
      'capture_commercial_offer_evidence_v6',
      'enqueue_commercial_offer_notifications_v5',
      'maintain_commercial_offers_v5',
      'maintain_commercial_offers_v6'
    ]) then
      execute format('revoke execute on function %s from authenticated',item.signature);
    else
      execute format('grant execute on function %s to authenticated',item.signature);
    end if;
    execute format('grant execute on function %s to service_role',item.signature);
  end loop;
end
$security$;

-- Revoke redundant anonymous table grants only on the inspected owner-only tables.
-- Never touch a catalogue, Storage, blog tables, or authenticated permissions.
do $tables$
declare n text; relation regclass;
begin
  foreach n in array array['assistance_profiles',
    'body_safety_checks',
    'commercial_offer_notification_outbox',
    'commercial_offer_notification_preferences',
    'eco_driving_sessions',
    'emergency_assessments',
    'emergency_media',
    'emergency_sessions',
    'insurance_contract_snapshots',
    'lease_return_preparations',
    'odometer_readings',
    'quote_comparisons',
    'sale_comparables',
    'sale_package_items',
    'sale_projects',
    'saving_opportunities',
    'technical_control_readiness_checks',
    'tire_ai_inspections',
    'tire_ai_photos',
    'tire_care_checks',
    'trip_readiness_checks',
    'used_vehicle_purchase_assessments',
    'used_vehicle_purchase_profiles',
    'user_consents',
    'vehicle_accident_cases',
    'vehicle_accident_profiles',
    'vehicle_advice',
    'vehicle_breakdown_cases',
    'vehicle_breakdown_profiles',
    'vehicle_charging_profiles',
    'vehicle_compliance_items',
    'vehicle_condition_snapshots',
    'vehicle_cost_entries',
    'vehicle_document_suggestions',
    'vehicle_eco_driving_profiles',
    'vehicle_events',
    'vehicle_expenses',
    'vehicle_financial_profiles',
    'vehicle_health_snapshots',
    'vehicle_inspections',
    'vehicle_maintenance_items',
    'vehicle_maintenance_planner_profiles',
    'vehicle_maintenance_schedules',
    'vehicle_photos',
    'vehicle_profiles',
    'vehicle_recall_matches',
    'vehicle_reminders',
    'vehicle_risk_assessments',
    'vehicle_risk_matches',
    'vehicle_risk_profiles',
    'vehicle_sale_preparation_profiles',
    'vehicle_sale_readiness_snapshots',
    'vehicle_share_packages',
    'vehicle_storage_checks',
    'vehicle_theft_cases',
    'vehicle_theft_profiles',
    'vehicle_usage_snapshots',
    'vehicle_warranties',
    'workshop_visit_preparations'] loop
    relation:=to_regclass('public.'||n);
    if relation is null then continue; end if;
    if not exists(select 1 from pg_class where oid=relation and relrowsecurity) or
       not exists(select 1 from pg_policy where polrelid=relation) or
       exists(select 1 from pg_policy where polrelid=relation and polroles<>array[(select oid from pg_roles where rolname='authenticated')]) then
      raise exception 'Unexpected policy on %',n;
    end if;
    execute format('revoke all on table public.%I from public, anon',n);
  end loop;
end $tables$;
