-- Run staff authorization before server-derived catalog weighing amounts.
-- Rollback: ALTER TRIGGER a_00_shipment_operations_staff_limits ON public.shipment_operations RENAME TO shipment_operations_staff_limits;
ALTER TRIGGER shipment_operations_staff_limits ON public.shipment_operations RENAME TO a_00_shipment_operations_staff_limits;
