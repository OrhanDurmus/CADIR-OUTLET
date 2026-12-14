
CREATE OR REPLACE FUNCTION public.staff_can_view_shipment(p_shipment_id uuid)
RETURNS boolean
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public'
SET row_security TO 'off'
AS $function$
BEGIN
  IF auth.uid() IS NULL
     OR NOT (
       public.has_business_staff_permission('reports')
       OR public.has_business_staff_permission('shipments')
       OR public.has_business_staff_permission('customers')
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
