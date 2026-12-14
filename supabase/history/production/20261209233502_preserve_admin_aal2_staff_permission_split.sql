
CREATE OR REPLACE FUNCTION public.has_business_staff_permission(p_permission text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public'
AS $function$
  SELECT COALESCE(
    auth.uid() IS NOT NULL
    AND CASE
      WHEN public.is_business_admin_for_rejected_dispositions()
        THEN COALESCE(auth.jwt() ->> 'aal', '') = 'aal2'
      ELSE EXISTS (
        SELECT 1
        FROM public.business_staff s
        WHERE s.user_id = auth.uid()
          AND p_permission = ANY(s.permissions)
      )
    END,
    false
  );
$function$;
