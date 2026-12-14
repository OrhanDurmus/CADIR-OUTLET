
create or replace function private.customer_can_read_paid_receipt(p_shipment_id text)
returns boolean
language sql
stable
security definer
set search_path to ''
as $function$
  select auth.uid() is not null
     and exists (
       select 1
       from public.shipments s
       join public.shipment_operations o on o.shipment_id = s.id
       where s.id::text = p_shipment_id
         and s.user_id = (select auth.uid())
         and o.payment_status = 'paid'
     );
$function$;

revoke all on function private.customer_can_read_paid_receipt(text) from public, anon;
grant execute on function private.customer_can_read_paid_receipt(text) to authenticated;

drop policy if exists receipt_customer_read on storage.objects;
create policy receipt_customer_read
on storage.objects
for select
to authenticated
using (
  bucket_id = 'payment-receipts'
  and name ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/receipt$'
  and (select private.customer_can_read_paid_receipt(split_part(name, '/', 1)))
);
