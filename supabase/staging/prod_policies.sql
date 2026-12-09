-- PROD-ONLY POLICIES (staging icin)
-- Repo migration'larinin kapsamadigi, prod'da CANLI olan politikalar
-- (kayip ilk migration'lar / dashboard duzenlemeleri). Yalnizca staging'de
-- baseline + migrations sonrasi uygulanir; production'a uygulanmaz.
-- Kaynak: audit-sonuc.txt BLOK 3. 37 politika migration'larda zaten var.

drop policy if exists "AAL2 admins read suspension requests" on public.account_suspension_requests;
create policy "AAL2 admins read suspension requests" on public.account_suspension_requests for SELECT to authenticated using (((( SELECT (auth.jwt() ->> 'aal'::text)) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins a WHERE (a.user_id = ( SELECT auth.uid() AS uid))))));

drop policy if exists "AAL2 admins update suspension requests" on public.account_suspension_requests;
create policy "AAL2 admins update suspension requests" on public.account_suspension_requests for UPDATE to authenticated using (((( SELECT (auth.jwt() ->> 'aal'::text)) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins a WHERE (a.user_id = ( SELECT auth.uid() AS uid)))))) with check (((( SELECT (auth.jwt() ->> 'aal'::text)) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins a WHERE (a.user_id = ( SELECT auth.uid() AS uid))))));

drop policy if exists "Customers read own suspension requests" on public.account_suspension_requests;
create policy "Customers read own suspension requests" on public.account_suspension_requests for SELECT to authenticated using ((user_id = ( SELECT auth.uid() AS uid)));

drop policy if exists "Customers request own suspension review" on public.account_suspension_requests;
create policy "Customers request own suspension review" on public.account_suspension_requests for INSERT to authenticated with check (((user_id = ( SELECT auth.uid() AS uid)) AND (EXISTS ( SELECT 1 FROM account_suspensions s WHERE ((s.user_id = ( SELECT auth.uid() AS uid)) AND s.active)))));

drop policy if exists "AAL2 admins read suspensions" on public.account_suspensions;
create policy "AAL2 admins read suspensions" on public.account_suspensions for SELECT to authenticated using (((( SELECT (auth.jwt() ->> 'aal'::text)) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins a WHERE (a.user_id = ( SELECT auth.uid() AS uid))))));

drop policy if exists "Customers read own suspension" on public.account_suspensions;
create policy "Customers read own suspension" on public.account_suspensions for SELECT to authenticated using ((user_id = ( SELECT auth.uid() AS uid)));

drop policy if exists "own_address" on public.addresses;
create policy "own_address" on public.addresses for ALL to authenticated using ((( SELECT auth.uid() AS uid) = user_id)) with check ((( SELECT auth.uid() AS uid) = user_id));

drop policy if exists "content_admin_update" on public.app_content;
create policy "content_admin_update" on public.app_content for UPDATE to authenticated using ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))) with check ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid))))));

drop policy if exists "content_read" on public.app_content;
create policy "content_read" on public.app_content for SELECT to anon, authenticated using (true);

drop policy if exists "Customers create own app issue reports" on public.app_issue_reports;
create policy "Customers create own app issue reports" on public.app_issue_reports for INSERT to authenticated with check ((user_id = ( SELECT auth.uid() AS uid)));

drop policy if exists "bank_owner_insert" on public.bank_recipients;
create policy "bank_owner_insert" on public.bank_recipients for INSERT to authenticated with check ((user_id = ( SELECT auth.uid() AS uid)));

drop policy if exists "bank_owner_update" on public.bank_recipients;
create policy "bank_owner_update" on public.bank_recipients for UPDATE to authenticated using ((user_id = ( SELECT auth.uid() AS uid))) with check ((user_id = ( SELECT auth.uid() AS uid)));

drop policy if exists "bank_recipients_combined_read" on public.bank_recipients;
create policy "bank_recipients_combined_read" on public.bank_recipients for SELECT to authenticated using (((user_id = ( SELECT auth.uid() AS uid)) OR (((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))));

drop policy if exists "own_admin_membership" on public.business_admins;
create policy "own_admin_membership" on public.business_admins for SELECT to authenticated using ((user_id = ( SELECT auth.uid() AS uid)));

drop policy if exists "admin_settings_update" on public.business_settings;
create policy "admin_settings_update" on public.business_settings for UPDATE to authenticated using ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))) with check ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid))))));

