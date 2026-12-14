create or replace function public.submit_catalog_shipment(p_address uuid, p_payment text, p_items jsonb)
returns uuid
language plpgsql
security definer
set search_path to ''
as $function$
declare
  uid uuid := auth.uid();
  sid uuid;
  r record;
  c public.clothing_categories%rowtype;
  extra_total numeric := 0;
  extra_kg numeric := 0;
  w numeric := 0;
  m numeric := 0;
  ch numeric := 0;
  mx numeric := 0;
begin
  if uid is null then
    raise exception 'Giriş gerekli';
  end if;

  if exists (
    select 1 from public.account_suspensions s
    where s.user_id = uid and s.active
  ) then
    raise exception 'Hesabınız iki ardışık reddedilen gönderi nedeniyle askıya alınmıştır. Askıdan kaldırma talebi gönderebilirsiniz.';
  end if;

  if jsonb_typeof(p_items) is distinct from 'object' or p_items = '{}'::jsonb then
    raise exception 'Kategori seçin';
  end if;

  if p_address is not null and not exists (
    select 1 from public.addresses
    where id = p_address and user_id = uid
  ) then
    raise exception 'Adres geçersiz';
  end if;

  -- Only currently enabled payment methods may be used for new shipments.
  if p_payment is null or not exists (
    select 1 from public.payment_methods
    where code = p_payment and enabled = true
  ) then
    raise exception 'Ödeme yöntemi kullanılamıyor';
  end if;

  for r in select key, value from jsonb_each_text(p_items) loop
    select * into c
    from public.clothing_categories
    where code = r.key and enabled
    for share;

    if not found
       or r.value !~ '^[0-9]+(\\.[0-9]{1,2})?$'
       or r.value::numeric <= 0
       or r.value::numeric > 999999
       or round(r.value::numeric, 2) <> r.value::numeric then
      raise exception 'Kategori veya ağırlık geçersiz';
    end if;

    case r.key
      when 'women' then w := r.value::numeric;
      when 'men' then m := r.value::numeric;
      when 'children' then ch := r.value::numeric;
      when 'mixed' then mx := r.value::numeric;
      else
        extra_kg := extra_kg + r.value::numeric;
        extra_total := extra_total + r.value::numeric * c.unit_price;
    end case;
  end loop;

  insert into public.shipments(
    user_id, address_id, payment_method,
    women_kg, men_kg, children_kg, mixed_kg,
    extra_items_total, extra_items_kg
  )
  values (
    uid, p_address, p_payment,
    w, m, ch, mx,
    extra_total, extra_kg
  )
  returning id into sid;

  insert into public.shipment_items(
    shipment_id, category_code, category_label, weight_kg, unit_price
  )
  select sid, cat.code, cat.label, j.value::numeric, cat.unit_price
  from jsonb_each_text(p_items) j
  join public.clothing_categories cat on cat.code = j.key
  where cat.code not in ('women', 'men', 'children', 'mixed');

  return sid;
end
$function$;