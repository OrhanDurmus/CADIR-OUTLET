-- CADIR-OUTLET customer request center and shipment quality rules.
-- Forward-only migration. Do not apply to production until the migration drift review is complete.

alter table public.business_settings
  add column if not exists star_membership_min_kg numeric(8,2) not null default 10
    check (star_membership_min_kg > 0 and star_membership_min_kg <= 100000),
  add column if not exists star_fire_threshold_percent numeric(5,2) not null default 5
    check (star_fire_threshold_percent >= 0 and star_fire_threshold_percent <= 100);

alter table public.star_memberships
  add column if not exists star_count smallint not null default 0
    check (star_count >= 0 and star_count <= 1),
  add column if not exists eligible_kg numeric(12,2) not null default 0
    check (eligible_kg >= 0);

-- Preserve any already-active single-star membership when introducing the explicit counter.
update public.star_memberships
set star_count = 1
where enabled = true and star_count = 0;

create table if not exists public.customer_account_status (
  user_id uuid primary key references auth.users(id) on delete cascade,
  status text not null default 'active'
    check (status in ('active', 'suspended')),
  reason text,
  suspended_at timestamptz,
  updated_at timestamptz not null default now(),
  constraint customer_account_status_reason_length
    check (reason is null or char_length(reason) <= 1000)
);

create table if not exists public.customer_shipment_quality (
  shipment_id uuid primary key references public.shipments(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  requested_kg numeric(12,2) not null check (requested_kg > 0),
  accepted_kg numeric(12,2) not null check (accepted_kg >= 0),
  fire_kg numeric(12,2) not null check (fire_kg >= 0),
  fire_percent numeric(7,4) not null check (fire_percent >= 0 and fire_percent <= 100),
  evaluated_at timestamptz not null default clock_timestamp()
);

create index if not exists customer_shipment_quality_user_time_idx
  on public.customer_shipment_quality (user_id, evaluated_at desc, shipment_id desc);

create table if not exists public.customer_quality_evaluations (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  previous_shipment_id uuid not null references public.shipments(id) on delete cascade,
  current_shipment_id uuid not null unique references public.shipments(id) on delete cascade,
  requested_kg numeric(12,2) not null check (requested_kg > 0),
  fire_kg numeric(12,2) not null check (fire_kg >= 0),
  fire_percent numeric(7,4) not null check (fire_percent >= 0 and fire_percent <= 100),
  star_threshold_percent numeric(5,2) not null,
  star_dropped boolean not null default false,
  account_suspended boolean not null default false,
  created_at timestamptz not null default now(),
  unique (previous_shipment_id, current_shipment_id)
);

create index if not exists customer_quality_evaluations_user_time_idx
  on public.customer_quality_evaluations (user_id, created_at desc);

create table if not exists public.customer_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  request_type text not null
    check (request_type in ('call', 'payment_issue', 'app_issue', 'suspension_appeal', 'general')),
  subject text not null check (char_length(subject) between 3 and 120),
  message text not null check (char_length(message) between 3 and 3000),
  status text not null default 'new'
    check (status in ('new', 'queued', 'in_progress', 'resolved', 'rejected', 'approved', 'cancelled')),
  admin_note text check (admin_note is null or char_length(admin_note) <= 2000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  closed_at timestamptz
);

create index if not exists customer_requests_user_open_idx
  on public.customer_requests (user_id, status, created_at desc);

create index if not exists customer_requests_admin_queue_idx
  on public.customer_requests (status, request_type, created_at desc);

alter table public.customer_account_status enable row level security;
alter table public.customer_shipment_quality enable row level security;
alter table public.customer_quality_evaluations enable row level security;
alter table public.customer_requests enable row level security;

revoke all on public.customer_account_status from anon, authenticated;
revoke all on public.customer_shipment_quality from anon, authenticated;
revoke all on public.customer_quality_evaluations from anon, authenticated;
revoke all on public.customer_requests from anon, authenticated;

grant select on public.customer_account_status to authenticated;
grant select on public.customer_shipment_quality to authenticated;
grant select on public.customer_quality_evaluations to authenticated;
grant select, insert, update on public.customer_requests to authenticated;

drop policy if exists customer_account_status_read on public.customer_account_status;
create policy customer_account_status_read
  on public.customer_account_status for select to authenticated
  using (
    user_id = (select auth.uid())
    or (
      (select public.is_business_admin_for_rejected_dispositions())
      and coalesce((select auth.jwt() ->> 'aal'), '') = 'aal2'
    )
  );

drop policy if exists customer_shipment_quality_read on public.customer_shipment_quality;
create policy customer_shipment_quality_read
  on public.customer_shipment_quality for select to authenticated
  using (
    user_id = (select auth.uid())
    or (
      (select public.is_business_admin_for_rejected_dispositions())
      and coalesce((select auth.jwt() ->> 'aal'), '') = 'aal2'
    )
  );

drop policy if exists customer_quality_evaluations_read on public.customer_quality_evaluations;
create policy customer_quality_evaluations_read
  on public.customer_quality_evaluations for select to authenticated
  using (
    user_id = (select auth.uid())
    or (
      (select public.is_business_admin_for_rejected_dispositions())
      and coalesce((select auth.jwt() ->> 'aal'), '') = 'aal2'
    )
  );

drop policy if exists customer_requests_read on public.customer_requests;
create policy customer_requests_read
  on public.customer_requests for select to authenticated
  using (
    user_id = (select auth.uid())
    or (
      (select public.is_business_admin_for_rejected_dispositions())
      and coalesce((select auth.jwt() ->> 'aal'), '') = 'aal2'
    )
  );

drop policy if exists customer_requests_insert_own on public.customer_requests;
create policy customer_requests_insert_own
  on public.customer_requests for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and status = 'new'
    and admin_note is null
    and closed_at is null
  );

