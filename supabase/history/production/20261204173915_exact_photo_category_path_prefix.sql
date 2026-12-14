create or replace function public.submit_photo_shipment(
  p_request uuid,
  p_address uuid,
  p_payment text,
  p_items jsonb,
  p_counts jsonb,
  p_photos jsonb
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  uid uuid := auth.uid();
  sid uuid;
  saved jsonb;
  payload_value jsonb := jsonb_build_array(p_address,p_payment,p_items,p_counts,p_photos);
  c text;
  n integer;
  paths jsonb;
  path text;
  expected_prefix text;
begin
  if uid is null or p_request is null
     or jsonb_typeof(p_items) is distinct from 'object'
     or jsonb_typeof(p_counts) is distinct from 'object'
     or jsonb_typeof(p_photos) is distinct from 'object'
     or p_items='{}'::jsonb then
    raise exception 'Geçersiz gönderi';
  end if;

  if (select array_agg(k order by k) from jsonb_object_keys(p_items) k)
       is distinct from (select array_agg(k order by k) from jsonb_object_keys(p_counts) k)
     or (select array_agg(k order by k) from jsonb_object_keys(p_items) k)
       is distinct from (select array_agg(k order by k) from jsonb_object_keys(p_photos) k) then
    raise exception 'Kategori bilgileri eşleşmiyor';
  end if;

  insert into public.shipment_requests(user_id,request_id,payload)
  values(uid,p_request,payload_value)
  on conflict do nothing;

  select r.shipment_id,r.payload into sid,saved
  from public.shipment_requests r
  where r.user_id=uid and r.request_id=p_request
  for update;

  if saved is distinct from payload_value then
    raise exception 'İşlem anahtarı farklı gönderiye ait';
  end if;

  if sid is not null then
    return sid;
  end if;

  for c in select jsonb_object_keys(p_items) loop
    if jsonb_typeof(p_counts->c) is distinct from 'number'
       or (p_counts->>c) !~ '^[0-9]{1,3}$' then
      raise exception 'Geçersiz adet';
    end if;

    n := (p_counts->>c)::integer;
    paths := p_photos->c;

    if n<1 or n>100 or jsonb_typeof(paths) is distinct from 'array' then
      raise exception 'Geçersiz fotoğraf adedi';
    end if;

    if jsonb_array_length(paths)<>n
       or (select count(distinct v) from jsonb_array_elements_text(paths) v)<>n then
      raise exception 'Her kıyafet için ayrı fotoğraf gerekli';
    end if;

    expected_prefix := uid::text||'/'||p_request::text||'/'||c||'/';

    for path in select jsonb_array_elements_text(paths) loop
      if path is null
         or left(path,length(expected_prefix)) <> expected_prefix
         or not exists (
           select 1 from storage.objects o
           where o.bucket_id='garment-photos' and o.name=path
         ) then
        raise exception 'Fotoğraf bulunamadı';
      end if;
    end loop;
  end loop;

  sid := public.submit_catalog_shipment(p_address,p_payment,p_items);

  for c in select jsonb_object_keys(p_items) loop
    insert into public.shipment_photos(shipment_id,category_code,object_path)
    select sid,c,v from jsonb_array_elements_text(p_photos->c) v;
  end loop;

  update public.shipment_requests
  set shipment_id=sid
  where user_id=uid and request_id=p_request;

  return sid;
end
$function$;