-- Keep the production star reward event read-policy consolidation in migration history.
-- Preserve the original staff-memberships and own-user visibility scopes.

drop policy if exists "star_reward_events_combined_read" on public.star_reward_events;
drop policy if exists "AAL2 memberships staff read star reward events" on public.star_reward_events;
drop policy if exists "Users can read own star reward events" on public.star_reward_events;

create policy "star_reward_events_combined_read"
on public.star_reward_events
for select
to authenticated
using (
  (select public.has_business_staff_permission('memberships'))
  or user_id = (select auth.uid())
);

notify pgrst, 'reload schema';
