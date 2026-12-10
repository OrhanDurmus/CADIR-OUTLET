-- Consolidate equivalent permissive policies while preserving their OR semantics.
-- This reduces repeated policy evaluation without broadening any role's predicates.

drop policy if exists "AAL2 admins read suspension requests" on public.account_suspension_requests;
drop policy if exists "Customers read own suspension requests" on public.account_suspension_requests;
create policy "suspension_requests_combined_read" on public.account_suspension_requests for select to authenticated
using ((((select auth.jwt())->>'aal' = 'aal2') and exists(select 1 from public.business_admins a where a.user_id=(select auth.uid()))) or user_id=(select auth.uid()));

drop policy if exists "AAL2 admins read suspensions" on public.account_suspensions;
drop policy if exists "Customers read own suspension" on public.account_suspensions;
create policy "account_suspensions_combined_read" on public.account_suspensions for select to authenticated
using ((((select auth.jwt())->>'aal' = 'aal2') and exists(select 1 from public.business_admins a where a.user_id=(select auth.uid()))) or user_id=(select auth.uid()));

drop policy if exists "Staff can update app content" on public.app_content;
drop policy if exists content_admin_update on public.app_content;
create policy "app_content_combined_update" on public.app_content for update to authenticated
using ((select public.has_business_staff_permission('branding')) or (((select auth.jwt())->>'aal' = 'aal2') and exists(select 1 from public.business_admins where user_id=(select auth.uid()))))
with check ((select public.has_business_staff_permission('branding')) or (((select auth.jwt())->>'aal' = 'aal2') and exists(select 1 from public.business_admins where user_id=(select auth.uid()))));

drop policy if exists "AAL2 report-authorized staff read app issue reports" on public.app_issue_reports;
drop policy if exists "Customers read own app issue reports" on public.app_issue_reports;
create policy "app_issue_reports_combined_read" on public.app_issue_reports for select to authenticated
using (public.has_business_staff_permission('reports') or user_id=(select auth.uid()));

drop policy if exists "Staff can update business settings" on public.business_settings;
drop policy if exists admin_settings_update on public.business_settings;
create policy "business_settings_combined_update" on public.business_settings for update to authenticated
using ((select public.has_business_staff_permission('settings')) or (((select auth.jwt())->>'aal' = 'aal2') and exists(select 1 from public.business_admins where user_id=(select auth.uid()))))
with check ((select public.has_business_staff_permission('settings')) or (((select auth.jwt())->>'aal' = 'aal2') and exists(select 1 from public.business_admins where user_id=(select auth.uid()))));

drop policy if exists "AAL2 admins read callback requests" on public.callback_requests;
drop policy if exists "Customers read own callback requests" on public.callback_requests;
create policy "callback_requests_combined_read" on public.callback_requests for select to authenticated
using ((((select auth.jwt())->>'aal' = 'aal2') and exists(select 1 from public.business_admins a where a.user_id=(select auth.uid()))) or user_id=(select auth.uid()));

drop policy if exists "Staff can insert clothing categories" on public.clothing_categories;
drop policy if exists category_admin_insert on public.clothing_categories;
create policy "clothing_categories_combined_insert" on public.clothing_categories for insert to authenticated
with check ((select public.has_business_staff_permission('catalog')) or (((select auth.jwt())->>'aal' = 'aal2') and exists(select 1 from public.business_admins where user_id=(select auth.uid()))));

drop policy if exists "Staff can update clothing categories" on public.clothing_categories;
drop policy if exists category_admin_update on public.clothing_categories;
create policy "clothing_categories_combined_update" on public.clothing_categories for update to authenticated
using ((select public.has_business_staff_permission('catalog')) or (((select auth.jwt())->>'aal' = 'aal2') and exists(select 1 from public.business_admins where user_id=(select auth.uid()))))
with check ((select public.has_business_staff_permission('catalog')) or (((select auth.jwt())->>'aal' = 'aal2') and exists(select 1 from public.business_admins where user_id=(select auth.uid()))));

drop policy if exists "Admins read payment issue reports" on public.payment_issue_reports;
drop policy if exists "Customers read own payment issue reports" on public.payment_issue_reports;
create policy "payment_issue_reports_combined_read" on public.payment_issue_reports for select to authenticated
using ((((select auth.jwt())->>'aal' = 'aal2') and (select public.has_business_staff_permission('payments'))) or user_id=(select auth.uid()));

drop policy if exists "Staff can read shipment items" on public.shipment_items;
drop policy if exists shipment_items_combined_read on public.shipment_items;
create policy "shipment_items_unified_read" on public.shipment_items for select to authenticated
using ((public.staff_can_view_shipment(shipment_id) and public.has_business_staff_permission('shipments')) or exists(select 1 from public.shipments s where s.id=shipment_items.shipment_id and s.user_id=(select auth.uid())) or (((select auth.jwt())->>'aal' = 'aal2') and exists(select 1 from public.business_admins where user_id=(select auth.uid()))));

drop policy if exists "Staff can insert shipment operations" on public.shipment_operations;
drop policy if exists operations_admin_insert on public.shipment_operations;
create policy "shipment_operations_combined_insert" on public.shipment_operations for insert to authenticated
with check ((public.has_business_staff_permission('shipments') and public.staff_can_view_shipment(shipment_id)) or (((select auth.jwt())->>'aal' = 'aal2') and exists(select 1 from public.business_admins where user_id=(select auth.uid())) and exists(select 1 from public.shipments s where s.id=shipment_operations.shipment_id and not s.cancelled)));