drop policy if exists customer_requests_admin_update on public.customer_requests;
create policy customer_requests_admin_update
  on public.customer_requests for update to authenticated
  using (
    (select public.is_business_admin_for_rejected_dispositions())
    and coalesce((select auth.jwt() ->> 'aal'), '') = 'aal2'
  )
  with check (
    (select public.is_business_admin_for_rejected_dispositions())
    and coalesce((select auth.jwt() ->> 'aal'), '') = 'aal2'
  );

-- The staff role is intentionally not allowed to administer or alter membership records.
drop policy if exists "Staff can update business settings" on public.business_settings;
drop policy if exists "Staff can insert star memberships" on public.star_memberships;
drop policy if exists "Staff can update star memberships" on public.star_memberships;
drop policy if exists "Staff can read star memberships" on public.star_memberships;

create or replace function public.guard_customer_request_write()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_open_count integer;
  v_account_status text;
  v_is_admin boolean;
begin
  v_is_admin := coalesce(public.is_business_admin_for_rejected_dispositions(), false)
    and coalesce(auth.jwt() ->> 'aal', '') = 'aal2';

  if tg_op = 'INSERT' then
    if auth.uid() is null or new.user_id <> auth.uid() then
      raise exception 'Talep yalnızca oturum açmış hesap adına oluşturulabilir.';
    end if;

    -- Lock the account row so concurrent requests cannot pass the two-open-request limit.
    perform 1 from auth.users where id = new.user_id for update;

    select status into v_account_status
    from public.customer_account_status
    where user_id = new.user_id;

    if coalesce(v_account_status, 'active') <> 'suspended'
       and new.request_type = 'suspension_appeal' then
      raise exception 'Aktif hesap için askı kaldırma başvurusu oluşturulamaz.';
    end if;

    select count(*) into v_open_count
    from public.customer_requests
    where user_id = new.user_id
      and status in ('new', 'queued', 'in_progress');

    if v_open_count >= 2 then
      raise exception 'Aynı anda en fazla iki açık talep oluşturabilirsiniz.';
    end if;

    new.status := 'new';
    new.admin_note := null;
    new.created_at := now();
    new.updated_at := now();
    new.closed_at := null;
    return new;
  end if;

  if not v_is_admin then
    raise exception 'Talep yönetimi için AAL2 yönetici doğrulaması gerekiyor.';
  end if;

  if new.user_id is distinct from old.user_id
     or new.request_type is distinct from old.request_type
     or new.subject is distinct from old.subject
     or new.message is distinct from old.message
     or new.created_at is distinct from old.created_at then
    raise exception 'Talebin sahibi ve içeriği değiştirilemez.';
  end if;

  new.updated_at := now();
  if new.status in ('resolved', 'rejected', 'approved', 'cancelled') then
    new.closed_at := coalesce(new.closed_at, now());
  else
    new.closed_at := null;
  end if;
  return new;
end;
$$;

revoke all on function public.guard_customer_request_write() from public, anon, authenticated;

create trigger customer_requests_guard_write
before insert or update on public.customer_requests
for each row execute function public.guard_customer_request_write();

