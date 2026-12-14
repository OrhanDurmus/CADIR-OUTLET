
CREATE OR REPLACE FUNCTION public.has_business_staff_permission(p_permission text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public'
AS $function$
  SELECT COALESCE(
    auth.uid() IS NOT NULL
    AND (
      (
        public.is_business_admin_for_rejected_dispositions()
        AND COALESCE(auth.jwt() ->> 'aal', '') = 'aal2'
      )
      OR EXISTS (
        SELECT 1
        FROM public.business_staff s
        WHERE s.user_id = auth.uid()
          AND p_permission = ANY(s.permissions)
      )
    ),
    false
  );
$function$;

CREATE OR REPLACE FUNCTION public.staff_can_view_shipment(p_shipment_id uuid)
RETURNS boolean
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public'
SET row_security TO 'off'
AS $function$
BEGIN
  IF auth.uid() IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.business_staff s WHERE s.user_id = auth.uid()
  ) THEN
    RETURN false;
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
$function$;

DROP POLICY IF EXISTS "Restrict staff visibility to open shipments" ON public.shipments;
DROP POLICY IF EXISTS "Staff can read shipments" ON public.shipments;
CREATE POLICY "Staff can read shipments"
ON public.shipments
FOR SELECT
TO authenticated
USING (
  public.staff_can_view_shipment(id)
  AND (
    public.has_business_staff_permission('reports')
    OR public.has_business_staff_permission('shipments')
    OR public.has_business_staff_permission('customers')
  )
);

DROP POLICY IF EXISTS "Restrict staff visibility to open shipment operations" ON public.shipment_operations;
DROP POLICY IF EXISTS "Staff can read shipment operations" ON public.shipment_operations;
CREATE POLICY "Staff can read shipment operations"
ON public.shipment_operations
FOR SELECT
TO authenticated
USING (
  public.staff_can_view_shipment(shipment_id)
  AND (
    public.has_business_staff_permission('reports')
    OR public.has_business_staff_permission('shipments')
    OR public.has_business_staff_permission('customers')
  )
);

DROP POLICY IF EXISTS "Staff can read shipment items" ON public.shipment_items;
CREATE POLICY "Staff can read shipment items"
ON public.shipment_items
FOR SELECT
TO authenticated
USING (
  public.staff_can_view_shipment(shipment_id)
  AND public.has_business_staff_permission('shipments')
);
