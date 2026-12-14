revoke select (approved_amount, payment_status, paid_at, payment_reference, payment_note)
on public.shipment_operations from authenticated;