CREATE OR REPLACE FUNCTION public.staff_can_view_shipment(p_shipment_id uuid)
RETURNS boolean
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
SET row_security = off
AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM public.business_staff s
    WHERE s.user_id = auth.uid()
  ) THEN
    RETURN true;
  END IF;

  RETURN EXISTS (
    SELECT 1
    FROM public.shipments s
    WHERE s.id = p_shipment_id
      AND NOT COALESCE(s.cancelled, false)
      AND NOT EXISTS (
        SELECT 1
        FROM public.shipment_operations o
        WHERE o.shipment_id = s.id
          AND o.stage IN ('completed', 'rejected')
      )
  );
END;
$$;

REVOKE ALL ON FUNCTION public.staff_can_view_shipment(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.staff_can_view_shipment(uuid) TO authenticated;

DROP POLICY IF EXISTS "Restrict staff visibility to open shipments"
  ON public.shipments;
CREATE POLICY "Restrict staff visibility to open shipments"
  ON public.shipments
  AS RESTRICTIVE
  FOR SELECT
  TO authenticated
  USING (public.staff_can_view_shipment(id));

DROP POLICY IF EXISTS "Restrict staff visibility to open shipment operations"
  ON public.shipment_operations;
CREATE POLICY "Restrict staff visibility to open shipment operations"
  ON public.shipment_operations
  AS RESTRICTIVE
  FOR SELECT
  TO authenticated
  USING (
    public.staff_can_view_shipment(shipment_id)
    AND (
      NOT EXISTS (
        SELECT 1
        FROM public.business_staff s
        WHERE s.user_id = auth.uid()
      )
      OR stage IN ('pending', 'in_transit', 'received', 'weighed')
    )
  );

NOTIFY pgrst, 'reload schema';
