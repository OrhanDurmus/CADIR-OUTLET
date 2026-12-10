drop policy if exists "Customers create own payment issue reports" on public.payment_issue_reports;
create policy "Customers create own payment issue reports"
on public.payment_issue_reports
for insert
to authenticated
with check (
  user_id = (select auth.uid())
  and status = 'open'
  and exists (
    select 1
    from public.shipments s
    where s.id = payment_issue_reports.shipment_id
      and s.user_id = (select auth.uid())
  )
  and (
    photo_path is null
    or photo_path ~ (
      '^' || (select auth.uid())::text || '/'
      || shipment_id::text || '/[0-9a-f-]{36}[.](jpg|png|webp)$'
    )
  )
);