-- Restrict payment issue records and evidence to payment-authorized staff.
-- Explicit AAL2 is required for both full admins and permissioned staff.
DROP POLICY IF EXISTS "Admins read payment issue reports" ON public.payment_issue_reports;
DROP POLICY IF EXISTS "Admins resolve payment issue reports" ON public.payment_issue_reports;

CREATE POLICY "Admins read payment issue reports"
ON public.payment_issue_reports
FOR SELECT
TO authenticated
USING (
  COALESCE(auth.jwt() ->> 'aal', '') = 'aal2'
  AND public.has_business_staff_permission('payments')
);

CREATE POLICY "Admins resolve payment issue reports"
ON public.payment_issue_reports
FOR UPDATE
TO authenticated
USING (
  COALESCE(auth.jwt() ->> 'aal', '') = 'aal2'
  AND public.has_business_staff_permission('payments')
)
WITH CHECK (
  COALESCE(auth.jwt() ->> 'aal', '') = 'aal2'
  AND public.has_business_staff_permission('payments')
);

DROP POLICY IF EXISTS "Admins read payment evidence" ON storage.objects;

CREATE POLICY "Admins read payment evidence"
ON storage.objects
FOR SELECT
TO authenticated
USING (
  bucket_id = 'payment-issue-evidence'
  AND COALESCE(auth.jwt() ->> 'aal', '') = 'aal2'
  AND public.has_business_staff_permission('payments')
);
