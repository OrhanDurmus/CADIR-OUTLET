drop policy if exists "Customers read own payment evidence" on storage.objects;
create policy "Customers read own payment evidence" on storage.objects
for select to authenticated
using (
  bucket_id = 'payment-issue-evidence'
  and (storage.foldername(name))[1] = auth.uid()::text
  and exists (
    select 1
    from public.payment_issue_reports r
    join public.shipments s on s.id = r.shipment_id
    where r.photo_path = objects.name
      and r.user_id = auth.uid()
      and s.user_id = auth.uid()
  )
);
