create or replace function public.get_business_staff_access()
returns text[]
language sql
stable
security invoker
set search_path = pg_catalog, public
as $function$
  select coalesce(
    (select s.permissions from public.business_staff s where s.user_id = auth.uid()),
    '{}'::text[]
  );
$function$;

create or replace function public.submit_shipment_rejected_disposition(p_shipment_id uuid, p_decision text)
returns jsonb
language sql
security invoker
set search_path = pg_catalog, public
as $function$
  select public.submit_shipment_rejected_disposition(p_shipment_id, p_decision, 'rejected');
$function$;

revoke all on function public.get_business_staff_access() from public, anon;
grant execute on function public.get_business_staff_access() to authenticated;
revoke all on function public.submit_shipment_rejected_disposition(uuid, text) from public, anon;
grant execute on function public.submit_shipment_rejected_disposition(uuid, text) to authenticated;
