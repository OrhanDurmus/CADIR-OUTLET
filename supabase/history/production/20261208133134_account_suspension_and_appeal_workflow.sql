create table public.account_suspensions (
 user_id uuid primary key references auth.users(id) on delete cascade,
 active boolean not null default true,
 reason text not null default 'Ardışık iki reddedilen gönderi',
 suspended_at timestamptz not null default now(),
 lifted_at timestamptz,
 lifted_by uuid references auth.users(id)
);
create table public.account_suspension_requests (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 message text not null check(char_length(trim(message)) between 10 and 1500),
 status text not null default 'submitted' check(status in ('submitted','under_review','approved','rejected')),
 admin_note text,
 created_at timestamptz not null default now(),
 reviewed_at timestamptz,
 reviewed_by uuid references auth.users(id)
);
create unique index one_pending_suspension_request_per_user on public.account_suspension_requests(user_id) where status in ('submitted','under_review');
alter table public.account_suspensions enable row level security;
alter table public.account_suspension_requests enable row level security;
grant select on public.account_suspensions to authenticated;
grant select,insert on public.account_suspension_requests to authenticated;
grant select,update on public.account_suspension_requests to authenticated;
create policy "Customers read own suspension" on public.account_suspensions for select to authenticated using(user_id=(select auth.uid()));
create policy "AAL2 admins read suspensions" on public.account_suspensions for select to authenticated using((select auth.jwt()->>'aal')='aal2' and exists(select 1 from public.business_admins a where a.user_id=(select auth.uid())));
create policy "Customers read own suspension requests" on public.account_suspension_requests for select to authenticated using(user_id=(select auth.uid()));
create policy "Customers request own suspension review" on public.account_suspension_requests for insert to authenticated with check(user_id=(select auth.uid()) and exists(select 1 from public.account_suspensions s where s.user_id=(select auth.uid()) and s.active));
create policy "AAL2 admins read suspension requests" on public.account_suspension_requests for select to authenticated using((select auth.jwt()->>'aal')='aal2' and exists(select 1 from public.business_admins a where a.user_id=(select auth.uid())));
create policy "AAL2 admins update suspension requests" on public.account_suspension_requests for update to authenticated using((select auth.jwt()->>'aal')='aal2' and exists(select 1 from public.business_admins a where a.user_id=(select auth.uid()))) with check((select auth.jwt()->>'aal')='aal2' and exists(select 1 from public.business_admins a where a.user_id=(select auth.uid())));
create or replace function public.apply_two_failed_shipments_suspension()
returns trigger language plpgsql security definer set search_path='' as $$
declare v_user uuid; v_failed integer;
begin
 if new.stage<>'rejected' or (tg_op='UPDATE' and old.stage='rejected') then return new; end if;
 select s.user_id into v_user from public.shipments s where s.id=new.shipment_id and not s.cancelled;
 if v_user is null then return new; end if;
 select count(*) into v_failed from (
  select so.stage from public.shipment_operations so join public.shipments sh on sh.id=so.shipment_id
  where sh.user_id=v_user and not sh.cancelled and so.stage in ('rejected','completed')
  order by sh.created_at desc,sh.id desc limit 2
 ) recent where stage='rejected';
 if v_failed=2 then
  insert into public.account_suspensions(user_id,active,reason,suspended_at,lifted_at,lifted_by)
  values(v_user,true,'Ardışık iki reddedilen gönderi',now(),null,null)
  on conflict(user_id) do update set active=true,reason=excluded.reason,suspended_at=excluded.suspended_at,lifted_at=null,lifted_by=null;
 end if;
 return new;
end $$;
drop trigger if exists suspend_after_two_failed_shipments on public.shipment_operations;
create trigger suspend_after_two_failed_shipments after insert or update of stage on public.shipment_operations for each row execute function public.apply_two_failed_shipments_suspension();
create or replace function public.submit_catalog_shipment(p_address uuid,p_payment text,p_items jsonb)
returns uuid language plpgsql security definer set search_path='' as $function$
declare uid uuid:=auth.uid(); sid uuid; r record; c public.clothing_categories%rowtype; extra_total numeric:=0; extra_kg numeric:=0; w numeric:=0; m numeric:=0; ch numeric:=0; mx numeric:=0;
begin
 if uid is null then raise exception 'Giriş gerekli';end if;
 if exists(select 1 from public.account_suspensions s where s.user_id=uid and s.active) then raise exception 'Hesabınız iki ardışık reddedilen gönderi nedeniyle askıya alınmıştır. Askıdan kaldırma talebi gönderebilirsiniz.';end if;
 if jsonb_typeof(p_items) is distinct from 'object' or p_items='{}'::jsonb then raise exception 'Kategori seçin';end if;
 if p_address is not null and not exists(select 1 from public.addresses where id=p_address and user_id=uid) then raise exception 'Adres geçersiz';end if;
 for r in select key,value from jsonb_each_text(p_items) loop
  select * into c from public.clothing_categories where code=r.key and enabled for share;
  if not found or r.value::numeric<=0 or r.value::numeric>999999 or round(r.value::numeric,2)<>r.value::numeric then raise exception 'Kategori veya ağırlık geçersiz';end if;
  case r.key when 'women' then w:=r.value::numeric; when 'men' then m:=r.value::numeric; when 'children' then ch:=r.value::numeric; when 'mixed' then mx:=r.value::numeric; else extra_kg:=extra_kg+r.value::numeric;extra_total:=extra_total+r.value::numeric*c.unit_price;end case;
 end loop;
 insert into public.shipments(user_id,address_id,payment_method,women_kg,men_kg,children_kg,mixed_kg,extra_items_total,extra_items_kg) values(uid,p_address,p_payment,w,m,ch,mx,extra_total,extra_kg) returning id into sid;
 insert into public.shipment_items(shipment_id,category_code,category_label,weight_kg,unit_price) select sid,cat.code,cat.label,j.value::numeric,cat.unit_price from jsonb_each_text(p_items) j join public.clothing_categories cat on cat.code=j.key where cat.code not in ('women','men','children','mixed');
 return sid;
end $function$;
create or replace function public.review_account_suspension_request(p_request uuid,p_decision text,p_note text default null)
returns void language plpgsql security definer set search_path='' as $$
declare v_user uuid;
begin
 if auth.uid() is null or coalesce(auth.jwt()->>'aal','')<>'aal2' or not exists(select 1 from public.business_admins a where a.user_id=auth.uid()) then raise exception 'AAL2 yönetici yetkisi gerekli'; end if;
 if p_decision not in ('under_review','approved','rejected') then raise exception 'Geçersiz karar'; end if;
 select user_id into v_user from public.account_suspension_requests where id=p_request and status in ('submitted','under_review') for update;
 if v_user is null then raise exception 'Bekleyen talep bulunamadı'; end if;
 update public.account_suspension_requests set status=p_decision,admin_note=nullif(left(trim(coalesce(p_note,'')),1500),''),reviewed_at=case when p_decision in ('approved','rejected') then now() else null end,reviewed_by=auth.uid() where id=p_request;
 if p_decision='approved' then update public.account_suspensions set active=false,lifted_at=now(),lifted_by=auth.uid() where user_id=v_user; end if;
end $$;
revoke all on function public.review_account_suspension_request(uuid,text,text) from public,anon;
grant execute on function public.review_account_suspension_request(uuid,text,text) to authenticated;
