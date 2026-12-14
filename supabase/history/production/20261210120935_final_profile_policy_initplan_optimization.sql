ALTER POLICY "Restrict profile reads to owners and admins"
ON public.profiles
USING (
  (SELECT auth.uid()) = user_id
  OR (
    (SELECT is_business_admin_for_rejected_dispositions())
    AND ((SELECT auth.jwt()) ->> 'aal') = 'aal2'
  )
);