drop policy if exists "read_settings" on public.business_settings;
create policy "read_settings" on public.business_settings for SELECT to anon, authenticated using (true);

drop policy if exists "AAL2 admins read callback requests" on public.callback_requests;
create policy "AAL2 admins read callback requests" on public.callback_requests for SELECT to authenticated using (((( SELECT (auth.jwt() ->> 'aal'::text)) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins a WHERE (a.user_id = ( SELECT auth.uid() AS uid))))));

drop policy if exists "AAL2 admins update callback requests" on public.callback_requests;
create policy "AAL2 admins update callback requests" on public.callback_requests for UPDATE to authenticated using (((( SELECT (auth.jwt() ->> 'aal'::text)) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins a WHERE (a.user_id = ( SELECT auth.uid() AS uid)))))) with check (((( SELECT (auth.jwt() ->> 'aal'::text)) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins a WHERE (a.user_id = ( SELECT auth.uid() AS uid))))));

drop policy if exists "Customers create own callback requests" on public.callback_requests;
create policy "Customers create own callback requests" on public.callback_requests for INSERT to authenticated with check (((user_id = ( SELECT auth.uid() AS uid)) AND (status = 'pending'::text) AND (completed_at IS NULL) AND (handled_by IS NULL) AND ((due_at >= (now() + '47:00:00'::interval)) AND (due_at <= (now() + '49:00:00'::interval)))));

drop policy if exists "Customers read own callback requests" on public.callback_requests;
create policy "Customers read own callback requests" on public.callback_requests for SELECT to authenticated using ((user_id = ( SELECT auth.uid() AS uid)));

drop policy if exists "category_admin_insert" on public.clothing_categories;
create policy "category_admin_insert" on public.clothing_categories for INSERT to authenticated with check ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid))))));

drop policy if exists "category_admin_update" on public.clothing_categories;
create policy "category_admin_update" on public.clothing_categories for UPDATE to authenticated using ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))) with check ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid))))));

drop policy if exists "category_read" on public.clothing_categories;
create policy "category_read" on public.clothing_categories for SELECT to anon, authenticated using (true);

drop policy if exists "Customers create own payment issue reports" on public.payment_issue_reports;
create policy "Customers create own payment issue reports" on public.payment_issue_reports for INSERT to authenticated with check (((user_id = auth.uid()) AND (EXISTS ( SELECT 1 FROM shipments s WHERE ((s.id = payment_issue_reports.shipment_id) AND (s.user_id = auth.uid()))))));

drop policy if exists "Customers read own payment issue reports" on public.payment_issue_reports;
create policy "Customers read own payment issue reports" on public.payment_issue_reports for SELECT to authenticated using ((user_id = ( SELECT auth.uid() AS uid)));

drop policy if exists "payment_admin_insert" on public.payment_methods;
create policy "payment_admin_insert" on public.payment_methods for INSERT to authenticated with check ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid))))));

drop policy if exists "payment_admin_update" on public.payment_methods;
create policy "payment_admin_update" on public.payment_methods for UPDATE to authenticated using ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))) with check ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid))))));

drop policy if exists "payment_read" on public.payment_methods;
create policy "payment_read" on public.payment_methods for SELECT to anon, authenticated using (true);

drop policy if exists "own_profile_delete" on public.profiles;
create policy "own_profile_delete" on public.profiles for DELETE to authenticated using ((user_id = ( SELECT auth.uid() AS uid)));

drop policy if exists "own_profile_insert" on public.profiles;
create policy "own_profile_insert" on public.profiles for INSERT to authenticated with check ((user_id = ( SELECT auth.uid() AS uid)));

drop policy if exists "own_profile_update" on public.profiles;
create policy "own_profile_update" on public.profiles for UPDATE to authenticated using ((user_id = ( SELECT auth.uid() AS uid))) with check ((user_id = ( SELECT auth.uid() AS uid)));

