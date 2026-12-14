ALTER POLICY "AAL2 admins read suspension requests"
ON public.account_suspension_requests
USING (
  ((SELECT auth.jwt()) ->> 'aal') = 'aal2'
  AND EXISTS (
    SELECT 1 FROM public.business_admins a
    WHERE a.user_id = (SELECT auth.uid())
  )
);

ALTER POLICY "AAL2 admins update suspension requests"
ON public.account_suspension_requests
USING (
  ((SELECT auth.jwt()) ->> 'aal') = 'aal2'
  AND EXISTS (
    SELECT 1 FROM public.business_admins a
    WHERE a.user_id = (SELECT auth.uid())
  )
)
WITH CHECK (
  ((SELECT auth.jwt()) ->> 'aal') = 'aal2'
  AND EXISTS (
    SELECT 1 FROM public.business_admins a
    WHERE a.user_id = (SELECT auth.uid())
  )
);

ALTER POLICY "AAL2 admins read suspensions"
ON public.account_suspensions
USING (
  ((SELECT auth.jwt()) ->> 'aal') = 'aal2'
  AND EXISTS (
    SELECT 1 FROM public.business_admins a
    WHERE a.user_id = (SELECT auth.uid())
  )
);

ALTER POLICY "Admins manage business finance entries"
ON public.business_finance_entries
USING (
  (SELECT is_business_admin_for_rejected_dispositions())
  AND COALESCE((SELECT auth.jwt()) ->> 'aal', '') = 'aal2'
)
WITH CHECK (
  (SELECT is_business_admin_for_rejected_dispositions())
  AND COALESCE((SELECT auth.jwt()) ->> 'aal', '') = 'aal2'
  AND created_by = (SELECT auth.uid())
);

ALTER POLICY "Admins and staff can read business staff access"
ON public.business_staff
USING (
  user_id = (SELECT auth.uid())
  OR (
    (SELECT is_business_admin_for_rejected_dispositions())
    AND ((SELECT auth.jwt()) ->> 'aal') = 'aal2'
  )
);

ALTER POLICY "AAL2 admins read callback requests"
ON public.callback_requests
USING (
  ((SELECT auth.jwt()) ->> 'aal') = 'aal2'
  AND EXISTS (
    SELECT 1 FROM public.business_admins a
    WHERE a.user_id = (SELECT auth.uid())
  )
);

ALTER POLICY "AAL2 admins update callback requests"
ON public.callback_requests
USING (
  ((SELECT auth.jwt()) ->> 'aal') = 'aal2'
  AND EXISTS (
    SELECT 1 FROM public.business_admins a
    WHERE a.user_id = (SELECT auth.uid())
  )
)
WITH CHECK (
  ((SELECT auth.jwt()) ->> 'aal') = 'aal2'
  AND EXISTS (
    SELECT 1 FROM public.business_admins a
    WHERE a.user_id = (SELECT auth.uid())
  )
);

ALTER POLICY "Customers and AAL2 admins can read rejected dispositions"
ON public.shipment_rejected_dispositions
USING (
  user_id = (SELECT auth.uid())
  OR (
    COALESCE((SELECT auth.jwt()) ->> 'aal', '') = 'aal2'
    AND (SELECT is_business_admin_for_rejected_dispositions())
  )
);