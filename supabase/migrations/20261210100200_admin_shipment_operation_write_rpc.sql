-- Phase 3: apply only after the frontend release is live and verified.
-- Customers/admins must already read through the scoped RPCs at this point.
revoke select (approved_amount, payment_status, paid_at, payment_reference, payment_note)
on public.shipment_operations from authenticated;
