-- Administrative read-only preflight; never expose to public clients.
select public.commercial_launch_health() as commercial;
select public.promo_v7_operations_health() as promo;
select count(*) as tables_without_rls from pg_class c join pg_namespace n on n.oid=c.relnamespace
where n.nspname='public' and c.relkind in ('r','p') and not c.relrowsecurity;
select count(*) as anon_security_definer from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.prosecdef and has_function_privilege('anon',p.oid,'EXECUTE');
select count(*) as public_buckets from storage.buckets where public;
select p.proname,pg_get_function_identity_arguments(p.oid) as arguments
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.prosecdef and has_function_privilege('authenticated',p.oid,'EXECUTE') order by 1;