drop policy if exists "profiles_combined_read" on public.profiles;
create policy "profiles_combined_read" on public.profiles for SELECT to authenticated using (((user_id = ( SELECT auth.uid() AS uid)) OR (((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))));

drop policy if exists "admin_audit_read" on public.settings_audit;
create policy "admin_audit_read" on public.settings_audit for SELECT to authenticated using ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid))))));

drop policy if exists "archive_delete" on public.shipment_archive;
create policy "archive_delete" on public.shipment_archive for DELETE to authenticated using ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid))))));

drop policy if exists "archive_insert" on public.shipment_archive;
create policy "archive_insert" on public.shipment_archive for INSERT to authenticated with check ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))) AND (EXISTS ( SELECT 1 FROM shipments s WHERE ((s.id = shipment_archive.shipment_id) AND (s.cancelled OR (EXISTS ( SELECT 1 FROM shipment_operations o WHERE ((o.shipment_id = s.id) AND (o.stage = 'completed'::text))))))))));

drop policy if exists "archive_read" on public.shipment_archive;
create policy "archive_read" on public.shipment_archive for SELECT to authenticated using ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid))))));

drop policy if exists "shipment_bank_recipients_combined_read" on public.shipment_bank_recipients;
create policy "shipment_bank_recipients_combined_read" on public.shipment_bank_recipients for SELECT to authenticated using (((EXISTS ( SELECT 1 FROM shipments s WHERE ((s.id = shipment_bank_recipients.shipment_id) AND (s.user_id = ( SELECT auth.uid() AS uid))))) OR (((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))));

drop policy if exists "shipment_items_combined_read" on public.shipment_items;
create policy "shipment_items_combined_read" on public.shipment_items for SELECT to authenticated using (((EXISTS ( SELECT 1 FROM shipments s WHERE ((s.id = shipment_items.shipment_id) AND (s.user_id = ( SELECT auth.uid() AS uid))))) OR (((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))));

drop policy if exists "operations_admin_insert" on public.shipment_operations;
create policy "operations_admin_insert" on public.shipment_operations for INSERT to authenticated with check ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))) AND (EXISTS ( SELECT 1 FROM shipments s WHERE ((s.id = shipment_operations.shipment_id) AND (NOT s.cancelled))))));

drop policy if exists "operations_admin_update" on public.shipment_operations;
create policy "operations_admin_update" on public.shipment_operations for UPDATE to authenticated using ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))) with check ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))) AND (EXISTS ( SELECT 1 FROM shipments s WHERE ((s.id = shipment_operations.shipment_id) AND (NOT s.cancelled))))));

drop policy if exists "shipment_operations_combined_read" on public.shipment_operations;
create policy "shipment_operations_combined_read" on public.shipment_operations for SELECT to authenticated using (((EXISTS ( SELECT 1 FROM shipments s WHERE ((s.id = shipment_operations.shipment_id) AND (s.user_id = ( SELECT auth.uid() AS uid))))) OR (((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))));

drop policy if exists "shipment_photos_combined_read" on public.shipment_photos;
create policy "shipment_photos_combined_read" on public.shipment_photos for SELECT to authenticated using (((EXISTS ( SELECT 1 FROM shipments s WHERE ((s.id = shipment_photos.shipment_id) AND (s.user_id = ( SELECT auth.uid() AS uid))))) OR (((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))));

drop policy if exists "own_shipment_cancel" on public.shipments;
create policy "own_shipment_cancel" on public.shipments for UPDATE to authenticated using (((( SELECT auth.uid() AS uid) = user_id) AND (NOT cancelled))) with check (((( SELECT auth.uid() AS uid) = user_id) AND cancelled));

drop policy if exists "own_shipment_create" on public.shipments;
create policy "own_shipment_create" on public.shipments for INSERT to authenticated with check (((( SELECT auth.uid() AS uid) = user_id) AND (NOT cancelled)));

drop policy if exists "shipments_combined_read" on public.shipments;
create policy "shipments_combined_read" on public.shipments for SELECT to authenticated using (((user_id = ( SELECT auth.uid() AS uid)) OR (((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))));

drop policy if exists "star_admin_insert" on public.star_memberships;
create policy "star_admin_insert" on public.star_memberships for INSERT to authenticated with check ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid))))));

