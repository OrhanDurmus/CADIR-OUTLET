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

-- Remove older permissive receipt policies. More restrictive AAL2 policies
-- (receipt_admin_read / receipt_admin_upload) already govern this bucket.
DROP POLICY IF EXISTS "Admins can upload payment receipts" ON storage.objects;
DROP POLICY IF EXISTS "Admins can read payment receipts" ON storage.objects;
