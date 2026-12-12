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
