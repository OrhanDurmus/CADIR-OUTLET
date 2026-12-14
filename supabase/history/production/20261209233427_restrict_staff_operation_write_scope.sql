
DROP POLICY IF EXISTS "Staff can insert shipment operations" ON public.shipment_operations;
CREATE POLICY "Staff can insert shipment operations"
ON public.shipment_operations
FOR INSERT
TO authenticated
WITH CHECK (
  public.has_business_staff_permission('shipments')
  AND public.staff_can_view_shipment(shipment_id)
);

DROP POLICY IF EXISTS "Staff can update shipment operations" ON public.shipment_operations;
CREATE POLICY "Staff can update shipment operations"
ON public.shipment_operations
FOR UPDATE
TO authenticated
USING (
  public.has_business_staff_permission('shipments')
  AND public.staff_can_view_shipment(shipment_id)
)
WITH CHECK (
  public.has_business_staff_permission('shipments')
  AND public.staff_can_view_shipment(shipment_id)
);
