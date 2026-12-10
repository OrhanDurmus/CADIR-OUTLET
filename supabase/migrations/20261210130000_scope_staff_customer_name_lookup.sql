-- Restrict shipment/report staff customer-name lookups to customers
-- attached to shipments they are currently allowed to view.
-- Customer-permission staff and AAL2 business admins retain name search.
create or replace function public.admin_list_customer_names(
  p_user_ids uuid[] default null,
  p_search text default null,
  p_limit integer default 100
)
returns table(user_id uuid, full_name text)
language plpgsql
stable
security definer
set search_path = pg_catalog, public
as $$
declare
  v_is_admin boolean := public.is_business_admin_for_rejected_dispositions();
  v_has_customers boolean := public.has_business_staff_permission('customers');
  v_has_reports boolean := public.has_business_staff_permission('reports');
  v_has_shipments boolean := public.has_business_staff_permission('shipments');
begin
  if v_is_admin then
    if coalesce(auth.jwt() ->> 'aal', '') <> 'aal2' then
      raise exception 'Müşteri adları için yönetici doğrulaması gerekli.';
    end if;
  elsif v_has_customers then
    null;
  elsif (v_has_reports or v_has_shipments)
    and p_user_ids is not null
    and cardinality(p_user_ids) between 1 and 100
    and nullif(btrim(p_search), '') is null
    and not exists (
      select 1
      from unnest(p_user_ids) as requested(user_id)
      where not exists (
        select 1
        from public.shipments s
        where s.user_id = requested.user_id
          and public.staff_can_view_shipment(s.id)
      )
    ) then
    null;
  else
    raise exception 'Müşteri adlarını görüntüleme yetkisi gerekli.';
  end if;

  return query
  select p.user_id, p.full_name::text
  from public.profiles p
  where (p_user_ids is null or p.user_id = any(p_user_ids))
    and (
      nullif(btrim(p_search), '') is null
      or (v_is_admin or v_has_customers)
        and p.full_name ilike '%' || btrim(p_search) || '%'
    )
  order by p.full_name nulls last
  limit least(greatest(coalesce(p_limit, 100), 1), 500);
end;
$$;

revoke all on function public.admin_list_customer_names(uuid[], text, integer) from public, anon;
grant execute on function public.admin_list_customer_names(uuid[], text, integer) to authenticated;

notify pgrst, 'reload schema';
