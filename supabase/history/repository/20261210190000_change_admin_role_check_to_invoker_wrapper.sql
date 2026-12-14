create or replace function public.is_business_admin_for_rejected_dispositions()
returns boolean
language sql
stable
security invoker
set search_path = pg_catalog, public
as $function$
  select auth.uid() is not null
    and private.is_business_admin_for_rejected_dispositions();
$function$;

revoke all on function public.is_business_admin_for_rejected_dispositions() from public, anon;
grant execute on function public.is_business_admin_for_rejected_dispositions() to authenticated;
