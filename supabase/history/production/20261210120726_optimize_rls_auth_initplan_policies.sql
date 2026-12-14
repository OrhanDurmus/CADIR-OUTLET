ALTER POLICY "Admins read payment issue reports"
ON public.payment_issue_reports
USING (
  (SELECT COALESCE(auth.jwt() ->> 'aal', '') = 'aal2')
  AND (SELECT has_business_staff_permission('payments'))
);

ALTER POLICY "Admins resolve payment issue reports"
ON public.payment_issue_reports
USING (
  (SELECT COALESCE(auth.jwt() ->> 'aal', '') = 'aal2')
  AND (SELECT has_business_staff_permission('payments'))
)
WITH CHECK (
  (SELECT COALESCE(auth.jwt() ->> 'aal', '') = 'aal2')
  AND (SELECT has_business_staff_permission('payments'))
);

ALTER POLICY "Customers create own payment issue reports"
ON public.payment_issue_reports
WITH CHECK (
  user_id = (SELECT auth.uid())
  AND EXISTS (
    SELECT 1
    FROM public.shipments s
    WHERE s.id = payment_issue_reports.shipment_id
      AND s.user_id = (SELECT auth.uid())
  )
);

ALTER POLICY "Restrict profile reads to owners and admins"
ON public.profiles
USING (
  (SELECT auth.uid()) = user_id
  OR (
    (SELECT is_business_admin_for_rejected_dispositions())
    AND (SELECT COALESCE(auth.jwt() ->> 'aal', '') = 'aal2')
  )
);