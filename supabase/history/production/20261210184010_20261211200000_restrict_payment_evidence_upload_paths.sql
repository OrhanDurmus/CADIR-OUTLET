drop policy if exists "Customers upload own payment evidence" on storage.objects;

create policy "Customers upload own payment evidence"
on storage.objects
for insert
to authenticated
with check (
  bucket_id = 'payment-issue-evidence'
  and name ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}[.](jpg|png|webp)$'
  and (storage.foldername(name))[1] = auth.uid()::text
  and exists (
    select 1
    from public.shipments s
    where s.id::text = (storage.foldername(name))[2]
      and s.user_id = auth.uid()
  )
);