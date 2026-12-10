-- Allow customers to roll back only their own unreferenced payment-evidence upload.
-- This is needed when the Storage upload succeeds but the report INSERT fails.
drop policy if exists "Customers remove own unreferenced payment evidence" on storage.objects;
create policy "Customers remove own unreferenced payment evidence"
on storage.objects
for delete
to authenticated
using (
  bucket_id = 'payment-issue-evidence'
  and name ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}[.](jpg|png|webp)$'
  and split_part(name, '/', 1) = (select auth.uid())::text
  and exists (
    select 1
    from public.shipments s
    where s.id::text = split_part(objects.name, '/', 2)
      and s.user_id = (select auth.uid())
  )
  and not exists (
    select 1
    from public.payment_issue_reports r
    where r.photo_path = objects.name
  )
);