create or replace function public.apply_customer_request_decision()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.request_type = 'suspension_appeal'
     and new.status = 'approved'
     and old.status is distinct from new.status then
    insert into public.customer_account_status (user_id, status, reason, suspended_at, updated_at)
    values (new.user_id, 'active', null, null, now())
    on conflict (user_id) do update
      set status = 'active', reason = null, suspended_at = null, updated_at = now();
  end if;
  return new;
end;
$$;

revoke all on function public.apply_customer_request_decision() from public, anon, authenticated;

create trigger customer_requests_apply_decision
after update of status on public.customer_requests
for each row execute function public.apply_customer_request_decision();

create or replace function public.prevent_suspended_customer_shipments()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_status text;
begin
  select status into v_status
  from public.customer_account_status
  where user_id = new.user_id;

  if v_status = 'suspended' then
    raise exception 'Hesabınız askıya alınmış. Yeni gönderi oluşturmak için askı kaldırma başvurusu yapın.';
  end if;
  return new;
end;
$$;

revoke all on function public.prevent_suspended_customer_shipments() from public, anon, authenticated;

drop trigger if exists shipments_block_suspended_customers on public.shipments;
create trigger shipments_block_suspended_customers
before insert on public.shipments
for each row execute function public.prevent_suspended_customer_shipments();

create or replace function public.process_customer_shipment_quality()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid;
  v_cancelled boolean;
  v_base_requested_kg numeric(12,2);
  v_itemized_requested_kg numeric(12,2);
  v_has_itemized boolean;
  v_requested_kg numeric(12,2);
  v_accepted_kg numeric(12,2);
  v_fire_kg numeric(12,2);
  v_minimum_kg numeric(8,2);
  v_star_threshold numeric(5,2);
  v_star_count smallint;
  v_eligible_kg numeric(12,2);
  v_previous record;
  v_pair_requested numeric(12,2);
  v_pair_fire numeric(12,2);
  v_pair_percent numeric(7,4);
  v_evaluation_id uuid;
  v_star_dropped boolean := false;
  v_account_suspended boolean := false;
