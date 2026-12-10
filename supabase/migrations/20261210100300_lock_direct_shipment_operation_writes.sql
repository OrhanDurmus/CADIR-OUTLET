-- Phase 4: apply after the compatible frontend is deployed and smoke-tested.
-- Direct staff writes remain limited to operational fields; admin writes use
-- the AAL2 SECURITY DEFINER RPC installed in the preceding phase.
revoke insert, update on public.shipment_operations from authenticated;

revoke insert (
  shipment_id, stage, tracking_number, actual_kg, approved_amount,
  payment_status, updated_at, actual_items, paid_at, photo_retention_hold,
  payment_reference, payment_note, gross_kg, fire_kg, fire_percentage, weighed_items
) on public.shipment_operations from authenticated;

revoke update (
  shipment_id, stage, tracking_number, actual_kg, approved_amount,
  payment_status, updated_at, actual_items, paid_at, photo_retention_hold,
  payment_reference, payment_note, gross_kg, fire_kg, fire_percentage, weighed_items
) on public.shipment_operations from authenticated;

grant insert (
  shipment_id, stage, tracking_number, actual_kg, actual_items, weighed_items, updated_at
) on public.shipment_operations to authenticated;

grant update (
  stage, tracking_number, actual_kg, actual_items, weighed_items, updated_at
) on public.shipment_operations to authenticated;

drop function if exists public.customer_shipment_operations();

create function public.customer_shipment_operations()
returns table (
  shipment_id uuid,
  stage text,
  tracking_number text,
  actual_kg numeric,
  approved_amount numeric,
  payment_status text,
  updated_at timestamptz,
  actual_items jsonb,
  paid_at timestamptz,
  photo_retention_hold boolean,
  payment_reference text,
  payment_note text,
  gross_kg numeric,
  fire_kg numeric,
  fire_percentage numeric
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    o.shipment_id, o.stage, o.tracking_number, o.actual_kg,
    o.approved_amount, o.payment_status, o.updated_at, o.actual_items,
    o.paid_at, o.photo_retention_hold, o.payment_reference, o.payment_note,
    o.gross_kg, o.fire_kg, o.fire_percentage
  from public.shipment_operations o
  join public.shipments s on s.id = o.shipment_id
  where auth.uid() is not null
    and s.user_id = auth.uid();
$$;

revoke all on function public.customer_shipment_operations() from public, anon;
grant execute on function public.customer_shipment_operations() to authenticated;

revoke select on public.shipment_operations from authenticated;
revoke select (
  shipment_id, stage, tracking_number, actual_kg, approved_amount,
  payment_status, updated_at, actual_items, paid_at, photo_retention_hold,
  payment_reference, payment_note, gross_kg, fire_kg, fire_percentage, weighed_items
) on public.shipment_operations from authenticated;
grant select (
  shipment_id, stage, tracking_number, actual_kg, updated_at, actual_items,
  photo_retention_hold
) on public.shipment_operations to authenticated;

revoke insert, update on public.shipment_operations from anon, public;
notify pgrst, 'reload schema';
