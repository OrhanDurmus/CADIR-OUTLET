create or replace function public.calculate_shipment_weighing(p_shipment uuid,p_items jsonb)
returns jsonb language plpgsql security definer set search_path='' as $function$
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
 total_gross:=total_gross+w;
 w:=round(w*(1-rate/100),2);
 total_net:=total_net+w;
 amount:=amount+w*r.unit_price;
 net_items:=net_items||jsonb_build_object(r.category_code,w);
 n:=n+1;
end loop;
if n=0 or n<>(select count(*) from jsonb_object_keys(p_items)) or total_gross<=0 then raise exception 'Geçersiz kategori veya toplam'; end if;
if total_net>=s.bonus_min_kg_snapshot then bonus:=s.bonus_amount; end if;
return jsonb_build_object('gross_kg',round(total_gross,2),'fire_kg',round(total_gross-total_net,2),'fire_percentage',rate,'actual_kg',round(total_net,2),'actual_items',net_items,'weighed_items',p_items,'approved_amount',round(amount+bonus,2),'bonus',bonus);
end $function$;
revoke all on function public.calculate_shipment_weighing(uuid,jsonb) from public,anon;
grant execute on function public.calculate_shipment_weighing(uuid,jsonb) to authenticated;