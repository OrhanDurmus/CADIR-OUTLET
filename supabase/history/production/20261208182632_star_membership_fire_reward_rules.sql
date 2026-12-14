create table if not exists public.star_reward_balances (
  user_id uuid primary key references auth.users(id) on delete cascade,
  stars integer not null default 0 check (stars >= 0),
  consecutive_high_fire integer not null default 0 check (consecutive_high_fire between 0 and 1),
  updated_at timestamptz not null default now()
);
create table if not exists public.star_reward_events (
  id bigint generated always as identity primary key,
  shipment_id uuid not null unique references public.shipments(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  gross_kg numeric not null,
  fire_kg numeric not null,
  fire_percentage numeric not null,
  stars_delta integer not null,
  reason text not null,
  created_at timestamptz not null default now()
);
alter table public.star_reward_balances enable row level security;
alter table public.star_reward_events enable row level security;
drop policy if exists "Users can read own star reward balance" on public.star_reward_balances;
create policy "Users can read own star reward balance" on public.star_reward_balances for select to authenticated using (user_id = (select auth.uid()));
drop policy if exists "Users can read own star reward events" on public.star_reward_events;
create policy "Users can read own star reward events" on public.star_reward_events for select to authenticated using (user_id = (select auth.uid()));
grant select on public.star_reward_balances, public.star_reward_events to authenticated;
grant usage, select on sequence public.star_reward_events_id_seq to authenticated;
create or replace function public.apply_star_reward_for_completed_shipment()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_user uuid;
  v_gross numeric;
  v_fire numeric;
  v_pct numeric;
  v_delta integer := 0;
  v_reason text;
  v_stars integer;
  v_streak integer;
begin
  if new.stage <> 'completed' or (tg_op = 'UPDATE' and old.stage = 'completed') then
    return new;
  end if;
  select s.user_id into v_user from public.shipments s where s.id = new.shipment_id and s.cancelled = false;
  if v_user is null then return new; end if;
  v_gross := coalesce(new.gross_kg, new.actual_kg, 0);
  v_fire := coalesce(new.fire_kg, 0);
  if v_gross <= 0 then return new; end if;
  v_pct := case when new.fire_percentage is not null then new.fire_percentage
                else (v_fire / v_gross) * 100 end;
  insert into public.star_reward_balances(user_id) values (v_user)
  on conflict (user_id) do nothing;
  select stars, consecutive_high_fire into v_stars, v_streak
  from public.star_reward_balances where user_id = v_user for update;
  if v_pct > 5 then
    if v_streak = 1 then
      v_delta := case when v_stars > 0 then -1 else 0 end;
      v_streak := 0;
      v_reason := 'Arka arkaya iki gönderide %5 üzeri fire';
    else
      v_streak := 1;
      v_reason := 'İlk %5 üzeri fire gönderisi; ardışık takip';
    end if;
  else
    v_streak := 0;
    if v_gross >= 10 and v_fire = 0 then
      v_delta := 1;
      v_reason := 'En az 10 kg ve firesiz gönderi';
    else
      v_reason := 'Yıldız kazanma koşulu sağlanmadı; yüksek fire serisi sıfırlandı';
    end if;
  end if;
  update public.star_reward_balances
  set stars = greatest(0, stars + v_delta),
      consecutive_high_fire = v_streak,
      updated_at = now()
  where user_id = v_user returning stars into v_stars;
  insert into public.star_reward_events(shipment_id,user_id,gross_kg,fire_kg,fire_percentage,stars_delta,reason)
  values(new.shipment_id,v_user,v_gross,v_fire,v_pct,v_delta,v_reason)
  on conflict (shipment_id) do nothing;
  return new;
end $$;
drop trigger if exists apply_star_reward_on_completion on public.shipment_operations;
create trigger apply_star_reward_on_completion
after insert or update of stage on public.shipment_operations
for each row execute function public.apply_star_reward_for_completed_shipment();
