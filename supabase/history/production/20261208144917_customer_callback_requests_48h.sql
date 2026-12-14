create table public.callback_requests (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 phone text not null check(char_length(trim(phone)) between 7 and 30),
 note text check(note is null or char_length(note)<=1000),
 status text not null default 'pending' check(status in ('pending','in_progress','completed')),
 admin_note text,
 created_at timestamptz not null default now(),
 due_at timestamptz not null default (now()+interval '48 hours'),
 completed_at timestamptz,
 handled_by uuid references auth.users(id)
);
create index callback_requests_status_due_idx on public.callback_requests(status,due_at);
create index callback_requests_user_created_idx on public.callback_requests(user_id,created_at desc);
alter table public.callback_requests enable row level security;
grant select,insert on public.callback_requests to authenticated;
grant update on public.callback_requests to authenticated;
create policy "Customers read own callback requests" on public.callback_requests for select to authenticated using(user_id=(select auth.uid()));
create policy "Customers create own callback requests" on public.callback_requests for insert to authenticated with check(user_id=(select auth.uid()) and status='pending' and completed_at is null and handled_by is null and due_at between now()+interval '47 hours' and now()+interval '49 hours');
create policy "AAL2 admins read callback requests" on public.callback_requests for select to authenticated using((select auth.jwt()->>'aal')='aal2' and exists(select 1 from public.business_admins a where a.user_id=(select auth.uid())));
create policy "AAL2 admins update callback requests" on public.callback_requests for update to authenticated using((select auth.jwt()->>'aal')='aal2' and exists(select 1 from public.business_admins a where a.user_id=(select auth.uid()))) with check((select auth.jwt()->>'aal')='aal2' and exists(select 1 from public.business_admins a where a.user_id=(select auth.uid())));
create or replace function public.create_callback_request(p_phone text,p_note text default null)
returns uuid language plpgsql security definer set search_path='' as $$
declare v_id uuid;
begin
 if auth.uid() is null then raise exception 'Aranma talebi için giriş yapmalısınız'; end if;
 if length(trim(coalesce(p_phone,'')))<7 or length(trim(p_phone))>30 then raise exception 'Geçerli telefon numarası girin'; end if;
 if length(coalesce(p_note,''))>1000 then raise exception 'Not en fazla 1000 karakter olabilir'; end if;
 if exists(select 1 from public.callback_requests where user_id=auth.uid() and status<>'completed' and created_at>now()-interval '48 hours') then raise exception 'Zaten sonuçlanmamış bir aranma talebiniz var'; end if;
 insert into public.callback_requests(user_id,phone,note) values(auth.uid(),trim(p_phone),nullif(trim(coalesce(p_note,'')),'')) returning id into v_id;
 return v_id;
end $$;
create or replace function public.update_callback_request(p_id uuid,p_status text,p_admin_note text default null)
returns void language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null or coalesce(auth.jwt()->>'aal','')<>'aal2' or not exists(select 1 from public.business_admins a where a.user_id=auth.uid()) then raise exception 'AAL2 yönetici yetkisi gerekli'; end if;
 if p_status not in ('pending','in_progress','completed') then raise exception 'Geçersiz durum'; end if;
 update public.callback_requests set status=p_status,admin_note=nullif(left(trim(coalesce(p_admin_note,'')),1000),''),completed_at=case when p_status='completed' then now() else null end,handled_by=auth.uid() where id=p_id;
 if not found then raise exception 'Aranma talebi bulunamadı'; end if;
end $$;
revoke all on function public.create_callback_request(text,text) from public,anon;
grant execute on function public.create_callback_request(text,text) to authenticated;
revoke all on function public.update_callback_request(uuid,text,text) from public,anon;
grant execute on function public.update_callback_request(uuid,text,text) to authenticated;
