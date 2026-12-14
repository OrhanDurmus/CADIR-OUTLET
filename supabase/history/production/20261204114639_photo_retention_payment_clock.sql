alter table public.shipment_operations add column paid_at timestamptz, add column photo_retention_hold boolean not null default false;
grant update(photo_retention_hold),insert(photo_retention_hold) on public.shipment_operations to authenticated;
create function public.set_shipment_paid_at() returns trigger language plpgsql set search_path='' as $$ begin if tg_op='UPDATE' then new.paid_at:=old.paid_at; else new.paid_at:=null; end if; if new.payment_status='paid' and new.paid_at is null then new.paid_at:=now(); end if; return new; end $$;
revoke execute on function public.set_shipment_paid_at() from public,anon,authenticated;
create trigger a_set_shipment_paid_at before insert or update on public.shipment_operations for each row execute function public.set_shipment_paid_at();