drop policy if exists "Staff can read shipment operations" on public.shipment_operations;
drop policy if exists shipment_operations_combined_read on public.shipment_operations;
create policy "shipment_operations_unified_read" on public.shipment_operations for select to authenticated
using ((public.staff_can_view_shipment(shipment_id) and (public.has_business_staff_permission('reports') or public.has_business_staff_permission('shipments') or public.has_business_staff_permission('customers'))) or exists(select 1 from public.shipments s where s.id=shipment_operations.shipment_id and s.user_id=(select auth.uid())) or (((select auth.jwt())->>'aal' = 'aal2') and exists(select 1 from public.business_admins where user_id=(select auth.uid()))));

drop policy if exists "Staff can update shipment operations" on public.shipment_operations;
drop policy if exists operations_admin_update on public.shipment_operations;
create policy "shipment_operations_combined_update" on public.shipment_operations for update to authenticated
using ((public.has_business_staff_permission('shipments') and public.staff_can_view_shipment(shipment_id)) or (((select auth.jwt())->>'aal' = 'aal2') and exists(select 1 from public.business_admins where user_id=(select auth.uid()))))
with check ((public.has_business_staff_permission('shipments') and public.staff_can_view_shipment(shipment_id)) or (((select auth.jwt())->>'aal' = 'aal2') and exists(select 1 from public.business_admins where user_id=(select auth.uid())) and exists(select 1 from public.shipments s where s.id=shipment_operations.shipment_id and not s.cancelled)));

drop policy if exists "Staff can read shipment photos" on public.shipment_photos;
drop policy if exists shipment_photos_combined_read on public.shipment_photos;
create policy "shipment_photos_unified_read" on public.shipment_photos for select to authenticated
using ((public.has_business_staff_permission('shipments') and public.staff_can_view_shipment(shipment_id)) or exists(select 1 from public.shipments s where s.id=shipment_photos.shipment_id and s.user_id=(select auth.uid())) or (((select auth.jwt())->>'aal' = 'aal2') and exists(select 1 from public.business_admins where user_id=(select auth.uid()))));

drop policy if exists "Customers and AAL2 admins can read rejected dispositions" on public.shipment_rejected_dispositions;
drop policy if exists "Staff can read rejected dispositions" on public.shipment_rejected_dispositions;
create policy "shipment_rejected_dispositions_combined_read" on public.shipment_rejected_dispositions for select to authenticated
using (user_id=(select auth.uid()) or (coalesce((select auth.jwt())->>'aal','')='aal2' and (select public.is_business_admin_for_rejected_dispositions())) or (select public.has_business_staff_permission('shipments')));

drop policy if exists "Staff can read shipments" on public.shipments;
drop policy if exists shipments_combined_read on public.shipments;
create policy "shipments_unified_read" on public.shipments for select to authenticated
using ((public.staff_can_view_shipment(id) and (public.has_business_staff_permission('reports') or public.has_business_staff_permission('shipments') or public.has_business_staff_permission('customers'))) or user_id=(select auth.uid()) or (((select auth.jwt())->>'aal' = 'aal2') and exists(select 1 from public.business_admins where user_id=(select auth.uid()))));

drop policy if exists "Staff can insert star memberships" on public.star_memberships;
drop policy if exists star_admin_insert on public.star_memberships;
create policy "star_memberships_combined_insert" on public.star_memberships for insert to authenticated
with check ((select public.has_business_staff_permission('memberships')) or (((select auth.jwt())->>'aal' = 'aal2') and exists(select 1 from public.business_admins where user_id=(select auth.uid()))));

drop policy if exists "Staff can read star memberships" on public.star_memberships;
drop policy if exists star_memberships_combined_read on public.star_memberships;
create policy "star_memberships_unified_read" on public.star_memberships for select to authenticated
using ((select public.has_business_staff_permission('reports')) or (select public.has_business_staff_permission('customers')) or (select public.has_business_staff_permission('memberships')) or user_id=(select auth.uid()) or (((select auth.jwt())->>'aal' = 'aal2') and exists(select 1 from public.business_admins where user_id=(select auth.uid()))));

drop policy if exists "Staff can update star memberships" on public.star_memberships;
drop policy if exists star_admin_update on public.star_memberships;
create policy "star_memberships_combined_update" on public.star_memberships for update to authenticated
using ((select public.has_business_staff_permission('memberships')) or (((select auth.jwt())->>'aal' = 'aal2') and exists(select 1 from public.business_admins where user_id=(select auth.uid()))))
with check ((select public.has_business_staff_permission('memberships')) or (((select auth.jwt())->>'aal' = 'aal2') and exists(select 1 from public.business_admins where user_id=(select auth.uid()))));

drop policy if exists "AAL2 memberships staff read star reward balances" on public.star_reward_balances;
drop policy if exists "Users can read own star reward balance" on public.star_reward_balances;
create policy "star_reward_balances_combined_read" on public.star_reward_balances for select to authenticated
using ((select public.has_business_staff_permission('memberships')) or user_id=(select auth.uid()));

drop policy if exists "AAL2 memberships staff read star reward events" on public.star_reward_events;
drop policy if exists "Users can read own star reward events" on public.star_reward_events;
create policy "star_reward_events_combined_read" on public.star_reward_events for select to authenticated
using ((select public.has_business_staff_permission('memberships')) or user_id=(select auth.uid()));

notify pgrst, 'reload schema';
