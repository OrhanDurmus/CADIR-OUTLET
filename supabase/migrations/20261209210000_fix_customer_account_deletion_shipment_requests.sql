-- Ensure customer account deletion also removes idempotency request records.
-- This fixes the non-cascading shipment_requests.user_id foreign key.
CREATE OR REPLACE FUNCTION public.delete_own_account()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Hesap silme için oturum gerekli.';
  END IF;

  IF EXISTS (SELECT 1 FROM public.business_admins WHERE user_id = v_uid)
     OR EXISTS (SELECT 1 FROM public.business_staff WHERE user_id = v_uid) THEN
    RAISE EXCEPTION 'Yönetici veya personel hesabı bu yöntemle silinemez.';
  END IF;

  DELETE FROM public.shipment_requests WHERE user_id = v_uid;
  DELETE FROM public.profiles WHERE user_id = v_uid;
  DELETE FROM public.addresses WHERE user_id = v_uid;
  DELETE FROM public.bank_recipients WHERE user_id = v_uid;
  DELETE FROM public.star_memberships WHERE user_id = v_uid;

  DELETE FROM auth.users WHERE id = v_uid;
END;
$function$;
