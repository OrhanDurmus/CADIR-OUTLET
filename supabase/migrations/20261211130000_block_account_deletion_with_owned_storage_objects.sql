-- Prevent account deletion from leaving Storage objects owned by a deleted auth user.
-- Existing account-deletion guards and data-preservation behavior are retained.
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

  IF EXISTS (SELECT 1 FROM public.business_finance_entries WHERE created_by = v_uid) THEN
    RAISE EXCEPTION 'Hesabınız finans kayıtlarında işlem sahibi olarak yer aldığı için destek ekibi tarafından incelenmelidir.';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.shipments s
    WHERE s.user_id = v_uid AND s.address_id IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'Gönderi geçmişiniz kayıtlı adreslerinize bağlı. Bu kayıtlar korunarak hesap silme işlemi destek ekibi tarafından incelenmelidir.';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.shipments s
    JOIN public.shipment_archive a ON a.shipment_id = s.id
    WHERE s.user_id = v_uid
  ) OR EXISTS (
    SELECT 1 FROM public.shipments s
    JOIN public.shipment_bank_recipients br ON br.shipment_id = s.id
    WHERE s.user_id = v_uid
  ) THEN
    RAISE EXCEPTION 'Gönderilerinize bağlı arşiv veya ödeme alıcısı kayıtları bulundu. Hesap silme işlemi veri ve finans geçmişi korunarak destek ekibi tarafından incelenmelidir.';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.shipments s
    JOIN public.shipment_requests sr ON sr.shipment_id = s.id
    WHERE s.user_id = v_uid AND sr.user_id <> v_uid
  ) THEN
    RAISE EXCEPTION 'Gönderilerinize bağlı başka kullanıcılara ait talep kayıtları bulundu. Hesap silme işlemi destek ekibi tarafından incelenmelidir.';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.shipment_photos p
    JOIN public.shipments s ON s.id = p.shipment_id
    WHERE s.user_id = v_uid
  ) THEN
    RAISE EXCEPTION 'Gönderilerinize ait fotoğraflar güvenli biçimde temizlenmeden hesap silinemez. Lütfen destek ekibiyle iletişime geçin.';
  END IF;

  -- Storage objects are not guaranteed to cascade with auth.users.
  -- Block deletion while any object is still owned by this account.
  IF EXISTS (
    SELECT 1
    FROM storage.objects o
    WHERE o.owner_id::text = v_uid::text
  ) THEN
    RAISE EXCEPTION 'Hesabınıza ait depolama dosyaları bulundu. Dosyalar güvenli biçimde temizlenmeden hesap silinemez; lütfen destek ekibiyle iletişime geçin.';
  END IF;

  UPDATE public.account_suspension_requests SET reviewed_by = NULL WHERE reviewed_by = v_uid;
  UPDATE public.account_suspensions SET lifted_by = NULL WHERE lifted_by = v_uid;
  UPDATE public.callback_requests SET handled_by = NULL WHERE handled_by = v_uid;

  DELETE FROM public.shipment_requests WHERE user_id = v_uid;
  DELETE FROM public.profiles WHERE user_id = v_uid;
  DELETE FROM public.addresses WHERE user_id = v_uid;
  DELETE FROM public.bank_recipients WHERE user_id = v_uid;
  DELETE FROM public.star_memberships WHERE user_id = v_uid;

  DELETE FROM auth.users WHERE id = v_uid;
END;
$function$;
