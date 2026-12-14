CREATE OR REPLACE FUNCTION public.require_payment_proof_for_paid_shipment()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, storage
AS $$
BEGIN
  IF NEW.payment_status = 'paid'
     AND NULLIF(BTRIM(NEW.payment_reference), '') IS NULL
     AND NOT EXISTS (
       SELECT 1
       FROM storage.objects
       WHERE bucket_id = 'payment-receipts'
         AND name = NEW.shipment_id::text || '/receipt'
     ) THEN
    RAISE EXCEPTION 'Ödeme kanıtı olmadan ödendi durumu kaydedilemez. Dekont veya işlem referansı/BİM kart numarası gereklidir.';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS shipment_operations_require_payment_proof
  ON public.shipment_operations;

CREATE TRIGGER shipment_operations_require_payment_proof
  BEFORE INSERT OR UPDATE ON public.shipment_operations
  FOR EACH ROW
  EXECUTE FUNCTION public.require_payment_proof_for_paid_shipment();

REVOKE ALL ON FUNCTION public.require_payment_proof_for_paid_shipment()
  FROM PUBLIC, anon, authenticated;

NOTIFY pgrst, 'reload schema';
