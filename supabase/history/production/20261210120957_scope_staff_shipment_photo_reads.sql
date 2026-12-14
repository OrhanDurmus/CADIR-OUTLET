ALTER POLICY "Staff can read shipment photos"
ON public.shipment_photos
USING (
  public.has_business_staff_permission('shipments')
  AND public.staff_can_view_shipment(shipment_id)
);