-- Enforce a fresh AAL2 session for every staff permission check.
-- The production definition was found to omit AAL2 from the staff branch,
-- allowing permissioned staff sessions to pass this shared helper at AAL1.
CREATE OR REPLACE FUNCTION public.has_business_staff_permission(p_permission text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $function$
  SELECT COALESCE(
    (auth.jwt() ->> 'aal' = 'aal2')
    AND (
      public.is_business_admin_for_rejected_dispositions()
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
