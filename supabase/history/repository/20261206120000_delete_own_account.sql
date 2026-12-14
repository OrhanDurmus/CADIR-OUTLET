CREATE OR REPLACE FUNCTION public.delete_own_account()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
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

  DELETE FROM public.profiles WHERE user_id = v_uid;
  DELETE FROM public.addresses WHERE user_id = v_uid;
  DELETE FROM public.bank_recipients WHERE user_id = v_uid;
  DELETE FROM public.star_memberships WHERE user_id = v_uid;

  DELETE FROM auth.users WHERE id = v_uid;
END;
$$;

REVOKE ALL ON FUNCTION public.delete_own_account() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.delete_own_account() TO authenticated;

NOTIFY pgrst, 'reload schema';
