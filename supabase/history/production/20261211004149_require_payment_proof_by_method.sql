
drop policy if exists receipt_admin_upload on storage.objects;
create policy receipt_admin_upload
on storage.objects
for insert
to authenticated
with check (
  bucket_id = 'payment-receipts'
  and (select auth.jwt() ->> 'aal') = 'aal2'
  and exists (select 1 from public.business_admins where user_id = (select auth.uid()))
  and name ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/(receipt|bim-card)$'
  and (
    (split_part(name, '/', 2) = 'receipt'
      and coalesce(metadata->>'mimetype','') in ('application/pdf','image/jpeg','image/png'))
    or
    (split_part(name, '/', 2) = 'bim-card'
      and coalesce(metadata->>'mimetype','') in ('image/jpeg','image/png'))
  )
  and exists (
    select 1
    from public.shipments s
    join public.shipment_operations o on o.shipment_id = s.id
    where s.id::text = split_part(objects.name, '/', 1)
      and s.cancelled = false
  )
);

drop policy if exists "AAL2 admins can read payment receipts" on storage.objects;
create policy "AAL2 admins can read payment receipts"
on storage.objects
for select
to authenticated
using (
  bucket_id = 'payment-receipts'
  and name ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/(receipt|bim-card)$'
  and coalesce(auth.jwt() ->> 'aal','') = 'aal2'
  and (select private.is_business_admin_for_rejected_dispositions())
);

drop policy if exists receipt_customer_read on storage.objects;
create policy receipt_customer_read
on storage.objects
for select
to authenticated
using (
  bucket_id = 'payment-receipts'
  and name ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/receipt$'
  and exists (
    select 1
    from public.shipments s
    join public.shipment_operations o on o.shipment_id = s.id
    where s.id::text = split_part(objects.name, '/', 1)
      and s.user_id = (select auth.uid())
      and o.payment_status = 'paid'
  )
);

create or replace function public.admin_upsert_shipment_operation(p_operation jsonb)
returns uuid
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v public.shipment_operations;
  v_existing boolean;
  v_existing_payment_status text;
  v_resulting_payment_status text;
  v_payment_method text;
  v_key text;
  v_proof_path text;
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

  select s.payment_method
    into v_payment_method
    from public.shipments s
   where s.id = v.shipment_id
     and s.cancelled = false;
  if not found then
    raise exception 'Active shipment not found' using errcode = 'P0002';
  end if;

  select exists(select 1 from public.shipment_operations o where o.shipment_id = v.shipment_id),
         (select o.payment_status from public.shipment_operations o where o.shipment_id = v.shipment_id)
    into v_existing, v_existing_payment_status;

  v_resulting_payment_status := case
    when p_operation ? 'payment_status' then v.payment_status
    when v_existing then v_existing_payment_status
    else 'pending'
  end;

  if v_resulting_payment_status = 'paid' then
    if v_payment_method = 'BİM alışveriş kartı' then
      if nullif(pg_catalog.btrim(v.payment_reference), '') is not null
         and pg_catalog.btrim(v.payment_reference) !~ '^[0-9]{8,20}$' then
        raise exception 'BİM kart numarası yalnızca 8-20 rakamdan oluşmalıdır' using errcode = '22023';
      end if;
      if nullif(pg_catalog.btrim(v.payment_reference), '') is null then
        v_proof_path := v.shipment_id::text || '/bim-card';
        if not exists (
          select 1 from storage.objects so
          where so.bucket_id = 'payment-receipts' and so.name = v_proof_path
            and coalesce(so.metadata->>'mimetype','') in ('image/jpeg','image/png')
        ) then
          raise exception 'BİM ödemesi için kart fotoğrafı veya geçerli kart numarası gereklidir' using errcode = '23514';
        end if;
      end if;
    elsif v_payment_method in ('Banka havalesi','PTT havale') then
      v_proof_path := v.shipment_id::text || '/receipt';
      if not exists (
        select 1 from storage.objects so
        where so.bucket_id = 'payment-receipts' and so.name = v_proof_path
          and coalesce(so.metadata->>'mimetype','') in ('application/pdf','image/jpeg','image/png')
      ) then
        raise exception 'Banka veya PTT ödemesi için dekont yüklenmelidir' using errcode = '23514';
      end if;
    else
      raise exception 'Bu gönderinin ödeme yöntemi tanınmıyor; ödeme onaylanamaz' using errcode = '23514';
    end if;
  end if;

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
$function$;