begin
  if new.stage <> 'completed' or new.actual_kg is null then
    return new;
  end if;

  select s.user_id, s.cancelled,
         round(coalesce(s.women_kg, 0) + coalesce(s.men_kg, 0)
           + coalesce(s.children_kg, 0) + coalesce(s.mixed_kg, 0), 2),
         round(coalesce((select sum(i.weight_kg) from public.shipment_items i
                         where i.shipment_id = s.id), 0), 2),
         exists (select 1 from public.shipment_items i where i.shipment_id = s.id)
    into v_user_id, v_cancelled, v_base_requested_kg, v_itemized_requested_kg, v_has_itemized
  from public.shipments s
  where s.id = new.shipment_id;

  -- capture_legacy_items mirrors standard category weights into shipment_items.
  -- Prefer the complete item rows when present; otherwise use the legacy shipment columns.
  v_requested_kg := case
    when v_has_itemized then coalesce(v_itemized_requested_kg, 0)
    else coalesce(v_base_requested_kg, 0)
  end;

  if v_user_id is null or v_cancelled or v_requested_kg <= 0 then
    return new;
  end if;

  -- Serialize quality processing per customer and make shipment-level insertion idempotent.
  perform pg_advisory_xact_lock(hashtextextended(v_user_id::text, 0));

  -- actual_kg is the accepted total across shipment_items; those rows already include
  -- legacy standard categories copied by capture_legacy_items, so never add base columns again.
  v_accepted_kg := least(v_requested_kg, greatest(coalesce(new.actual_kg, 0), 0));
  v_fire_kg := greatest(v_requested_kg - v_accepted_kg, 0);

  insert into public.customer_shipment_quality (
    shipment_id, user_id, requested_kg, accepted_kg, fire_kg, fire_percent, evaluated_at
  ) values (
    new.shipment_id, v_user_id, v_requested_kg, v_accepted_kg, v_fire_kg,
    round((v_fire_kg / nullif(v_requested_kg, 0)) * 100, 4), clock_timestamp()
  )
  on conflict (shipment_id) do nothing;

  if not found then
    return new;
  end if;

  select star_membership_min_kg, star_fire_threshold_percent
    into v_minimum_kg, v_star_threshold
  from public.business_settings
  where id = true;

  v_minimum_kg := coalesce(v_minimum_kg, 10);
  v_star_threshold := coalesce(v_star_threshold, 5);

  -- Firesiz gönderiler, 10 kg üyelik eşiğine birikimli katkı sağlar.
  if v_fire_kg = 0 then
    insert into public.star_memberships (user_id, enabled, expires_at, updated_at, star_count, eligible_kg)
    values (v_user_id, false, null, now(), 0, v_requested_kg)
    on conflict (user_id) do update
      set eligible_kg = case
        when public.star_memberships.star_count = 0
          then public.star_memberships.eligible_kg + excluded.eligible_kg
        else public.star_memberships.eligible_kg
      end,
      updated_at = now()
    returning star_count, eligible_kg into v_star_count, v_eligible_kg;

    if coalesce(v_star_count, 0) = 0 and coalesce(v_eligible_kg, 0) >= v_minimum_kg then
      update public.star_memberships
      set enabled = true,
          star_count = 1,
          eligible_kg = greatest(0, v_eligible_kg - v_minimum_kg),
          updated_at = now()
      where user_id = v_user_id;
    end if;
  end if;

  select q.shipment_id, q.requested_kg, q.fire_kg, q.evaluated_at
    into v_previous
  from public.customer_shipment_quality q
  where q.user_id = v_user_id
    and q.shipment_id <> new.shipment_id
    and q.evaluated_at < (
      select current_quality.evaluated_at
      from public.customer_shipment_quality current_quality
      where current_quality.shipment_id = new.shipment_id
    )
  order by q.evaluated_at desc, q.shipment_id desc
  limit 1;

  if not found then
    return new;
  end if;

  select q.requested_kg, q.fire_kg
    into v_pair_requested, v_pair_fire
  from public.customer_shipment_quality q
  where q.shipment_id = new.shipment_id;

  v_pair_requested := v_pair_requested + v_previous.requested_kg;
  v_pair_fire := v_pair_fire + v_previous.fire_kg;
  v_pair_percent := round((v_pair_fire / nullif(v_pair_requested, 0)) * 100, 4);

  insert into public.customer_quality_evaluations (
    user_id, previous_shipment_id, current_shipment_id,
    requested_kg, fire_kg, fire_percent,
    star_threshold_percent
  ) values (
    v_user_id, v_previous.shipment_id, new.shipment_id,
    v_pair_requested, v_pair_fire, v_pair_percent,
    v_star_threshold
  )
  on conflict (current_shipment_id) do nothing
  returning id into v_evaluation_id;

  if v_evaluation_id is null then
    return new;
  end if;

  if v_pair_percent > v_star_threshold then
    update public.star_memberships
    set star_count = greatest(star_count - 1, 0),
        enabled = (greatest(star_count - 1, 0) > 0),
        eligible_kg = case when greatest(star_count - 1, 0) = 0 then 0 else eligible_kg end,
        updated_at = now()
    where user_id = v_user_id and star_count > 0;
    v_star_dropped := found;
  end if;

  -- Two consecutive shipments with any non-zero fire suspend the account, regardless of the combined percentage.
  if coalesce(v_previous.fire_kg, 0) > 0 and v_fire_kg > 0 then
    insert into public.customer_account_status (user_id, status, reason, suspended_at, updated_at)
    values (
      v_user_id, 'suspended',
      'Üst üste iki tamamlanmış gönderide fire tespit edildi. Son iki gönderinin ağırlıklı fire oranı: %' || v_pair_percent::text || '.',
      now(), now()
    )
    on conflict (user_id) do update
      set status = 'suspended',
          reason = excluded.reason,
          suspended_at = coalesce(public.customer_account_status.suspended_at, now()),
          updated_at = now();
    v_account_suspended := true;
  end if;

  update public.customer_quality_evaluations
  set star_dropped = v_star_dropped,
      account_suspended = v_account_suspended
  where id = v_evaluation_id;

  return new;
end;
$$;

revoke all on function public.process_customer_shipment_quality() from public, anon, authenticated;

drop trigger if exists shipment_operations_customer_quality on public.shipment_operations;
create trigger shipment_operations_customer_quality
after insert or update of stage, actual_kg on public.shipment_operations
for each row
when (new.stage = 'completed' and new.actual_kg is not null)
execute function public.process_customer_shipment_quality();


-- Staff accounts are limited to shipment intake and weighing.
alter table public.business_staff
  drop constraint if exists business_staff_permissions_check;

update public.business_staff
set permissions = array['shipments']::text[];

alter table public.business_staff
  add constraint business_staff_permissions_check
  check (permissions <@ array['shipments']::text[]);

