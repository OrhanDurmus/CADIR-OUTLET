-- business_staff SELECT politikası: yönetici tarafında AAL2 zorunluluğu.
-- Önceki politika, business_admins kaydı olan herhangi bir kullanıcıya
-- (AAL1 dahil) business_staff tablosundaki TÜM satırları açıyordu.
-- Artık yalnızca:
--   1) Kullanıcının kendi personel kaydı (user_id = auth.uid()), veya
--   2) business_admins üyesi VE JWT aal claim'i 'aal2' olan tam yönetici
-- diğer personel kayıtlarını (e-posta, username, permissions) okuyabilir.

DROP POLICY IF EXISTS "Admins and staff can read business staff access"
  ON public.business_staff;

CREATE POLICY "Admins and staff can read business staff access"
  ON public.business_staff
  FOR SELECT
  TO authenticated
  USING (
    user_id = (SELECT auth.uid())
    OR (
      (SELECT public.is_business_admin_for_rejected_dispositions())
      AND (SELECT auth.jwt() ->> 'aal') = 'aal2'
    )
  );

NOTIFY pgrst, 'reload schema';
