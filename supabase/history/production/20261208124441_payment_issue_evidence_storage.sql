alter table public.payment_issue_reports add column if not exists photo_path text;
insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values ('payment-issue-evidence','payment-issue-evidence',false,8388608,array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public=false,file_size_limit=8388608,allowed_mime_types=array['image/jpeg','image/png','image/webp'];
drop policy if exists "Customers upload own payment evidence" on storage.objects;
create policy "Customers upload own payment evidence" on storage.objects for insert to authenticated
with check (bucket_id='payment-issue-evidence' and (storage.foldername(name))[1]=auth.uid()::text and exists (
 select 1 from public.shipments s where s.id::text=(storage.foldername(name))[2] and s.user_id=auth.uid()
));
drop policy if exists "Admins read payment evidence" on storage.objects;
create policy "Admins read payment evidence" on storage.objects for select to authenticated
using (bucket_id='payment-issue-evidence' and (
 exists(select 1 from public.business_admins a where a.user_id=auth.uid())
 or exists(select 1 from public.business_staff st where st.user_id=auth.uid())
));
drop policy if exists "Customers read own payment evidence" on storage.objects;
create policy "Customers read own payment evidence" on storage.objects for select to authenticated
using (bucket_id='payment-issue-evidence' and (storage.foldername(name))[1]=auth.uid()::text);
