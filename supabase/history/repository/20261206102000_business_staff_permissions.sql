CREATE TABLE IF NOT EXISTS public.business_staff (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  email text NOT NULL,
  permissions text[] NOT NULL,
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT business_staff_permissions_check CHECK (
    permissions <@ ARRAY[
      'reports',
      'shipments',
      'customers',
      'memberships',
      'catalog',
      'payments',
      'settings',
      'branding'
    ]::text[]
  ),
  CONSTRAINT business_staff_permissions_nonempty CHECK (cardinality(permissions) > 0),
  CONSTRAINT business_staff_permissions_no_null CHECK (
    array_position(permissions, NULL) IS NULL
  )
);

ALTER TABLE public.business_staff ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.business_staff FROM anon, authenticated;
GRANT SELECT ON public.business_staff TO authenticated;

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shipments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shipment_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shipment_operations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shipment_archive ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shipment_photos ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shipment_rejected_dispositions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.star_memberships ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.business_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.app_content ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clothing_categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payment_methods ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Admins and staff can read business staff access"
  ON public.business_staff;
CREATE POLICY "Admins and staff can read business staff access"
  ON public.business_staff
  FOR SELECT
  TO authenticated
  USING (
    user_id = (SELECT auth.uid())
    OR (SELECT public.is_business_admin_for_rejected_dispositions())
  );

CREATE OR REPLACE FUNCTION public.get_business_staff_access()
RETURNS text[]
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  SELECT COALESCE(
    (SELECT s.permissions FROM public.business_staff s WHERE s.user_id = auth.uid()),
    '{}'::text[]
  );
$$;

