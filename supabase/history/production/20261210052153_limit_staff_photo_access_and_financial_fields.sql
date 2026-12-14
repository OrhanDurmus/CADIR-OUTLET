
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
      NEW.payment_status IS DISTINCT FROM OLD.payment_status
      OR NULLIF(BTRIM(NEW.payment_reference), '') IS DISTINCT FROM NULLIF(BTRIM(OLD.payment_reference), '')
      OR NULLIF(BTRIM(NEW.payment_note), '') IS DISTINCT FROM NULLIF(BTRIM(OLD.payment_note), '')
      OR NEW.paid_at IS DISTINCT FROM OLD.paid_at
      OR NEW.approved_amount IS DISTINCT FROM OLD.approved_amount
    ) THEN
      RAISE EXCEPTION 'Ödeme ve onaylanan tutar bilgilerini yalnızca yönetici güncelleyebilir.';
    END IF;

    IF TG_OP = 'INSERT' AND (
      COALESCE(NEW.payment_status, 'pending') <> 'pending'
      OR NULLIF(BTRIM(NEW.payment_reference), '') IS NOT NULL
      OR NULLIF(BTRIM(NEW.payment_note), '') IS NOT NULL
      OR NEW.paid_at IS NOT NULL
      OR COALESCE(NEW.approved_amount, 0) <> 0
    ) THEN
      RAISE EXCEPTION 'Ödeme ve onaylanan tutar bilgilerini yalnızca yönetici kaydedebilir.';
    END IF;
  END IF;

  RETURN NEW;
END;
$function$;

DROP POLICY IF EXISTS "Staff can read garment photos" ON storage.objects;
CREATE POLICY "Staff can read assigned shipment garment photos"
ON storage.objects
FOR SELECT
TO authenticated
USING (
  bucket_id = 'garment-photos'
  AND public.has_business_staff_permission('shipments')
  AND EXISTS (
    SELECT 1
    FROM public.shipment_photos p
    WHERE p.object_path = objects.name
      AND p.deleted_at IS NULL
      AND public.staff_can_view_shipment(p.shipment_id)
  )
);