drop policy if exists "star_admin_update" on public.star_memberships;
create policy "star_admin_update" on public.star_memberships for UPDATE to authenticated using ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))) with check ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid))))));

drop policy if exists "star_memberships_combined_read" on public.star_memberships;
create policy "star_memberships_combined_read" on public.star_memberships for SELECT to authenticated using (((user_id = ( SELECT auth.uid() AS uid)) OR (((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))));

drop policy if exists "Users can read own star reward balance" on public.star_reward_balances;
create policy "Users can read own star reward balance" on public.star_reward_balances for SELECT to authenticated using ((user_id = ( SELECT auth.uid() AS uid)));

drop policy if exists "Users can read own star reward events" on public.star_reward_events;
create policy "Users can read own star reward events" on public.star_reward_events for SELECT to authenticated using ((user_id = ( SELECT auth.uid() AS uid)));

drop policy if exists "Customers read own payment evidence" on storage.objects;
create policy "Customers read own payment evidence" on storage.objects for SELECT to authenticated using (((bucket_id = 'payment-issue-evidence'::text) AND ((storage.foldername(name))[1] = (auth.uid())::text)));

drop policy if exists "Customers upload own payment evidence" on storage.objects;
create policy "Customers upload own payment evidence" on storage.objects for INSERT to authenticated with check (((bucket_id = 'payment-issue-evidence'::text) AND ((storage.foldername(name))[1] = (auth.uid())::text) AND (EXISTS ( SELECT 1 FROM shipments s WHERE (((s.id)::text = (storage.foldername(objects.name))[2]) AND (s.user_id = auth.uid()))))));

drop policy if exists "garment_read_admin" on storage.objects;
create policy "garment_read_admin" on storage.objects for SELECT to authenticated using (((bucket_id = 'garment-photos'::text) AND (( SELECT (auth.jwt() ->> 'aal'::text)) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins a WHERE (a.user_id = ( SELECT auth.uid() AS uid)))) AND (EXISTS ( SELECT 1 FROM shipment_photos p WHERE ((p.object_path = objects.name) AND (p.deleted_at IS NULL))))));

drop policy if exists "garment_read_own" on storage.objects;
create policy "garment_read_own" on storage.objects for SELECT to authenticated using (((bucket_id = 'garment-photos'::text) AND ((storage.foldername(name))[1] = (( SELECT auth.uid() AS uid))::text)));

drop policy if exists "garment_upload_own" on storage.objects;
create policy "garment_upload_own" on storage.objects for INSERT to authenticated with check (((bucket_id = 'garment-photos'::text) AND ((storage.foldername(name))[1] = (( SELECT auth.uid() AS uid))::text) AND (name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}/[a-z][a-z0-9_-]{0,63}/[0-9a-f-]{36}[.]jpg$'::text)));

drop policy if exists "receipt_admin_read" on storage.objects;
create policy "receipt_admin_read" on storage.objects for SELECT to authenticated using (((bucket_id = 'payment-receipts'::text) AND (( SELECT (auth.jwt() ->> 'aal'::text)) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid))))));

drop policy if exists "receipt_admin_upload" on storage.objects;
create policy "receipt_admin_upload" on storage.objects for INSERT to authenticated with check (((bucket_id = 'payment-receipts'::text) AND (( SELECT (auth.jwt() ->> 'aal'::text)) = 'aal2'::text) AND (EXISTS ( SELECT 1 FROM business_admins WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))) AND (name ~ '^[0-9a-f-]{36}/receipt$'::text) AND (EXISTS ( SELECT 1 FROM shipment_operations o WHERE (((o.shipment_id)::text = split_part(objects.name, '/'::text, 1)) AND (o.payment_status = 'paid'::text))))));

drop policy if exists "receipt_customer_read" on storage.objects;
create policy "receipt_customer_read" on storage.objects for SELECT to authenticated using (((bucket_id = 'payment-receipts'::text) AND (EXISTS ( SELECT 1 FROM (shipments s JOIN shipment_operations o ON ((o.shipment_id = s.id))) WHERE (((s.id)::text = split_part(objects.name, '/'::text, 1)) AND (s.user_id = ( SELECT auth.uid() AS uid)) AND (o.payment_status = 'paid'::text))))));
