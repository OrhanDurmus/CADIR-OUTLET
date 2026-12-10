-- Apply only after the application release uses the scoped RPCs.
revoke select (approved_amount, payment_status, paid_at, payment_reference, payment_note)
on public.shipment_operations from authenticated;
