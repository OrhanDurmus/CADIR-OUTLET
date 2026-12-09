-- Staff accounts authenticate with their password and receive only assigned permissions.
-- Full business administrators continue to require AAL2 for every privileged permission check.
CREATE OR REPLACE FUNCTION public.has_business_staff_permission(p_permission text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $function$
  SELECT COALESCE(
    (
      (
        public.is_business_admin_for_rejected_dispositions()
        AND COALESCE(auth.jwt() ->> 'aal', '') = 'aal2'
      )
      OR EXISTS (
        SELECT 1
        FROM public.business_staff s
        WHERE s.user_id = auth.uid()
          AND p_permission = ANY(s.permissions)
      )
    ),
    false
  );
$function$;

-- Keep finance records accessible only to a full business administrator at AAL2.
DROP POLICY IF EXISTS "Admins manage business finance entries" ON public.business_finance_entries;
CREATE POLICY "Admins manage business finance entries"
ON public.business_finance_entries
FOR ALL
TO authenticated
USING (
  (SELECT public.is_business_admin_for_rejected_dispositions())
  AND COALESCE(auth.jwt() ->> 'aal', '') = 'aal2'
)
WITH CHECK (
  (SELECT public.is_business_admin_for_rejected_dispositions())
  AND COALESCE(auth.jwt() ->> 'aal', '') = 'aal2'
  AND created_by = (SELECT auth.uid())
);
