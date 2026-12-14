-- Read-only fingerprint input for application-owned Supabase objects.
-- Execute as the database owner with search_path = public, extensions.
WITH app_relations AS (
  SELECT c.*, n.nspname, format('%I.%I', n.nspname, c.relname) AS label
  FROM pg_catalog.pg_class c
  JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname IN ('public', 'private')
    AND c.relkind IN ('r', 'p', 'v', 'm', 'S', 'f')
    AND NOT EXISTS (
      SELECT 1 FROM pg_catalog.pg_depend d
      WHERE d.classid = 'pg_class'::regclass AND d.objid = c.oid AND d.deptype = 'e'
    )
), app_functions AS (
  SELECT p.*, format('%I.%I(%s)', n.nspname, p.proname,
                     pg_get_function_identity_arguments(p.oid)) AS label
  FROM pg_catalog.pg_proc p
  JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname IN ('public', 'private')
    AND NOT EXISTS (
      SELECT 1 FROM pg_catalog.pg_depend d
      WHERE d.classid = 'pg_proc'::regclass AND d.objid = p.oid AND d.deptype = 'e'
    )
), report AS (
  SELECT 'schemas' AS section, quote_ident(n.nspname) AS identity,
         jsonb_build_object('owner', pg_get_userbyid(n.nspowner), 'acl',
           (SELECT coalesce(jsonb_agg(jsonb_build_array(
                     CASE WHEN x.grantee=0 THEN 'PUBLIC' ELSE pg_get_userbyid(x.grantee) END,
                     x.privilege_type, x.is_grantable, pg_get_userbyid(x.grantor))
                     ORDER BY x.grantee=0, pg_get_userbyid(x.grantee), x.privilege_type), '[]'::jsonb)
            FROM aclexplode(coalesce(n.nspacl, acldefault('n', n.nspowner))) x)) AS definition
  FROM pg_catalog.pg_namespace n WHERE n.nspname IN ('public', 'private')

  UNION ALL
  SELECT 'relations', label, jsonb_build_object(
    'owner', pg_get_userbyid(relowner), 'kind', relkind,
    'rls', relrowsecurity, 'forced_rls', relforcerowsecurity, 'options', reloptions,
    'replica_identity', relreplident, 'persistence', relpersistence)
  FROM app_relations

  UNION ALL
  SELECT 'columns', r.label || '.' || quote_ident(a.attname), jsonb_build_object(
    'relation', r.label, 'name', a.attname,
    'position', row_number() OVER (PARTITION BY r.oid ORDER BY a.attnum),
    'type', format_type(a.atttypid, a.atttypmod), 'not_null', a.attnotnull,
    'identity', a.attidentity, 'generated', a.attgenerated,
    'default', pg_get_expr(ad.adbin, ad.adrelid),
    'collation', CASE WHEN a.attcollation <> ty.typcollation
                 THEN format('%I.%I', cn.nspname, co.collname) END)
  FROM app_relations r
  JOIN pg_catalog.pg_attribute a ON a.attrelid = r.oid AND a.attnum > 0 AND NOT a.attisdropped
  JOIN pg_catalog.pg_type ty ON ty.oid = a.atttypid
  LEFT JOIN pg_catalog.pg_attrdef ad ON ad.adrelid = a.attrelid AND ad.adnum = a.attnum
  LEFT JOIN pg_catalog.pg_collation co ON co.oid = a.attcollation
  LEFT JOIN pg_catalog.pg_namespace cn ON cn.oid = co.collnamespace
  WHERE r.relkind <> 'S'

  UNION ALL
  SELECT 'sequences', r.label, jsonb_build_object(
    'type', format_type(s.seqtypid, NULL), 'start', s.seqstart, 'increment', s.seqincrement,
    'min', s.seqmin, 'max', s.seqmax, 'cache', s.seqcache, 'cycle', s.seqcycle,
    'owned_relation', own.label, 'owned_column', a.attname, 'dependency', d.deptype)
  FROM app_relations r JOIN pg_catalog.pg_sequence s ON s.seqrelid = r.oid
  LEFT JOIN pg_catalog.pg_depend d ON d.classid = 'pg_class'::regclass
    AND d.objid = r.oid AND d.refclassid = 'pg_class'::regclass AND d.deptype IN ('a', 'i')
  LEFT JOIN app_relations own ON own.oid = d.refobjid
  LEFT JOIN pg_catalog.pg_attribute a ON a.attrelid = own.oid AND a.attnum = d.refobjsubid

  UNION ALL
  SELECT 'constraints', r.label || '.' || quote_ident(c.conname),
    jsonb_build_object('relation', r.label, 'name', c.conname, 'type', c.contype,
      'ddl', pg_get_constraintdef(c.oid), 'validated', c.convalidated)
  FROM app_relations r JOIN pg_catalog.pg_constraint c ON c.conrelid = r.oid

  UNION ALL
  SELECT 'indexes', r.label || '.' || quote_ident(c.relname),
    jsonb_build_object('relation', r.label, 'ddl', pg_get_indexdef(i.indexrelid),
                       'replica_identity', i.indisreplident)
  FROM app_relations r JOIN pg_catalog.pg_index i ON i.indrelid = r.oid
  JOIN pg_catalog.pg_class c ON c.oid = i.indexrelid

  UNION ALL
  SELECT 'functions', label, jsonb_build_object('owner', pg_get_userbyid(proowner),
    'security_definer', prosecdef, 'settings', proconfig, 'ddl', replace(pg_get_functiondef(oid), E'\r\n', E'\n'))
  FROM app_functions

  UNION ALL
  SELECT 'triggers', r.label || '.' || quote_ident(t.tgname),
    jsonb_build_object('relation', r.label, 'name', t.tgname,
                       'ddl', pg_get_triggerdef(t.oid), 'enabled', t.tgenabled)
  FROM app_relations r JOIN pg_catalog.pg_trigger t ON t.tgrelid = r.oid
  WHERE NOT t.tgisinternal

  UNION ALL
  SELECT 'policies', format('%I.%I.%I', n.nspname, c.relname, p.polname),
    jsonb_build_object('schema', n.nspname, 'table', c.relname, 'name', p.polname,
      'command', p.polcmd, 'permissive', p.polpermissive, 'using', pg_get_expr(p.polqual,c.oid),
      'check', pg_get_expr(p.polwithcheck,c.oid),
      'roles', (SELECT jsonb_agg(role_name ORDER BY role_name)
        FROM (SELECT CASE WHEN ro=0 THEN 'PUBLIC' ELSE pg_get_userbyid(ro) END AS role_name
        FROM unnest(p.polroles) ro) AS roles))
  FROM pg_catalog.pg_policy p JOIN pg_catalog.pg_class c ON c.oid = p.polrelid
  JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
  WHERE c.oid IN (SELECT oid FROM app_relations)
     OR (n.nspname = 'storage' AND c.relname IN ('objects', 'buckets'))

  UNION ALL
  SELECT 'relation_grants', label || ' ' || coalesce(gr.rolname, 'PUBLIC') || ' ' || x.privilege_type,
    jsonb_build_object('object', label, 'role', coalesce(gr.rolname, 'PUBLIC'),
      'privilege', x.privilege_type, 'grantable', x.is_grantable, 'grantor', pg_get_userbyid(x.grantor))
  FROM app_relations r
  CROSS JOIN LATERAL aclexplode(coalesce(r.relacl, acldefault(
    CASE WHEN r.relkind='S' THEN 's'::"char" ELSE 'r'::"char" END, r.relowner))) x
  LEFT JOIN pg_catalog.pg_roles gr ON gr.oid=x.grantee

  UNION ALL
  SELECT 'column_grants', r.label || '.' || quote_ident(a.attname) || ' ' || coalesce(gr.rolname,'PUBLIC') || ' ' || x.privilege_type,
    jsonb_build_object('relation', r.label, 'column', a.attname, 'role', coalesce(gr.rolname,'PUBLIC'),
      'privilege', x.privilege_type, 'grantable', x.is_grantable, 'grantor', pg_get_userbyid(x.grantor))
  FROM app_relations r JOIN pg_catalog.pg_attribute a ON a.attrelid=r.oid AND a.attnum>0 AND NOT a.attisdropped
  CROSS JOIN LATERAL aclexplode(a.attacl) x LEFT JOIN pg_catalog.pg_roles gr ON gr.oid=x.grantee

  UNION ALL
  SELECT 'function_grants', label || ' ' || coalesce(gr.rolname,'PUBLIC') || ' ' || x.privilege_type,
    jsonb_build_object('object', label, 'role', coalesce(gr.rolname,'PUBLIC'),
      'privilege', x.privilege_type, 'grantable', x.is_grantable, 'grantor', pg_get_userbyid(x.grantor))
  FROM app_functions f
  CROSS JOIN LATERAL aclexplode(coalesce(f.proacl, acldefault('f',f.proowner))) x
  LEFT JOIN pg_catalog.pg_roles gr ON gr.oid=x.grantee

  UNION ALL
  SELECT 'storage_rls', format('%I.%I', n.nspname, c.relname),
    jsonb_build_object('rls', c.relrowsecurity, 'forced_rls', c.relforcerowsecurity)
  FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname='storage' AND c.relname IN ('objects', 'buckets')

  UNION ALL
  SELECT 'platform_application_triggers', format('%I.%I.%I', n.nspname, c.relname, t.tgname),
    jsonb_build_object('ddl', pg_get_triggerdef(t.oid), 'enabled', t.tgenabled)
  FROM pg_catalog.pg_trigger t JOIN pg_catalog.pg_class c ON c.oid=t.tgrelid
  JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname IN ('auth', 'storage') AND NOT t.tgisinternal
    AND t.tgfoid IN (SELECT oid FROM app_functions)

  UNION ALL
  SELECT 'buckets', id, jsonb_build_object('name', name, 'public', public,
    'file_size_limit', file_size_limit, 'allowed_mime_types', to_jsonb(allowed_mime_types))
  FROM storage.buckets
)
SELECT section, identity, definition FROM report
