ALTER POLICY "Admins read payment issue reports"
ON public.payment_issue_reports
USING (
  ((SELECT auth.jwt()) ->> 'aal') = 'aal2'
  AND (SELECT has_business_staff_permission('payments'))
);

ALTER POLICY "Admins resolve payment issue reports"
ON public.payment_issue_reports
USING (
  ((SELECT auth.jwt()) ->> 'aal') = 'aal2'
  AND (SELECT has_business_staff_permission('payments'))
)
WITH CHECK (
  ((SELECT auth.jwt()) ->> 'aal') = 'aal2'
  AND (SELECT has_business_staff_permission('payments'))
);