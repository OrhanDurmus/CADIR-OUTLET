alter table public.shipments add constraint shipment_payment_catalog_fk foreign key(payment_method) references public.payment_methods(code);
alter table public.shipments drop constraint shipments_payment_method_check;
alter table public.payment_methods add constraint payment_code_length check(char_length(code) between 1 and 120);
grant insert(code,label,enabled,sort_order) on public.payment_methods to authenticated;
create policy payment_admin_insert on public.payment_methods for insert to authenticated with check ((select auth.jwt()->>'aal')='aal2' and exists(select 1 from public.business_admins where user_id=(select auth.uid())));
create function public.audit_payment_insert() returns trigger language plpgsql security definer set search_path='' as $$ begin insert into public.settings_audit(actor,old_values,new_values) values(auth.uid(),'{}'::jsonb,to_jsonb(new));return new;end $$;
revoke all on function public.audit_payment_insert() from public,anon,authenticated;
create trigger audit_payment_creation after insert on public.payment_methods for each row execute function public.audit_payment_insert();