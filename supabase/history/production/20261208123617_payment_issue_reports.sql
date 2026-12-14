create table if not exists public.payment_issue_reports (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  shipment_id uuid not null references public.shipments(id) on delete cascade,
  message text not null check (char_length(trim(message)) between 5 and 1000),
  status text not null default 'open' check (status in ('open','resolved')),
  created_at timestamptz not null default now(),
  resolved_at timestamptz
);
alter table public.payment_issue_reports enable row level security;
grant insert, select, update on public.payment_issue_reports to authenticated;
drop policy if exists "Customers create own payment issue reports" on public.payment_issue_reports;
create policy "Customers create own payment issue reports" on public.payment_issue_reports for insert to authenticated with check (
  user_id = auth.uid() and exists (select 1 from public.shipments s where s.id = shipment_id and s.user_id = auth.uid())
);
drop policy if exists "Admins read payment issue reports" on public.payment_issue_reports;
create policy "Admins read payment issue reports" on public.payment_issue_reports for select to authenticated using (
  exists (select 1 from public.business_admins a where a.user_id = auth.uid())
  or exists (select 1 from public.business_staff st where st.user_id = auth.uid())
);
drop policy if exists "Admins resolve payment issue reports" on public.payment_issue_reports;
create policy "Admins resolve payment issue reports" on public.payment_issue_reports for update to authenticated using (
  exists (select 1 from public.business_admins a where a.user_id = auth.uid())
  or exists (select 1 from public.business_staff st where st.user_id = auth.uid())
) with check (
  exists (select 1 from public.business_admins a where a.user_id = auth.uid())
  or exists (select 1 from public.business_staff st where st.user_id = auth.uid())
);
