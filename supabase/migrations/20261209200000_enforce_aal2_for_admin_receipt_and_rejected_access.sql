-- Restrict legacy admin-only paths so they cannot bypass AAL2.
-- This migration is intended for the isolated Staging branch only.

DROP POLICY IF EXISTS "Admins can read payment receipts" ON storage.objects;
DROP POLICY IF EXISTS "Admins can upload payment receipts" ON storage.objects;

-- Recreate receipt access for full business admins, but require a fresh AAL2 session.
CREATE POLICY "AAL2 admins can read payment receipts"
  ON storage.objects
  FOR SELECT
  TO authenticated
  USING (
    bucket_id = 'payment-receipts'
    AND name ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/receipt$'
    AND COALESCE(auth.jwt() ->> 'aal', '') = 'aal2'
    AND (SELECT public.is_business_admin_for_rejected_dispositions())
  );

CREATE POLICY "AAL2 admins can upload payment receipts"
  ON storage.objects
  FOR INSERT
  TO authenticated
  WITH CHECK (
    bucket_id = 'payment-receipts'
    AND name ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/receipt$'
    AND COALESCE(auth.jwt() ->> 'aal', '') = 'aal2'
    AND (SELECT public.is_business_admin_for_rejected_dispositions())
  );

DROP POLICY IF EXISTS "Customers and admins can read rejected dispositions"
  ON public.shipment_rejected_dispositions;

DROP POLICY IF EXISTS "Customers and AAL2 admins can read rejected dispositions"
  ON public.shipment_rejected_dispositions;

CREATE POLICY "Customers and AAL2 admins can read rejected dispositions"
  ON public.shipment_rejected_dispositions
  FOR SELECT
  TO authenticated
  USING (
    user_id = (SELECT auth.uid())
    OR (
      COALESCE(auth.jwt() ->> 'aal', '') = 'aal2'
      AND (SELECT public.is_business_admin_for_rejected_dispositions())
    )
  );
