-- ============================================================
-- PRODUCTION ŞEMA DENETİMİ — her bloğu AYRI AYRI çalıştır,
-- sonuçları bana yapıştır. Sıra önemli değil.
-- ============================================================

-- BLOK 1: Tüm tablolar + RLS durumu (public, private, storage, auth)
select n.nspname as sema, c.relname as tablo,
       c.relrowsecurity as rls_acik, c.relforcerowsecurity as rls_zorla
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
where c.relkind in ('r','p')
  and n.nspname in ('public','private','storage','auth')
and n.nspname <> 'auth'
order by 1, 2;

-- BLOK 2: public + private tüm kolonlar
select table_schema, table_name, column_name, data_type, is_nullable, column_default
from information_schema.columns
where table_schema in ('public','private')
order by table_schema, table_name, ordinal_position;

-- BLOK 3: Tüm RLS politikaları (public + private + storage.objects)
select schemaname, tablename, policyname, cmd, roles, qual, with_check
from pg_policies
where schemaname in ('public','private','storage')
order by schemaname, tablename, policyname;

-- BLOK 4: public/private fonksiyon envanteri (security definer + yetkiler)
select n.nspname as sema, p.proname as fonksiyon,
       pg_get_function_arguments(p.oid) as argumanlar,
       p.prosecdef as security_definer,
       p.proacl::text as yetkiler
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname in ('public','private')
order by 1, 2;

-- BLOK 5: Storage bucket'ları
select id, name, public, file_size_limit, allowed_mime_types
from storage.buckets;

-- BLOK 6: anon/authenticated'a açık tablo yetkileri (public+private)
select grantee, table_schema, table_name, privilege_type
from information_schema.role_table_grants
where grantee in ('anon','authenticated')
  and table_schema in ('public','private')
order by grantee, table_schema, table_name, privilege_type;

-- BLOK 7: Constraint'ler (FK, unique, check) — public+private
select tc.table_schema, tc.table_name, tc.constraint_name, tc.constraint_type
from information_schema.table_constraints tc
where tc.table_schema in ('public','private')
order by 1, 2, 3;

-- BLOK 8: İndeksler — public+private
select schemaname, tablename, indexname, indexdef
from pg_indexes
where schemaname in ('public','private')
order by schemaname, tablename, indexname;
