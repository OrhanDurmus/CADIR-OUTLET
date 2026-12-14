
create table if not exists public.business_finance_entries (
  id uuid primary key default gen_random_uuid(),
  entry_type text not null check (entry_type in ('purchase','expense')),
  description text not null check (length(btrim(description)) between 2 and 240),
  supplier text,
  quantity numeric(14,3) not null default 0 check (quantity >= 0),
  unit text not null default 'adet' check (length(unit) between 1 and 24),
  unit_cost numeric(14,2) not null default 0 check (unit_cost >= 0),
  total_amount numeric(14,2) not null check (total_amount >= 0),
  paid_amount numeric(14,2) not null default 0 check (paid_amount >= 0 and paid_amount <= total_amount),
  payment_method text,
  entry_date date not null default (now() at time zone 'Europe/Istanbul')::date,
  notes text,
  created_by uuid not null default auth.uid() references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.business_finance_entries enable row level security;
revoke all on public.business_finance_entries from anon, authenticated;
grant select, insert, update, delete on public.business_finance_entries to authenticated;
drop policy if exists "Admins manage business finance entries" on public.business_finance_entries;
create policy "Admins manage business finance entries"
on public.business_finance_entries
for all to authenticated
using (
  (select public.is_business_admin_for_rejected_dispositions())
  and coalesce(auth.jwt() ->> 'aal','') = 'aal2'
)
with check (
  (select public.is_business_admin_for_rejected_dispositions())
  and coalesce(auth.jwt() ->> 'aal','') = 'aal2'
  and created_by = (select auth.uid())
);
create index if not exists business_finance_entries_date_idx on public.business_finance_entries(entry_date desc);
create index if not exists business_finance_entries_type_idx on public.business_finance_entries(entry_type, entry_date desc);
