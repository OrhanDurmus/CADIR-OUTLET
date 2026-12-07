-- Require a current AAL2 session before administrators can read
-- staff-access records or rejected-disposition decisions directly.
-- Customers and staff retain only their own/permission-scoped access.

DROP POLICY IF EXISTS "Admins and staff can read business staff access"
  ON public.business_staff;

CREATE POLICY "Admins and staff can read business staff access"
  ON public.business_staff
  FOR SELECT
  TO authenticated
  USING (
    user_id = (SELECT auth.uid())
    OR (
      (SELECT public.is_business_admin_for_rejected_dispositions())
      AND COALESCE(auth.jwt() ->> 'aal', '') = 'aal2'
    )
  );

DROP POLICY IF EXISTS "Customers and admins can read rejected dispositions"
  ON public.shipment_rejected_dispositions;

CREATE POLICY "Customers and admins can read rejected dispositions"
  ON public.shipment_rejected_dispositions
  FOR SELECT
  TO authenticated
  USING (
    user_id = (SELECT auth.uid())
    OR (
      (SELECT public.is_business_admin_for_rejected_dispositions())
      AND COALESCE(auth.jwt() ->> 'aal', '') = 'aal2'
    )
  );

NOTIFY pgrst, 'reload schema';

-- Keep the legacy receipt policy names used by the current admin UI,
-- but require AAL2 on both. Do not rely on a separate permissive policy:
-- PostgreSQL combines permissive policies with OR.
DROP POLICY IF EXISTS "Admins can upload payment receipts" ON storage.objects;
CREATE POLICY "Admins can upload payment receipts"
  ON storage.objects
  FOR INSERT
  TO authenticated
  WITH CHECK (
    bucket_id = 'payment-receipts'
    AND name ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/receipt$'
    AND (SELECT public.is_business_admin_for_rejected_dispositions())
    AND COALESCE(auth.jwt() ->> 'aal', '') = 'aal2'
  );

DROP POLICY IF EXISTS "Admins can read payment receipts" ON storage.objects;
CREATE POLICY "Admins can read payment receipts"
  ON storage.objects
  FOR SELECT
  TO authenticated
  USING (
    bucket_id = 'payment-receipts'
    AND name ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/receipt$'
    AND (SELECT public.is_business_admin_for_rejected_dispositions())
    AND COALESCE(auth.jwt() ->> 'aal', '') = 'aal2'
  );
