drop policy if exists garment_read_own on storage.objects;
create policy garment_read_own on storage.objects
for select to authenticated
using (
  bucket_id = 'garment-photos'
  and (storage.foldername(name))[1] = auth.uid()::text
  and exists (
    select 1
    from public.shipment_photos p
    join public.shipments s on s.id = p.shipment_id
    where p.object_path = objects.name
      and p.deleted_at is null
      and s.user_id = auth.uid()
  )
);
