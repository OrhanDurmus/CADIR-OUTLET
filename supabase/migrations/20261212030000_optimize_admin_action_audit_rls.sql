drop policy if exists admin_action_audit_read_aal2 on public.admin_action_audit;
create policy admin_action_audit_read_aal2
on public.admin_action_audit
for select
to authenticated
using (
  (select coalesce((select auth.jwt()) ->> 'aal', '') = 'aal2')
  and (select private.is_business_admin_for_rejected_dispositions())
);