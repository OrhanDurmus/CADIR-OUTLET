begin;

create policy profiles_combined_read
on public.profiles
for select to authenticated
using (
  user_id = (select auth.uid())
  or (
    ((select auth.jwt()) ->> 'aal') = 'aal2'
    and exists (
      select 1 from public.business_admins
      where business_admins.user_id = (select auth.uid())
    )
  )
);

create policy own_profile_insert
on public.profiles
for insert to authenticated
with check (user_id = (select auth.uid()));

create policy own_profile_update
on public.profiles
for update to authenticated
using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));

create policy own_profile_delete
on public.profiles
for delete to authenticated
using (user_id = (select auth.uid()));

drop policy own_profile on public.profiles;
drop policy profiles_admin_read on public.profiles;

commit;