create table public.admin_action_audit (
  id bigint generated always as identity primary key,
  occurred_at timestamptz not null default now(),
  actor uuid,
  source_table text not null,
  record_id text not null,
  action text not null check (action in ('INSERT','UPDATE')),
  changed_fields text[] not null default '{}'::text[]
);

comment on table public.admin_action_audit is 'Append-only metadata audit trail; stores changed field names only, never row values.';

alter table public.admin_action_audit enable row level security;
revoke all on table public.admin_action_audit from anon, public;
revoke insert, update, delete, truncate, references, trigger on table public.admin_action_audit from authenticated;
grant select on table public.admin_action_audit to authenticated;

create policy admin_action_audit_read_aal2 on public.admin_action_audit
for select to authenticated
using (
  coalesce(auth.jwt() ->> 'aal','') = 'aal2'
  and private.is_business_admin_for_rejected_dispositions()
);

create or replace function public.capture_admin_action_audit()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_old jsonb := '{}'::jsonb;
  v_new jsonb := to_jsonb(new);
  v_record_id text;
  v_changed text[];
begin
  if tg_op = 'UPDATE' then
    v_old := to_jsonb(old);
    select coalesce(array_agg(k order by k), '{}'::text[])
      into v_changed
    from jsonb_object_keys(v_new) as keys(k)
    where v_old -> k is distinct from v_new -> k;
  else
    select coalesce(array_agg(k order by k), '{}'::text[])
      into v_changed
    from jsonb_object_keys(v_new) as keys(k);
  end if;

  if tg_table_name = 'business_staff' then
    v_record_id := v_new ->> 'user_id';
  else
    v_record_id := coalesce(v_new ->> 'id', v_new ->> 'user_id', v_new ->> 'shipment_id');
  end if;

  insert into public.admin_action_audit(actor, source_table, record_id, action, changed_fields)
  values (auth.uid(), tg_table_name, coalesce(v_record_id, 'unknown'), tg_op, coalesce(v_changed, '{}'::text[]));
  return new;
end
$function$;

revoke all on function public.capture_admin_action_audit() from public, anon, authenticated;

drop trigger if exists audit_business_staff_admin_changes on public.business_staff;
create trigger audit_business_staff_admin_changes
after update on public.business_staff
for each row execute function public.capture_admin_action_audit();

drop trigger if exists audit_business_finance_entry_changes on public.business_finance_entries;
create trigger audit_business_finance_entry_changes
after insert or update on public.business_finance_entries
for each row execute function public.capture_admin_action_audit();

drop trigger if exists audit_payment_issue_report_changes on public.payment_issue_reports;
create trigger audit_payment_issue_report_changes
after insert or update on public.payment_issue_reports
for each row execute function public.capture_admin_action_audit();

drop trigger if exists audit_callback_request_changes on public.callback_requests;
create trigger audit_callback_request_changes
after insert or update on public.callback_requests
for each row execute function public.capture_admin_action_audit();

drop trigger if exists audit_account_suspension_request_changes on public.account_suspension_requests;
create trigger audit_account_suspension_request_changes
after update on public.account_suspension_requests
for each row execute function public.capture_admin_action_audit();
