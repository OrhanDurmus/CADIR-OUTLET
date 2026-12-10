create or replace function public.admin_update_business_staff_permissions(p_user_id uuid, p_permissions text[])
returns void
language plpgsql
security definer
set search_path to 'pg_catalog', 'public'
as $function$
declare
  v_permissions text[];
  v_allowed_permissions text[] := ARRAY[
    'reports',
    'shipments',
    'customers',
    'memberships',
    'catalog',
    'payments',
    'settings',
    'branding'
  ]::text[];
begin
  if not public.is_business_admin_for_rejected_dispositions()
     or coalesce(auth.jwt() ->> 'aal', '') <> 'aal2' then
    raise exception 'Personel yetkisini yalnızca AAL2 doğrulamalı tam yetkili yönetici değiştirebilir.';
  end if;

  if p_permissions is null
     or cardinality(p_permissions) = 0
     or array_position(p_permissions, null) is not null
     or not p_permissions <@ v_allowed_permissions then
    raise exception 'Geçersiz personel yetkisi seçimi.';
  end if;

  select coalesce(array_agg(distinct permission_name), '{}'::text[])
    into v_permissions
  from unnest(p_permissions) as permissions(permission_name);

  update public.business_staff
  set permissions = v_permissions
  where user_id = p_user_id;

  if not found then
    raise exception 'Personel kaydı bulunamadı.';
  end if;
end;
$function$;