CREATE OR REPLACE FUNCTION public.has_business_staff_permission(p_permission text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  SELECT COALESCE(
    public.is_business_admin_for_rejected_dispositions()
    OR EXISTS (
      SELECT 1
      FROM public.business_staff s
      WHERE s.user_id = auth.uid()
        AND p_permission = ANY(s.permissions)
        AND auth.jwt() ->> 'aal' = 'aal2'
    ),
    false
  );
$$;

CREATE OR REPLACE FUNCTION public.admin_list_business_staff()
RETURNS TABLE(user_id uuid, email text, permissions text[], created_at timestamptz)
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
  SELECT s.user_id, s.email, s.permissions, s.created_at
  FROM public.business_staff s
  ORDER BY s.created_at DESC;
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_upsert_business_staff_by_email(
  p_email text,
  p_permissions text[]
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
DECLARE
  v_email text := lower(btrim(p_email));
  v_user_id uuid;
  v_confirmed_at timestamptz;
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
  IF v_email IS NULL OR v_email = '' THEN
    RAISE EXCEPTION 'Personel e-posta adresi gereklidir.';
  END IF;
  IF p_permissions IS NULL
     OR cardinality(p_permissions) = 0
     OR array_position(p_permissions, NULL) IS NOT NULL
     OR NOT p_permissions <@ v_allowed_permissions THEN
    RAISE EXCEPTION 'Geçersiz personel yetkisi seçimi.';
  END IF;

  SELECT u.id, u.email_confirmed_at
    INTO v_user_id, v_confirmed_at
  FROM auth.users u
  WHERE lower(u.email) = v_email
  LIMIT 1;

  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Bu e-posta ile Supabase hesabı bulunamadı. Personel önce hesap oluşturmalıdır.';
  END IF;
  IF v_confirmed_at IS NULL THEN
    RAISE EXCEPTION 'Personel e-posta adresini doğruladıktan sonra eklenebilir.';
  END IF;
  IF EXISTS (SELECT 1 FROM public.business_admins a WHERE a.user_id = v_user_id) THEN
    RAISE EXCEPTION 'Tam yetkili yönetici hesabı personel olarak sınırlandırılamaz.';
  END IF;

  SELECT COALESCE(array_agg(DISTINCT permission_name), '{}'::text[])
    INTO v_permissions
  FROM unnest(p_permissions) AS permissions(permission_name);

  INSERT INTO public.business_staff (user_id, email, permissions, created_by)
  VALUES (v_user_id, v_email, v_permissions, auth.uid())
  ON CONFLICT (user_id) DO UPDATE
    SET email = EXCLUDED.email,
        permissions = EXCLUDED.permissions;

  RETURN v_user_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_remove_business_staff(p_user_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF NOT public.is_business_admin_for_rejected_dispositions() THEN
    RAISE EXCEPTION 'Personeli yalnızca tam yetkili yöneticiler kaldırabilir.';
  END IF;
  IF COALESCE(auth.jwt() ->> 'aal', '') <> 'aal2' THEN
    RAISE EXCEPTION 'Personel yönetimi için doğrulama uygulamasıyla oturum açın.';
  END IF;
  DELETE FROM public.business_staff WHERE user_id = p_user_id;
END;
$$;

REVOKE ALL ON FUNCTION public.get_business_staff_access() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.has_business_staff_permission(text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.admin_list_business_staff() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.admin_upsert_business_staff_by_email(text, text[]) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.admin_remove_business_staff(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_business_staff_access() TO authenticated;
GRANT EXECUTE ON FUNCTION public.has_business_staff_permission(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_list_business_staff() TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_upsert_business_staff_by_email(text, text[]) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_remove_business_staff(uuid) TO authenticated;

DROP POLICY IF EXISTS "Staff can read customer profiles"
  ON public.profiles;
CREATE POLICY "Staff can read customer profiles"
  ON public.profiles FOR SELECT TO authenticated
  USING (
    (SELECT public.has_business_staff_permission('reports'))
    OR (SELECT public.has_business_staff_permission('shipments'))
    OR (SELECT public.has_business_staff_permission('customers'))
  );

DROP POLICY IF EXISTS "Staff can read shipments"
  ON public.shipments;
CREATE POLICY "Staff can read shipments"
  ON public.shipments FOR SELECT TO authenticated
  USING (
    (SELECT public.has_business_staff_permission('reports'))
    OR (SELECT public.has_business_staff_permission('shipments'))
    OR (SELECT public.has_business_staff_permission('customers'))
  );

DROP POLICY IF EXISTS "Staff can read shipment items"
  ON public.shipment_items;
CREATE POLICY "Staff can read shipment items"
  ON public.shipment_items FOR SELECT TO authenticated
  USING ((SELECT public.has_business_staff_permission('shipments')));

DROP POLICY IF EXISTS "Staff can read shipment operations"
  ON public.shipment_operations;
CREATE POLICY "Staff can read shipment operations"
  ON public.shipment_operations FOR SELECT TO authenticated
  USING (
    (SELECT public.has_business_staff_permission('reports'))
    OR (SELECT public.has_business_staff_permission('shipments'))
    OR (SELECT public.has_business_staff_permission('customers'))
  );
DROP POLICY IF EXISTS "Staff can insert shipment operations"
  ON public.shipment_operations;
CREATE POLICY "Staff can insert shipment operations"
  ON public.shipment_operations FOR INSERT TO authenticated
  WITH CHECK ((SELECT public.has_business_staff_permission('shipments')));
DROP POLICY IF EXISTS "Staff can update shipment operations"
  ON public.shipment_operations;
CREATE POLICY "Staff can update shipment operations"
  ON public.shipment_operations FOR UPDATE TO authenticated
  USING ((SELECT public.has_business_staff_permission('shipments')))
  WITH CHECK ((SELECT public.has_business_staff_permission('shipments')));

DROP POLICY IF EXISTS "Staff can read shipment archives"
  ON public.shipment_archive;
CREATE POLICY "Staff can read shipment archives"
  ON public.shipment_archive FOR SELECT TO authenticated
  USING ((SELECT public.has_business_staff_permission('shipments')));
DROP POLICY IF EXISTS "Staff can insert shipment archives"
  ON public.shipment_archive;
CREATE POLICY "Staff can insert shipment archives"
  ON public.shipment_archive FOR INSERT TO authenticated
  WITH CHECK ((SELECT public.has_business_staff_permission('shipments')));
DROP POLICY IF EXISTS "Staff can delete shipment archives"
  ON public.shipment_archive;
CREATE POLICY "Staff can delete shipment archives"
  ON public.shipment_archive FOR DELETE TO authenticated
  USING ((SELECT public.has_business_staff_permission('shipments')));

DO $$
DECLARE
  v_kind "char";
BEGIN
  SELECT c.relkind
    INTO v_kind
  FROM pg_class c
  WHERE c.oid = to_regclass('public.shipment_bank_recipients');

  IF v_kind IN ('r', 'p') THEN
    EXECUTE 'ALTER TABLE public.shipment_bank_recipients ENABLE ROW LEVEL SECURITY';
    EXECUTE 'DROP POLICY IF EXISTS "Staff can read shipment bank recipients" ON public.shipment_bank_recipients';
    EXECUTE 'CREATE POLICY "Staff can read shipment bank recipients" ON public.shipment_bank_recipients FOR SELECT TO authenticated USING ((SELECT public.has_business_staff_permission(''shipments'')))';
  END IF;
END;
$$;

DROP POLICY IF EXISTS "Staff can read shipment photos"
  ON public.shipment_photos;
CREATE POLICY "Staff can read shipment photos"
  ON public.shipment_photos FOR SELECT TO authenticated
  USING ((SELECT public.has_business_staff_permission('shipments')));

DROP POLICY IF EXISTS "Staff can read rejected dispositions"
  ON public.shipment_rejected_dispositions;
CREATE POLICY "Staff can read rejected dispositions"
  ON public.shipment_rejected_dispositions FOR SELECT TO authenticated
  USING ((SELECT public.has_business_staff_permission('shipments')));

DROP POLICY IF EXISTS "Staff can read star memberships"
  ON public.star_memberships;
CREATE POLICY "Staff can read star memberships"
  ON public.star_memberships FOR SELECT TO authenticated
  USING (
    (SELECT public.has_business_staff_permission('reports'))
    OR (SELECT public.has_business_staff_permission('customers'))
    OR (SELECT public.has_business_staff_permission('memberships'))
  );
DROP POLICY IF EXISTS "Staff can insert star memberships"
  ON public.star_memberships;
CREATE POLICY "Staff can insert star memberships"
  ON public.star_memberships FOR INSERT TO authenticated
  WITH CHECK ((SELECT public.has_business_staff_permission('memberships')));
DROP POLICY IF EXISTS "Staff can update star memberships"
  ON public.star_memberships;
CREATE POLICY "Staff can update star memberships"
  ON public.star_memberships FOR UPDATE TO authenticated
  USING ((SELECT public.has_business_staff_permission('memberships')))
  WITH CHECK ((SELECT public.has_business_staff_permission('memberships')));

DROP POLICY IF EXISTS "Staff can read business settings"
  ON public.business_settings;
CREATE POLICY "Staff can read business settings"
  ON public.business_settings FOR SELECT TO authenticated
  USING ((SELECT public.has_business_staff_permission('settings')));
DROP POLICY IF EXISTS "Staff can update business settings"
  ON public.business_settings;
CREATE POLICY "Staff can update business settings"
  ON public.business_settings FOR UPDATE TO authenticated
  USING ((SELECT public.has_business_staff_permission('settings')))
  WITH CHECK ((SELECT public.has_business_staff_permission('settings')));

DROP POLICY IF EXISTS "Staff can read app content"
  ON public.app_content;
CREATE POLICY "Staff can read app content"
  ON public.app_content FOR SELECT TO authenticated
  USING ((SELECT public.has_business_staff_permission('branding')));
DROP POLICY IF EXISTS "Staff can update app content"
  ON public.app_content;
CREATE POLICY "Staff can update app content"
  ON public.app_content FOR UPDATE TO authenticated
  USING ((SELECT public.has_business_staff_permission('branding')))
  WITH CHECK ((SELECT public.has_business_staff_permission('branding')));

DROP POLICY IF EXISTS "Staff can read clothing categories"
  ON public.clothing_categories;
CREATE POLICY "Staff can read clothing categories"
  ON public.clothing_categories FOR SELECT TO authenticated
  USING ((SELECT public.has_business_staff_permission('catalog')));
DROP POLICY IF EXISTS "Staff can insert clothing categories"
  ON public.clothing_categories;
CREATE POLICY "Staff can insert clothing categories"
  ON public.clothing_categories FOR INSERT TO authenticated
  WITH CHECK ((SELECT public.has_business_staff_permission('catalog')));
DROP POLICY IF EXISTS "Staff can update clothing categories"
  ON public.clothing_categories;
CREATE POLICY "Staff can update clothing categories"
  ON public.clothing_categories FOR UPDATE TO authenticated
  USING ((SELECT public.has_business_staff_permission('catalog')))
  WITH CHECK ((SELECT public.has_business_staff_permission('catalog')));

DROP POLICY IF EXISTS "Staff can read payment methods"
  ON public.payment_methods;
CREATE POLICY "Staff can read payment methods"
  ON public.payment_methods FOR SELECT TO authenticated
  USING ((SELECT public.has_business_staff_permission('payments')));
DROP POLICY IF EXISTS "Staff can insert payment methods"
  ON public.payment_methods;
CREATE POLICY "Staff can insert payment methods"
  ON public.payment_methods FOR INSERT TO authenticated
  WITH CHECK ((SELECT public.has_business_staff_permission('payments')));
DROP POLICY IF EXISTS "Staff can update payment methods"
  ON public.payment_methods;
CREATE POLICY "Staff can update payment methods"
  ON public.payment_methods FOR UPDATE TO authenticated
  USING ((SELECT public.has_business_staff_permission('payments')))
  WITH CHECK ((SELECT public.has_business_staff_permission('payments')));

DROP POLICY IF EXISTS "Staff can read garment photos"
  ON storage.objects;
CREATE POLICY "Staff can read garment photos"
  ON storage.objects FOR SELECT TO authenticated
  USING (
    bucket_id = 'garment-photos'
    AND (SELECT public.has_business_staff_permission('shipments'))
  );

DROP POLICY IF EXISTS "Staff can read payment receipts"
  ON storage.objects;
CREATE POLICY "Staff can read payment receipts"
  ON storage.objects FOR SELECT TO authenticated
  USING (
    bucket_id = 'payment-receipts'
    AND name ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/receipt$'
    AND (SELECT public.has_business_staff_permission('shipments'))
  );
DROP POLICY IF EXISTS "Staff can upload payment receipts"
  ON storage.objects;
CREATE POLICY "Staff can upload payment receipts"
  ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'payment-receipts'
    AND name ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/receipt$'
    AND (SELECT public.has_business_staff_permission('shipments'))
  );

NOTIFY pgrst, 'reload schema';
