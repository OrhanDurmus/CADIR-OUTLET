-- Isolate shipment operation finance reads from the shared authenticated table role.
create or replace function public.admin_shipment_operations()
returns setof public.shipment_operations
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null
     or (auth.jwt() ->> 'aal') is distinct from 'aal2'
     or not exists (select 1 from public.business_admins a where a.user_id = auth.uid()) then
    raise exception 'AAL2 business administrator access required' using errcode = '42501';
  end if;
  return query select o.* from public.shipment_operations o;
end;
$$;

create or replace function public.customer_shipment_operations()
returns setof public.shipment_operations
language sql
stable
security definer
set search_path = ''
as $$
  select o.*
  from public.shipment_operations o
  join public.shipments s on s.id = o.shipment_id
  where s.user_id = auth.uid()
    and auth.uid() is not null;
$$;

revoke all on function public.admin_shipment_operations() from public, anon;
revoke all on function public.customer_shipment_operations() from public, anon;
grant execute on function public.admin_shipment_operations() to authenticated;
grant execute on function public.customer_shipment_operations() to authenticated;

-- Staff retain operational fields; sensitive finance fields are available only through
-- the two narrowly scoped RPCs above.
revoke select (approved_amount, payment_status, paid_at, payment_reference, payment_note)
on public.shipment_operations from authenticated;
