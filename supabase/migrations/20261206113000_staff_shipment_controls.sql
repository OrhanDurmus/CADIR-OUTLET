CREATE OR REPLACE FUNCTION public.enforce_staff_shipment_operation_limits()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM public.business_staff s
    WHERE s.user_id = auth.uid()
  ) THEN
    IF NEW.stage IS NULL
       OR NEW.stage NOT IN ('pending', 'in_transit', 'received', 'weighed') THEN
      RAISE EXCEPTION 'Personel gönderi durumunu yalnızca Tartıldı aşamasına kadar güncelleyebilir.';
    END IF;

    IF TG_OP = 'UPDATE' AND (
      NEW.payment_status IS DISTINCT FROM OLD.payment_status
      OR NULLIF(BTRIM(NEW.payment_reference), '') IS DISTINCT FROM NULLIF(BTRIM(OLD.payment_reference), '')
      OR NULLIF(BTRIM(NEW.payment_note), '') IS DISTINCT FROM NULLIF(BTRIM(OLD.payment_note), '')
      OR NEW.paid_at IS DISTINCT FROM OLD.paid_at
    ) THEN
      RAISE EXCEPTION 'Ödeme bilgilerini yalnızca yönetici güncelleyebilir.';
    END IF;

    IF TG_OP = 'INSERT' AND (
      COALESCE(NEW.payment_status, 'pending') <> 'pending'
      OR NULLIF(BTRIM(NEW.payment_reference), '') IS NOT NULL
      OR NULLIF(BTRIM(NEW.payment_note), '') IS NOT NULL
      OR NEW.paid_at IS NOT NULL
    ) THEN
      RAISE EXCEPTION 'Ödeme bilgilerini yalnızca yönetici kaydedebilir.';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS shipment_operations_staff_limits
  ON public.shipment_operations;
CREATE TRIGGER shipment_operations_staff_limits
  BEFORE INSERT OR UPDATE ON public.shipment_operations
  FOR EACH ROW
  EXECUTE FUNCTION public.enforce_staff_shipment_operation_limits();

REVOKE ALL ON FUNCTION public.enforce_staff_shipment_operation_limits()
  FROM PUBLIC, anon, authenticated;

DROP POLICY IF EXISTS "Staff can read payment receipts" ON storage.objects;
DROP POLICY IF EXISTS "Staff can upload payment receipts" ON storage.objects;

DO $$
BEGIN
  IF to_regclass('public.shipment_bank_recipients') IS NOT NULL THEN
    EXECUTE 'DROP POLICY IF EXISTS "Staff can read shipment bank recipients" ON public.shipment_bank_recipients';
  END IF;
END;
$$;

NOTIFY pgrst, 'reload schema';
