DROP POLICY IF EXISTS "Staff can read customer profiles"
  ON public.profiles;

DROP POLICY IF EXISTS "Restrict profile reads to owners and admins"
  ON public.profiles;
CREATE POLICY "Restrict profile reads to owners and admins"
  ON public.profiles
  AS RESTRICTIVE
  FOR SELECT
  TO authenticated
  USING (
    auth.uid() = user_id
    OR (
      public.is_business_admin_for_rejected_dispositions()
      AND COALESCE(auth.jwt() ->> 'aal', '') = 'aal2'
    )
  );

CREATE OR REPLACE FUNCTION public.admin_list_customer_names(
  p_user_ids uuid[] DEFAULT NULL,
  p_search text DEFAULT NULL,
  p_limit integer DEFAULT 100
)
RETURNS TABLE(user_id uuid, full_name text)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF NOT public.is_business_admin_for_rejected_dispositions()
     AND NOT (
       public.has_business_staff_permission('reports')
       OR public.has_business_staff_permission('shipments')
       OR public.has_business_staff_permission('customers')
     ) THEN
    RAISE EXCEPTION 'Müşteri adlarını görüntüleme yetkisi gerekli.';
  END IF;
  IF COALESCE(auth.jwt() ->> 'aal', '') <> 'aal2' THEN
    RAISE EXCEPTION 'Müşteri adları için doğrulama uygulamasıyla oturum açın.';
  END IF;

  RETURN QUERY
  SELECT p.user_id, p.full_name::text
  FROM public.profiles p
  WHERE (p_user_ids IS NULL OR p.user_id = ANY(p_user_ids))
    AND (
      NULLIF(btrim(p_search), '') IS NULL
      OR p.full_name ILIKE '%' || btrim(p_search) || '%'
    )
  ORDER BY p.full_name NULLS LAST
  LIMIT LEAST(GREATEST(COALESCE(p_limit, 100), 1), 500);
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_customer_profile_count()
RETURNS bigint
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_count bigint;
BEGIN
  IF NOT public.is_business_admin_for_rejected_dispositions()
     AND NOT public.has_business_staff_permission('reports') THEN
    RAISE EXCEPTION 'Müşteri sayısını görüntüleme yetkisi gerekli.';
  END IF;
  IF COALESCE(auth.jwt() ->> 'aal', '') <> 'aal2' THEN
    RAISE EXCEPTION 'Müşteri sayısı için doğrulama uygulamasıyla oturum açın.';
  END IF;

  SELECT count(*) INTO v_count
  FROM public.profiles;

  RETURN v_count;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_customer_names(uuid[], text, integer) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.admin_customer_profile_count() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_customer_names(uuid[], text, integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_customer_profile_count() TO authenticated;

NOTIFY pgrst, 'reload schema';
