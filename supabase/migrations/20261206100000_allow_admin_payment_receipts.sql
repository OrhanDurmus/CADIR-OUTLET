DROP POLICY IF EXISTS "Admins can upload payment receipts"
  ON storage.objects;
CREATE POLICY "Admins can upload payment receipts"
  ON storage.objects
  FOR INSERT
  TO authenticated
  WITH CHECK (
    bucket_id = 'payment-receipts'
    AND name ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/receipt$'
    AND (SELECT public.is_business_admin_for_rejected_dispositions())
  );

DROP POLICY IF EXISTS "Admins can read payment receipts"
  ON storage.objects;
CREATE POLICY "Admins can read payment receipts"
  ON storage.objects
  FOR SELECT
  TO authenticated
  USING (
    bucket_id = 'payment-receipts'
    AND name ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/receipt$'
    AND (SELECT public.is_business_admin_for_rejected_dispositions())
  );
