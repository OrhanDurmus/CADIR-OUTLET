begin;

create policy bank_recipients_combined_read
on public.bank_recipients
for select to authenticated
using (
  user_id = (select auth.uid())
  or (
    (select auth.jwt() ->> 'aal') = 'aal2'
    and exists (
      select 1 from public.business_admins
      where business_admins.user_id = (select auth.uid())
    )
  )
);
drop policy bank_admin_read on public.bank_recipients;
drop policy bank_owner_read on public.bank_recipients;

create policy shipment_bank_recipients_combined_read
on public.shipment_bank_recipients
for select to authenticated
using (
  exists (
    select 1 from public.shipments s
    where s.id = shipment_bank_recipients.shipment_id
      and s.user_id = (select auth.uid())
  )
  or (
    (select auth.jwt() ->> 'aal') = 'aal2'
    and exists (
      select 1 from public.business_admins
      where business_admins.user_id = (select auth.uid())
    )
  )
);
drop policy snapshot_admin_read on public.shipment_bank_recipients;
drop policy snapshot_owner_read on public.shipment_bank_recipients;

create policy shipment_items_combined_read
on public.shipment_items
for select to authenticated
using (
  exists (
    select 1 from public.shipments s
    where s.id = shipment_items.shipment_id
      and s.user_id = (select auth.uid())
  )
  or (
    (select auth.jwt() ->> 'aal') = 'aal2'
    and exists (
      select 1 from public.business_admins
      where business_admins.user_id = (select auth.uid())
    )
  )
);
drop policy admin_read_shipment_items on public.shipment_items;
drop policy own_items_read on public.shipment_items;

create policy shipment_operations_combined_read
on public.shipment_operations
for select to authenticated
using (
  exists (
    select 1 from public.shipments s
    where s.id = shipment_operations.shipment_id
      and s.user_id = (select auth.uid())
  )
  or (
    (select auth.jwt() ->> 'aal') = 'aal2'
    and exists (
      select 1 from public.business_admins
      where business_admins.user_id = (select auth.uid())
    )
  )
);
drop policy operations_admin_read on public.shipment_operations;
drop policy operations_owner_read on public.shipment_operations;

create policy shipment_photos_combined_read
on public.shipment_photos
for select to authenticated
using (
  exists (
    select 1 from public.shipments s
    where s.id = shipment_photos.shipment_id
      and s.user_id = (select auth.uid())
  )
  or (
    (select auth.jwt() ->> 'aal') = 'aal2'
    and exists (
      select 1 from public.business_admins
      where business_admins.user_id = (select auth.uid())
    )
  )
);
drop policy garment_photo_admin_read on public.shipment_photos;
drop policy garment_photo_owner_read on public.shipment_photos;

create policy shipments_combined_read
on public.shipments
for select to authenticated
using (
  user_id = (select auth.uid())
  or (
    (select auth.jwt() ->> 'aal') = 'aal2'
    and exists (
      select 1 from public.business_admins
      where business_admins.user_id = (select auth.uid())
    )
  )
);
drop policy own_shipment_read on public.shipments;
drop policy shipments_admin_read on public.shipments;

create policy star_memberships_combined_read
on public.star_memberships
for select to authenticated
using (
  user_id = (select auth.uid())
  or (
    (select auth.jwt() ->> 'aal') = 'aal2'
    and exists (
      select 1 from public.business_admins
      where business_admins.user_id = (select auth.uid())
    )
  )
);
drop policy star_admin_read on public.star_memberships;
drop policy star_own_read on public.star_memberships;

commit;