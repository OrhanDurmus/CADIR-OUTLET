
DROP POLICY IF EXISTS "Staff can delete shipment archives" ON public.shipment_archive;
DROP POLICY IF EXISTS "Staff can insert shipment archives" ON public.shipment_archive;
DROP POLICY IF EXISTS "Staff can read shipment archives" ON public.shipment_archive;

DROP POLICY IF EXISTS "Staff can insert payment methods" ON public.payment_methods;
DROP POLICY IF EXISTS "Staff can update payment methods" ON public.payment_methods;
DROP POLICY IF EXISTS "Staff can read payment methods" ON public.payment_methods;

CREATE OR REPLACE FUNCTION public.admin_update_business_staff_permissions(p_user_id uuid, p_permissions text[])
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  v_permissions text[];
  v_allowed_permissions text[] := ARRAY[
    'reports',
    'shipments',
    'customers',
    'memberships',
    'catalog',
    'settings',
    'branding'
  ]::text[];
BEGIN
  IF NOT public.is_business_admin_for_rejected_dispositions()
     OR COALESCE(auth.jwt() ->> 'aal', '') <> 'aal2' THEN
    RAISE EXCEPTION 'Personel yetkisini yalnızca AAL2 doğrulamalı tam yetkili yönetici değiştirebilir.';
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
$function$;

UPDATE public.business_staff
SET permissions = array_remove(permissions, 'payments')
WHERE 'payments' = ANY(permissions);