create or replace function public.has_business_staff_permission(p_permission text)
returns boolean
language sql
stable
security definer
set search_path = pg_catalog, public
as $staff$
  select case
    when public.is_business_admin_for_rejected_dispositions()
      then coalesce(auth.jwt() ->> 'aal', '') = 'aal2'
    else
      p_permission = 'shipments'
      and exists (
        select 1 from public.business_staff s
        where s.user_id = auth.uid()
          and 'shipments' = any(s.permissions)
      )
  end;
$staff$;

revoke all on function public.has_business_staff_permission(text) from public, anon;
grant execute on function public.has_business_staff_permission(text) to authenticated;

create or replace function public.admin_update_business_staff_permissions(
  p_user_id uuid,
  p_permissions text[]
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $staff$
begin
  if not public.is_business_admin_for_rejected_dispositions()
     or coalesce(auth.jwt() ->> 'aal', '') <> 'aal2' then
    raise exception 'Personel yetkisini yalnızca AAL2 doğrulamalı yönetici değiştirebilir.';
  end if;

  if p_permissions is null
     or cardinality(p_permissions) <> 1
     or p_permissions[1] <> 'shipments' then
    raise exception 'Personel yalnızca gönderi kabul ve tartım yetkisine sahip olabilir.';
  end if;

  update public.business_staff
  set permissions = array['shipments']::text[]
  where user_id = p_user_id;

  if not found then
    raise exception 'Personel kaydı bulunamadı.';
  end if;
end;
$staff$;

revoke all on function public.admin_update_business_staff_permissions(uuid, text[]) from public, anon;
grant execute on function public.admin_update_business_staff_permissions(uuid, text[]) to authenticated;

create or replace function public.guard_staff_shipment_operations()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $staff$
declare
  v_is_admin boolean := public.is_business_admin_for_rejected_dispositions();
  v_is_staff boolean := public.has_business_staff_permission('shipments');
  v_expected_items_count integer;
  v_actual_items_count integer;
  v_actual_items_total numeric(12,2);
begin
  if v_is_admin then
    if coalesce(auth.jwt() ->> 'aal', '') <> 'aal2' then
      raise exception 'Yönetici gönderi işlemleri için AAL2 doğrulaması gerekli.';
    end if;
    return new;
  end if;

  if not v_is_staff then
    return new;
  end if;

  if new.stage not in ('pending', 'in_transit', 'received', 'weighed') then
    raise exception 'Personel yalnızca gönderi kabul ve tartım aşamalarını yönetebilir.';
  end if;

  if new.stage = 'weighed' then
    if new.actual_kg is null or new.actual_kg <= 0
       or jsonb_typeof(new.actual_items) is distinct from 'object' then
      raise exception 'Tartım aşaması için geçerli kategori ağırlıkları zorunludur.';
    end if;

    if exists (
      select 1 from jsonb_each(new.actual_items) item
      where jsonb_typeof(item.value) <> 'number'
    ) then
      raise exception 'Kategori ağırlıkları sayısal olmalıdır.';
    end if;

    if exists (
      select 1 from jsonb_each(new.actual_items) item
      where (item.value #>> '{}')::numeric < 0
         or (item.value #>> '{}')::numeric > 999999
         or round((item.value #>> '{}')::numeric, 2) <> (item.value #>> '{}')::numeric
    ) then
      raise exception 'Kategori ağırlıkları 0–999999 kg aralığında ve en fazla iki ondalık olmalıdır.';
    end if;

    select count(*) into v_expected_items_count
    from public.shipment_items
    where shipment_id = new.shipment_id;

    select count(*), round(coalesce(sum((item.value #>> '{}')::numeric), 0), 2)
      into v_actual_items_count, v_actual_items_total
    from jsonb_each(new.actual_items) item;

    if v_expected_items_count = 0
       or v_actual_items_count <> v_expected_items_count
       or exists (
         select 1 from public.shipment_items expected
         where expected.shipment_id = new.shipment_id
           and not (new.actual_items ? expected.category_code)
       )
       or exists (
         select 1 from jsonb_object_keys(new.actual_items) actual(category_code)
         where not exists (
           select 1 from public.shipment_items expected
           where expected.shipment_id = new.shipment_id
             and expected.category_code = actual.category_code
         )
       )
       or v_actual_items_total is distinct from new.actual_kg then
      raise exception 'Tartım toplamı kategori ağırlıklarıyla eşleşmiyor.';
    end if;
  end if;

  if tg_op = 'UPDATE' then
    if new.shipment_id is distinct from old.shipment_id then
      raise exception 'Personel tartım kaydını başka gönderiye taşıyamaz.';
    end if;

    if old.stage in ('weighed', 'completed')
       and (
         new.actual_kg is distinct from old.actual_kg
         or new.actual_items is distinct from old.actual_items
       ) then
      raise exception 'Tartım tamamlandıktan sonra personel ağırlık kaydını değiştiremez.';
    end if;

    if old.stage not in ('pending', 'in_transit', 'received', 'weighed') then
      raise exception 'Personel terminal durumdaki gönderiyi değiştiremez.';
    end if;

    if array_position(array['pending','in_transit','received','weighed']::text[], new.stage)
       < array_position(array['pending','in_transit','received','weighed']::text[], old.stage) then
      raise exception 'Personel gönderi aşamasını geriye alamaz.';
    end if;
  end if;

  if tg_op = 'INSERT' then
    if new.payment_status <> 'pending'
       or new.approved_amount is not null
       or new.paid_at is not null
       or new.payment_reference is not null
       or new.payment_note is not null
       or new.photo_retention_hold then
      raise exception 'Personel ödeme veya yöneticiye özel alanları değiştiremez.';
    end if;
  else
    if new.payment_status is distinct from old.payment_status
       or new.approved_amount is distinct from old.approved_amount
       or new.paid_at is distinct from old.paid_at
       or new.payment_reference is distinct from old.payment_reference
       or new.payment_note is distinct from old.payment_note
       or new.photo_retention_hold is distinct from old.photo_retention_hold then
      raise exception 'Personel ödeme veya yöneticiye özel alanları değiştiremez.';
    end if;
  end if;

  return new;
end;
$staff$;

revoke all on function public.guard_staff_shipment_operations() from public, anon, authenticated;

drop trigger if exists staff_shipment_operations_guard on public.shipment_operations;
create trigger staff_shipment_operations_guard
before insert or update on public.shipment_operations
for each row execute function public.guard_staff_shipment_operations();


-- Staff may use the weighing RPC without MFA; managers still require AAL2.
create or replace function public.calculate_shipment_weighing(
  p_shipment uuid,
  p_items jsonb
)
returns jsonb
language plpgsql
set search_path = ''
as $weighing$
declare
  s public.shipments%rowtype;
  r record;
  w numeric;
  total_kg numeric := 0;
  amount numeric := 0;
  bonus numeric := 0;
  n integer := 0;
  v_is_admin boolean;
begin
  if auth.uid() is null then
    raise exception 'Giriş gerekli';
  end if;

  v_is_admin := public.is_business_admin_for_rejected_dispositions();
  if v_is_admin then
    if coalesce(auth.jwt() ->> 'aal', '') <> 'aal2' then
      raise exception 'Yönetici tartım işlemi için AAL2 doğrulaması gerekli.';
    end if;
  elsif not public.has_business_staff_permission('shipments') then
    raise exception 'Gönderi tartım yetkisi gerekli.';
  end if;

  select * into strict s
  from public.shipments
  where id = p_shipment and not cancelled;

  if s.bonus_min_kg_snapshot is null then
    raise exception 'Eski gönderi: kampanya koşulu doğrulanmalı';
  end if;
  if p_items is null or jsonb_typeof(p_items) <> 'object' then
    raise exception 'Geçersiz tartım';
  end if;

  for r in select * from public.shipment_items where shipment_id = p_shipment loop
    if jsonb_typeof(p_items -> r.category_code) is distinct from 'number' then
      raise exception 'Kategori ağırlığı gerekli';
    end if;
    w := (p_items ->> r.category_code)::numeric;
    if w < 0 or w > 999999 or w <> round(w, 2) then
      raise exception 'Geçersiz ağırlık';
    end if;
    total_kg := total_kg + w;
    amount := amount + w * r.unit_price;
    n := n + 1;
  end loop;

  if n = 0 or n <> (select count(*) from jsonb_object_keys(p_items)) or total_kg <= 0 then
    raise exception 'Geçersiz kategori veya toplam';
  end if;

  if total_kg >= s.bonus_min_kg_snapshot then
    bonus := s.bonus_amount;
  end if;

  if v_is_admin then
    return jsonb_build_object(
      'actual_kg', total_kg,
      'approved_amount', round(amount + bonus, 2),
      'bonus', bonus
    );
  end if;

  return jsonb_build_object('actual_kg', total_kg);
end;
$weighing$;

notify pgrst, 'reload schema';
