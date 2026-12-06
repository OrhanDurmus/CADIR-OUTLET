CREATE OR REPLACE FUNCTION public.admin_update_business_staff_permissions(
  p_user_id uuid,
  p_permissions text[]
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_permissions text[];
  v_allowed_permissions text[] := ARRAY[
    'reports',
    'shipments',
    'customers',
    'memberships',
    'catalog',
    'payments',
    'settings',
    'branding'
  ]::text[];
BEGIN
  IF NOT public.is_business_admin_for_rejected_dispositions() THEN
    RAISE EXCEPTION 'Personel yetkisini yalnızca tam yetkili yöneticiler değiştirebilir.';
  END IF;
  IF COALESCE(auth.jwt() ->> 'aal', '') <> 'aal2' THEN
    RAISE EXCEPTION 'Personel yönetimi için doğrulama uygulamasıyla oturum açın.';
  END IF;
  IF p_permissions IS NULL
     OR cardinality(p_permissions) = 0
     OR array_position(p_permissions, NULL) IS NOT NULL
     OR NOT p_permissions <@ v_allowed_permissions THEN
    RAISE EXCEPTION 'Geçersiz personel yetkisi seçimi.';
  END IF;

  SELECT COALESCE(array_agg(DISTINCT permission_name), '{}'::text[])
    INTO v_permissions
  FROM unnest(p_permissions) AS permissions(permission_name);

  UPDATE public.business_staff
  SET permissions = v_permissions
  WHERE user_id = p_user_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Personel kaydı bulunamadı.';
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_update_business_staff_permissions(uuid, text[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_update_business_staff_permissions(uuid, text[]) TO authenticated;

NOTIFY pgrst, 'reload schema';
