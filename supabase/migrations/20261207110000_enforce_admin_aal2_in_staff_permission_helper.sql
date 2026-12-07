-- Keep the no-MFA staff workflow separate from administrator authorization.
-- If a user is a business administrator, AAL2 is mandatory even if the same
-- user also has a business_staff row. Ordinary staff remain permission-scoped
-- and do not require MFA, as intended by 20261206112000_staff_without_mfa.sql.

CREATE OR REPLACE FUNCTION public.has_business_staff_permission(p_permission text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  SELECT CASE
    WHEN (SELECT public.is_business_admin_for_rejected_dispositions()) THEN
      COALESCE(auth.jwt() ->> 'aal', '') = 'aal2'
    ELSE
      EXISTS (
        SELECT 1
        FROM public.business_staff s
        WHERE s.user_id = auth.uid()
          AND p_permission = ANY(s.permissions)
      )
  END;
$$;

REVOKE ALL ON FUNCTION public.has_business_staff_permission(text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.has_business_staff_permission(text)
  TO authenticated;

NOTIFY pgrst, 'reload schema';
