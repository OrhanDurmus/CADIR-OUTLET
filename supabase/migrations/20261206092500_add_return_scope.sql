alter table public.shipment_rejected_dispositions
  add column if not exists return_scope text not null default 'rejected';

do $$
begin
  if not exists (
    select 1
    from pg_constraint
    where conrelid = 'public.shipment_rejected_dispositions'::regclass
      and conname = 'shipment_rejected_dispositions_return_scope_check'
  ) then
    alter table public.shipment_rejected_dispositions
      add constraint shipment_rejected_dispositions_return_scope_check
      check (return_scope in ('rejected', 'all'));
  end if;
end;
$$;

drop function if exists public.submit_shipment_rejected_disposition(uuid, text);

create or replace function public.submit_shipment_rejected_disposition(
  p_shipment_id uuid,
  p_decision text,
  p_scope text
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_user_id uuid := auth.uid();
  v_shipment_user_id uuid;
  v_cancelled boolean;
  v_stage text;
  v_actual_kg numeric;
  v_actual_items jsonb;
  v_requested_kg numeric;
  v_approved_kg numeric;
  v_rejected_kg numeric;
  v_result public.shipment_rejected_dispositions%rowtype;
begin
  if v_user_id is null then
    raise exception 'Giriş yapmanız gerekiyor.';
  end if;
  if p_decision is null or p_decision not in ('return', 'waive') then
    raise exception 'Geçersiz tercih.';
  end if;
  if p_scope is null or p_scope not in ('rejected', 'all') then
    raise exception 'Geçersiz iade kapsamı.';
  end if;
  if p_decision = 'waive' and p_scope <> 'rejected' then
    raise exception 'Feragat yalnızca onaylanmayan ürünler için yapılabilir.';
  end if;

  select s.user_id, s.cancelled, o.stage, o.actual_kg, o.actual_items
    into v_shipment_user_id, v_cancelled, v_stage, v_actual_kg, v_actual_items
    from public.shipments s
    left join public.shipment_operations o on o.shipment_id = s.id
    where s.id = p_shipment_id;

  if not found or v_shipment_user_id <> v_user_id then
    raise exception 'Gönderi bulunamadı.';
  end if;
  if v_cancelled or v_stage not in ('weighed', 'completed') or v_actual_kg is null then
    raise exception 'Gönderi tartım ve kontrolü henüz tamamlanmadı.';
  end if;

  select coalesce(sum(i.weight_kg), 0)
    into v_requested_kg
    from public.shipment_items i
    where i.shipment_id = p_shipment_id;

  if v_actual_items is null then
    v_approved_kg := least(v_requested_kg, v_actual_kg);
  else
    select coalesce(sum(least(i.weight_kg, greatest(coalesce((v_actual_items ->> i.category_code)::numeric, 0), 0))), 0)
      into v_approved_kg
      from public.shipment_items i
      where i.shipment_id = p_shipment_id;
  end if;
  v_rejected_kg := greatest(v_requested_kg - v_approved_kg, 0);
  if v_rejected_kg <= 0 then
    raise exception 'Bu gönderide onaylanmamış ürün bulunmuyor.';
  end if;

  insert into public.shipment_rejected_dispositions (
    shipment_id, user_id, decision, return_scope, approved_kg, rejected_kg
  ) values (
    p_shipment_id, v_user_id, p_decision, p_scope, v_approved_kg, v_rejected_kg
  )
  on conflict (shipment_id) do nothing;

  select *
    into v_result
    from public.shipment_rejected_dispositions
    where shipment_id = p_shipment_id;

  if v_result.user_id <> v_user_id then
    raise exception 'Gönderi bulunamadı.';
  end if;
  if v_result.decision <> p_decision or v_result.return_scope <> p_scope then
    raise exception 'Bu gönderi için daha önce farklı bir tercih kaydedilmiş.';
  end if;

  return to_jsonb(v_result);
end;
$$;

revoke all on function public.submit_shipment_rejected_disposition(uuid, text, text) from public, anon;
grant execute on function public.submit_shipment_rejected_disposition(uuid, text, text) to authenticated;

create or replace function public.submit_shipment_rejected_disposition(
  p_shipment_id uuid,
  p_decision text
)
returns jsonb
language sql
security definer
set search_path = pg_catalog, public
as $$
  select public.submit_shipment_rejected_disposition(p_shipment_id, p_decision, 'rejected');
$$;

revoke all on function public.submit_shipment_rejected_disposition(uuid, text) from public, anon;
grant execute on function public.submit_shipment_rejected_disposition(uuid, text) to authenticated;

notify pgrst, 'reload schema';
