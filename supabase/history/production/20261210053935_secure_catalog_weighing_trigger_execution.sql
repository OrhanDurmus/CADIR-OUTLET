
CREATE OR REPLACE FUNCTION public.enforce_catalog_weighing()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  snapshot numeric;
  result jsonb;
BEGIN
  SELECT bonus_min_kg_snapshot INTO snapshot
  FROM public.shipments WHERE id = NEW.shipment_id;

  IF snapshot IS NULL THEN
    RETURN NEW;
  END IF;

  IF TG_OP = 'UPDATE' THEN
    IF OLD.payment_status = 'paid' AND NEW.actual_items IS DISTINCT FROM OLD.actual_items THEN
      RAISE EXCEPTION 'Ödenmiş tartım değiştirilemez';
    END IF;
    IF OLD.payment_status = 'paid' THEN
      RETURN NEW;
    END IF;
  END IF;

  IF NEW.actual_items IS NOT NULL THEN
    IF EXISTS (SELECT 1 FROM public.business_staff s WHERE s.user_id = auth.uid()) THEN
      result := private.calculate_shipment_weighing_for_operation(NEW.shipment_id, NEW.actual_items);
    ELSE
      result := public.calculate_shipment_weighing(NEW.shipment_id, NEW.actual_items);
    END IF;

    NEW.actual_kg := (result ->> 'actual_kg')::numeric;
    NEW.approved_amount := (result ->> 'approved_amount')::numeric;
  ELSIF NEW.stage IN ('weighed', 'completed')
     OR NEW.payment_status = 'paid'
     OR NEW.actual_kg IS NOT NULL
     OR NEW.approved_amount IS NOT NULL THEN
    RAISE EXCEPTION 'Kategori bazlı tartım gerekli';
  END IF;

  RETURN NEW;
END;
$function$;
