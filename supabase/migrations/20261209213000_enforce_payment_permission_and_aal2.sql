-- Restrict payment issue records and evidence to payment-authorized staff.
-- The shared helper requires AAL2 for business admins and the explicit
-- 'payments' permission for staff members.
DROP POLICY IF EXISTS "Admins read payment issue reports" ON public.payment_issue_reports;
DROP POLICY IF EXISTS "Admins resolve payment issue reports" ON public.payment_issue_reports;

CREATE POLICY "Admins read payment issue reports"
ON public.payment_issue_reports
FOR SELECT
TO authenticated
USING (public.has_business_staff_permission('payments'));

CREATE POLICY "Admins resolve payment issue reports"
ON public.payment_issue_reports
FOR UPDATE
TO authenticated
USING (public.has_business_staff_permission('payments'))
WITH CHECK (public.has_business_staff_permission('payments'));

DROP POLICY IF EXISTS "Admins read payment evidence" ON storage.objects;

CREATE POLICY "Admins read payment evidence"
ON storage.objects
FOR SELECT
TO authenticated
USING (
  bucket_id = 'payment-issue-evidence'
  AND public.has_business_staff_permission('payments')
);
