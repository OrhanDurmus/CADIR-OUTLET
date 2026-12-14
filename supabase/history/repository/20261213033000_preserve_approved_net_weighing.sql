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
    IF NEW.actual_items IS NOT DISTINCT FROM OLD.actual_items AND NEW.actual_kg IS NOT DISTINCT FROM OLD.actual_kg AND NEW.stage NOT IN ('weighed','completed') AND NEW.payment_status IS DISTINCT FROM 'paid' THEN RETURN NEW; END IF;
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
$function$
;
CREATE OR REPLACE FUNCTION public.calculate_shipment_weighing(p_shipment uuid, p_items jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare s public.shipments%rowtype; r record; w numeric; total_gross numeric:=0; total_net numeric:=0; amount numeric:=0; bonus numeric:=0; n integer:=0; rate numeric:=10; net_items jsonb:='{}'::jsonb;
begin
if auth.uid() is null or coalesce(auth.jwt()->>'aal','')<>'aal2' or not exists(select 1 from public.business_admins where user_id=auth.uid()) then raise exception 'Yetkisiz'; end if;
select * into strict s from public.shipments where id=p_shipment and not cancelled;
if s.bonus_min_kg_snapshot is null then raise exception 'Eski gönderi: kampanya koşulu doğrulanmalı'; end if;
select coalesce(fire_percentage,10) into rate from public.business_settings where id=true;
if rate<0 or rate>100 then raise exception 'Geçersiz fire oranı'; end if;
if p_items is null or jsonb_typeof(p_items)<>'object' then raise exception 'Geçersiz tartım'; end if;
for r in select * from public.shipment_items where shipment_id=p_shipment loop
 if jsonb_typeof(p_items->r.category_code) is distinct from 'number' then raise exception 'Kategori ağırlığı gerekli'; end if;
 w:=(p_items->>r.category_code)::numeric;
 if w<0 or w>999999 or w<>round(w,2) then raise exception 'Geçersiz ağırlık'; end if;
 total_gross := total_gross + greatest(w, r.weight_kg);
 total_net:=total_net+w;
 amount:=amount+w*r.unit_price;
 net_items:=net_items||jsonb_build_object(r.category_code,w);
 n:=n+1;
end loop;
if n=0 or n<>(select count(*) from jsonb_object_keys(p_items)) or total_gross<=0 then raise exception 'Geçersiz kategori veya toplam'; end if;
if total_net>=s.bonus_min_kg_snapshot then bonus:=s.bonus_amount; end if;
return jsonb_build_object('gross_kg',round(total_gross,2),'fire_kg',round(total_gross-total_net,2),'fire_percentage', CASE WHEN total_gross > 0 THEN round((total_gross-total_net)*100/total_gross,2) ELSE 0 END,'actual_kg',round(total_net,2),'actual_items',net_items,'weighed_items',p_items,'approved_amount',round(amount+bonus,2),'bonus',bonus);
end $function$
;
CREATE OR REPLACE FUNCTION private.calculate_shipment_weighing_for_operation(p_shipment uuid, p_items jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  s public.shipments%rowtype;
  r record;
  w numeric;
  total_gross numeric := 0;
  total_net numeric := 0;
  amount numeric := 0;
  bonus numeric := 0;
  n integer := 0;
  rate numeric := 10;
  net_items jsonb := '{}'::jsonb;
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_business_staff_permission('shipments') THEN
    RAISE EXCEPTION 'Yetkisiz';
  END IF;

  SELECT * INTO STRICT s
  FROM public.shipments
  WHERE id = p_shipment AND NOT cancelled;

  IF NOT public.staff_can_view_shipment(p_shipment) THEN
    RAISE EXCEPTION 'Gönderiye erişim yetkiniz yok';
  END IF;

  IF s.bonus_min_kg_snapshot IS NULL THEN
    RAISE EXCEPTION 'Eski gönderi: kampanya koşulu doğrulanmalı';
  END IF;

  SELECT COALESCE(fire_percentage, 10) INTO rate
  FROM public.business_settings WHERE id = true;

  IF rate < 0 OR rate > 100 THEN
    RAISE EXCEPTION 'Geçersiz fire oranı';
  END IF;

  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'object' THEN
    RAISE EXCEPTION 'Geçersiz tartım';
  END IF;

  FOR r IN SELECT * FROM public.shipment_items WHERE shipment_id = p_shipment LOOP
    IF jsonb_typeof(p_items -> r.category_code) IS DISTINCT FROM 'number' THEN
      RAISE EXCEPTION 'Kategori ağırlığı gerekli';
    END IF;

    w := (p_items ->> r.category_code)::numeric;
    IF w < 0 OR w > 999999 OR w <> round(w, 2) THEN
      RAISE EXCEPTION 'Geçersiz ağırlık';
    END IF;

    total_gross := total_gross + greatest(w, r.weight_kg);
    total_net := total_net + w;
    amount := amount + w * r.unit_price;
    net_items := net_items || jsonb_build_object(r.category_code, w);
    n := n + 1;
  END LOOP;

  IF n = 0 OR n <> (SELECT count(*) FROM jsonb_object_keys(p_items)) OR total_gross <= 0 THEN
    RAISE EXCEPTION 'Geçersiz kategori veya toplam';
  END IF;

  IF total_net >= s.bonus_min_kg_snapshot THEN
    bonus := s.bonus_amount;
  END IF;

  RETURN jsonb_build_object(
    'gross_kg', round(total_gross, 2),
    'fire_kg', round(total_gross - total_net, 2),
    'fire_percentage', CASE WHEN total_gross > 0 THEN round((total_gross-total_net)*100/total_gross,2) ELSE 0 END,
    'actual_kg', round(total_net, 2),
    'actual_items', net_items,
    'weighed_items', p_items,
    'approved_amount', round(amount + bonus, 2),
    'bonus', bonus
  );
END;
$function$
;