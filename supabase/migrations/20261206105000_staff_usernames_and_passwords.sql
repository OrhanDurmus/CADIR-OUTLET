ALTER TABLE public.business_staff
  ADD COLUMN IF NOT EXISTS username text;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.business_staff'::regclass
      AND conname = 'business_staff_username_format'
  ) THEN
    ALTER TABLE public.business_staff
      ADD CONSTRAINT business_staff_username_format
      CHECK (
        username IS NULL
        OR username ~ '^[a-z0-9][a-z0-9._-]{2,31}$'
      );
  END IF;
END;
$$;

CREATE UNIQUE INDEX IF NOT EXISTS business_staff_username_unique
  ON public.business_staff (username)
  WHERE username IS NOT NULL;

GRANT SELECT, INSERT, DELETE ON public.business_staff TO service_role;

DROP FUNCTION IF EXISTS public.admin_list_business_staff();
CREATE FUNCTION public.admin_list_business_staff()
RETURNS TABLE(user_id uuid, username text, permissions text[], created_at timestamptz)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF NOT public.is_business_admin_for_rejected_dispositions() THEN
    RAISE EXCEPTION 'Personel yönetimi yalnızca tam yetkili yöneticilere açıktır.';
  END IF;
  IF COALESCE(auth.jwt() ->> 'aal', '') <> 'aal2' THEN
    RAISE EXCEPTION 'Personel yönetimi için doğrulama uygulamasıyla oturum açın.';
  END IF;

  RETURN QUERY
  SELECT s.user_id, COALESCE(s.username, s.email), s.permissions, s.created_at
  FROM public.business_staff s
  ORDER BY s.created_at DESC;
END;
$$;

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

DROP FUNCTION IF EXISTS public.admin_upsert_business_staff_by_email(text, text[]);
DROP FUNCTION IF EXISTS public.admin_remove_business_staff(uuid);

REVOKE ALL ON FUNCTION public.admin_list_business_staff() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.admin_update_business_staff_permissions(uuid, text[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_business_staff() TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_update_business_staff_permissions(uuid, text[]) TO authenticated;

NOTIFY pgrst, 'reload schema';
