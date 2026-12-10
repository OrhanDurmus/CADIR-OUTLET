-- Allow a customer to clean up only their own unreferenced garment upload objects.
-- Referenced shipment photos remain protected; staff/admin access is unchanged.
drop policy if exists "Customers remove own unreferenced garment photos" on storage.objects;
create policy "Customers remove own unreferenced garment photos"
on storage.objects
for delete
to authenticated
using (
  bucket_id = 'garment-photos'
  and name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}/[a-z][a-z0-9_-]{0,63}/[0-9a-f-]{36}[.]jpg$'
  and split_part(name, '/', 1) = (select auth.uid())::text
  and not exists (
    select 1 from public.shipment_photos p
    where p.object_path = objects.name
  )
);
