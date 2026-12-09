-- ============================================================
-- PROD'A UYGULANACAK PENDING MIGRATION'LAR (2026-12-10)
-- SQL Editor'de bu dosyayi tek seferde calistirin.
-- 20261209222000: prod'daki has_business_staff_permission personel
--   dalinda AAL2 kontrolu yok (denetimde tespit edildi).
-- 20261210000000: denetim bulgulari icin ek sikilastirma.
-- ============================================================

-- Enforce a fresh AAL2 session for every staff permission check.
-- The production definition was found to omit AAL2 from the staff branch,
-- allowing permissioned staff sessions to pass this shared helper at AAL1.
CREATE OR REPLACE FUNCTION public.has_business_staff_permission(p_permission text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $function$
  SELECT COALESCE(
    (auth.jwt() ->> 'aal' = 'aal2')
    AND (
      public.is_business_admin_for_rejected_dispositions()
      OR EXISTS (
        SELECT 1
        FROM public.business_staff s
        WHERE s.user_id = auth.uid()
          AND p_permission = ANY(s.permissions)
      )
    ),
    false
  );
$function$;

-- Denetim (audit-sonuc.txt BLOK 3/4/6) bulgularına dayalı ek sıkılaştırma.
-- Bu migration 20261209230000_business_staff_select_requires_aal2.sql sonrasına
-- uygulanmalıdır; has_business_staff_permission zaten AAL2 zorunludur.

-- ============================================================
-- 1) PUBLIC'e açık trigger/validator fonksiyonlarının EXECUTE yetkisini kapat.
--    İstemci bunları RPC olarak çağırmıyor; tetikleyiciler CREATE anında
--    yetki kontrolü yaptığı için REVOKE tetikleyiciyi bozmaz.
-- ============================================================
DO $$
DECLARE
  fn text;
BEGIN
  FOREACH fn IN ARRAY ARRAY[
    'public.apply_shipment_settings()',
    'public.check_maintenance()',
    'public.validate_categories()',
    'public.validate_payment_method()'
  ] LOOP
    IF to_regprocedure(fn) IS NOT NULL THEN
      EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon, authenticated', fn);
    END IF;
  END LOOP;
END $$;

-- ============================================================
-- 2) RLS'i baypas eden / gereksiz tablo yetkilerini geri al.
--    TRUNCATE, REFERENCES ve TRIGGER hiçbir istemci akışında
--    kullanılmıyor; TRUNCATE satır güvenliğini (RLS) tamamen atlar.
-- ============================================================
REVOKE TRUNCATE, REFERENCES, TRIGGER ON ALL TABLES IN SCHEMA public
  FROM anon, authenticated;

-- Politikası olmayan yazma yetkileri (SELECT politikaları korunur):
REVOKE DELETE ON public.account_suspension_requests FROM authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.account_suspensions FROM authenticated;
REVOKE DELETE ON public.callback_requests FROM authenticated;
REVOKE DELETE ON public.payment_issue_reports FROM authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.star_reward_balances FROM authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.star_reward_events FROM authenticated;

-- ============================================================
-- 3) Müşteri kendi uygulama sorun bildirimini okuyabilsin.
--    İstemci yalnızca INSERT kullanıyordu; SELECT politikası hiç yoktu.
-- ============================================================
DROP POLICY IF EXISTS "Customers read own app issue reports"
  ON public.app_issue_reports;
CREATE POLICY "Customers read own app issue reports"
  ON public.app_issue_reports
  FOR SELECT
  TO authenticated
  USING (user_id = (SELECT auth.uid()));

-- ============================================================
-- 4) Yıldız ödül bakiyesi/olayları için personel okuma yetkisi.
--    star_memberships ile aynı 'memberships' izni + AAL2 (fonksiyon içi).
-- ============================================================
DROP POLICY IF EXISTS "AAL2 memberships staff read star reward balances"
  ON public.star_reward_balances;
CREATE POLICY "AAL2 memberships staff read star reward balances"
  ON public.star_reward_balances
  FOR SELECT
  TO authenticated
  USING ((SELECT public.has_business_staff_permission('memberships')));

DROP POLICY IF EXISTS "AAL2 memberships staff read star reward events"
  ON public.star_reward_events;
CREATE POLICY "AAL2 memberships staff read star reward events"
  ON public.star_reward_events
  FOR SELECT
  TO authenticated
  USING ((SELECT public.has_business_staff_permission('memberships')));
