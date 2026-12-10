-- Route administrator shipment-operation writes through an AAL2-checked RPC.
-- Preserve existing table triggers (payment proof, paid-row locks, weighing and audit).
create or replace function public.admin_upsert_shipment_operation(p_operation jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v public.shipment_operations;
  v_existing boolean;
  v_key text;
  v_allowed constant text[] := array[
    'shipment_id','stage','tracking_number','actual_kg','approved_amount',
    'payment_status','actual_items','photo_retention_hold','payment_reference',
    'payment_note','gross_kg','fire_kg','fire_percentage','weighed_items'
  ];
begin
  if auth.uid() is null
     or (auth.jwt() ->> 'aal') is distinct from 'aal2'
     or not public.is_business_admin_for_rejected_dispositions() then
    raise exception 'AAL2 business administrator access required' using errcode = '42501';
  end if;
  if p_operation is null or pg_catalog.jsonb_typeof(p_operation) <> 'object'
     or not (p_operation ? 'shipment_id') then
    raise exception 'A shipment operation object and shipment_id are required' using errcode = '22023';
  end if;
  for v_key in select pg_catalog.jsonb_object_keys(p_operation) loop
    if not (v_key = any(v_allowed)) then
      raise exception 'Unsupported shipment operation field: %', v_key using errcode = '22023';
    end if;
  end loop;
  v := pg_catalog.jsonb_populate_record(null::public.shipment_operations, p_operation);
  if v.shipment_id is null then
    raise exception 'shipment_id is required' using errcode = '22023';
  end if;

  select exists(select 1 from public.shipment_operations o where o.shipment_id = v.shipment_id)
    into v_existing;
  if v_existing then
    update public.shipment_operations o set
      stage = case when p_operation ? 'stage' then v.stage else o.stage end,
      tracking_number = case when p_operation ? 'tracking_number' then v.tracking_number else o.tracking_number end,
      actual_kg = case when p_operation ? 'actual_kg' then v.actual_kg else o.actual_kg end,
      approved_amount = case when p_operation ? 'approved_amount' then v.approved_amount else o.approved_amount end,
      payment_status = case when p_operation ? 'payment_status' then v.payment_status else o.payment_status end,
      actual_items = case when p_operation ? 'actual_items' then v.actual_items else o.actual_items end,
      photo_retention_hold = case when p_operation ? 'photo_retention_hold' then v.photo_retention_hold else o.photo_retention_hold end,
      payment_reference = case when p_operation ? 'payment_reference' then v.payment_reference else o.payment_reference end,
      payment_note = case when p_operation ? 'payment_note' then v.payment_note else o.payment_note end,
      gross_kg = case when p_operation ? 'gross_kg' then v.gross_kg else o.gross_kg end,
      fire_kg = case when p_operation ? 'fire_kg' then v.fire_kg else o.fire_kg end,
      fire_percentage = case when p_operation ? 'fire_percentage' then v.fire_percentage else o.fire_percentage end,
      weighed_items = case when p_operation ? 'weighed_items' then v.weighed_items else o.weighed_items end
    where o.shipment_id = v.shipment_id;
  else
    insert into public.shipment_operations (
      shipment_id, stage, tracking_number, actual_kg, approved_amount, payment_status,
      actual_items, photo_retention_hold, payment_reference, payment_note,
      gross_kg, fire_kg, fire_percentage, weighed_items
    ) values (
      v.shipment_id, coalesce(v.stage,'pending'), v.tracking_number, v.actual_kg,
      v.approved_amount, coalesce(v.payment_status,'pending'), v.actual_items,
      coalesce(v.photo_retention_hold,false), v.payment_reference, v.payment_note,
      v.gross_kg, v.fire_kg, v.fire_percentage, v.weighed_items
    );
  end if;
  return v.shipment_id;
end;
$$;

revoke all on function public.admin_upsert_shipment_operation(jsonb) from public, anon;
grant execute on function public.admin_upsert_shipment_operation(jsonb) to authenticated;

-- A dual-role user (business admin + staff) must not be blocked by staff-only
-- field restrictions after passing the AAL2 administrator check above.
create or replace function public.enforce_staff_shipment_operation_limits()
returns trigger
language plpgsql
security definer
set search_path to 'pg_catalog', 'public'
as $function$
begin
  if exists (select 1 from public.business_staff s where s.user_id = auth.uid())
     and not (
       coalesce(auth.jwt() ->> 'aal', '') = 'aal2'
       and public.is_business_admin_for_rejected_dispositions()
     ) then
    if new.stage is null
       or new.stage not in ('pending', 'in_transit', 'received', 'weighed') then
      raise exception 'Personel gönderi durumunu yalnızca Tartıldı aşamasına kadar güncelleyebilir.';
    end if;

    if tg_op = 'UPDATE' and (
      new.shipment_id is distinct from old.shipment_id
      or new.photo_retention_hold is distinct from old.photo_retention_hold
      or new.payment_status is distinct from old.payment_status
      or nullif(btrim(new.payment_reference), '') is distinct from nullif(btrim(old.payment_reference), '')
      or nullif(btrim(new.payment_note), '') is distinct from nullif(btrim(old.payment_note), '')
      or new.paid_at is distinct from old.paid_at
      or new.approved_amount is distinct from old.approved_amount
      or new.gross_kg is distinct from old.gross_kg
      or new.fire_kg is distinct from old.fire_kg
      or new.fire_percentage is distinct from old.fire_percentage
    ) then
      raise exception 'Gönderi bağlantısı, saklama ve finansal/türetilmiş alanları yalnızca yönetici değiştirebilir.';
    end if;

    if tg_op = 'INSERT' and (
      coalesce(new.payment_status, 'pending') <> 'pending'
      or nullif(btrim(new.payment_reference), '') is not null
      or nullif(btrim(new.payment_note), '') is not null
      or new.paid_at is not null
      or coalesce(new.approved_amount, 0) <> 0
      or new.photo_retention_hold is distinct from false
      or new.gross_kg is not null
      or new.fire_kg is not null
      or new.fire_percentage is not null
    ) then
      raise exception 'Ödeme, saklama ve türetilmiş alanları yalnızca yönetici kaydedebilir.';
    end if;
  end if;
  return new;
end;
$function$;

notify pgrst, 'reload schema';
