CREATE OR REPLACE FUNCTION public.create_shipment_operation_on_shipment_insert()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  INSERT INTO public.shipment_operations (shipment_id, stage, payment_status, photo_retention_hold, updated_at)
  VALUES (NEW.id, 'pending', 'pending', false, now())
  ON CONFLICT (shipment_id) DO NOTHING;
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.create_shipment_operation_on_shipment_insert() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS create_shipment_operation_after_insert ON public.shipments;
CREATE TRIGGER create_shipment_operation_after_insert
AFTER INSERT ON public.shipments
FOR EACH ROW
EXECUTE FUNCTION public.create_shipment_operation_on_shipment_insert();

-- Repair only missing operation rows; preserve all existing records and financial values.
INSERT INTO public.shipment_operations (shipment_id, stage, payment_status, photo_retention_hold, updated_at)
SELECT s.id, 'pending', 'pending', false, now()
FROM public.shipments AS s
LEFT JOIN public.shipment_operations AS so ON so.shipment_id = s.id
WHERE so.shipment_id IS NULL
ON CONFLICT (shipment_id) DO NOTHING;