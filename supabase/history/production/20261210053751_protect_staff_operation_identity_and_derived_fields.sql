
CREATE OR REPLACE FUNCTION public.enforce_staff_shipment_operation_limits()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public'
AS $function$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.business_staff s WHERE s.user_id = auth.uid()
  ) THEN
    IF NEW.stage IS NULL
       OR NEW.stage NOT IN ('pending', 'in_transit', 'received', 'weighed') THEN
      RAISE EXCEPTION 'Personel gönderi durumunu yalnızca Tartıldı aşamasına kadar güncelleyebilir.';
    END IF;

    IF TG_OP = 'UPDATE' AND (
      NEW.shipment_id IS DISTINCT FROM OLD.shipment_id
      OR NEW.photo_retention_hold IS DISTINCT FROM OLD.photo_retention_hold
      OR NEW.payment_status IS DISTINCT FROM OLD.payment_status
      OR NULLIF(BTRIM(NEW.payment_reference), '') IS DISTINCT FROM NULLIF(BTRIM(OLD.payment_reference), '')
      OR NULLIF(BTRIM(NEW.payment_note), '') IS DISTINCT FROM NULLIF(BTRIM(OLD.payment_note), '')
      OR NEW.paid_at IS DISTINCT FROM OLD.paid_at
      OR NEW.approved_amount IS DISTINCT FROM OLD.approved_amount
      OR NEW.gross_kg IS DISTINCT FROM OLD.gross_kg
      OR NEW.fire_kg IS DISTINCT FROM OLD.fire_kg
      OR NEW.fire_percentage IS DISTINCT FROM OLD.fire_percentage
    ) THEN
      RAISE EXCEPTION 'Gönderi bağlantısı, saklama ve finansal/türetilmiş alanları yalnızca yönetici değiştirebilir.';
    END IF;

    IF TG_OP = 'INSERT' AND (
      COALESCE(NEW.payment_status, 'pending') <> 'pending'
      OR NULLIF(BTRIM(NEW.payment_reference), '') IS NOT NULL
      OR NULLIF(BTRIM(NEW.payment_note), '') IS NOT NULL
      OR NEW.paid_at IS NOT NULL
      OR COALESCE(NEW.approved_amount, 0) <> 0
      OR NEW.photo_retention_hold IS DISTINCT FROM false
      OR NEW.gross_kg IS NOT NULL
      OR NEW.fire_kg IS NOT NULL
      OR NEW.fire_percentage IS NOT NULL
    ) THEN
      RAISE EXCEPTION 'Ödeme, saklama ve türetilmiş alanları yalnızca yönetici kaydedebilir.';
    END IF;
  END IF;

  RETURN NEW;
END;
$function$;
