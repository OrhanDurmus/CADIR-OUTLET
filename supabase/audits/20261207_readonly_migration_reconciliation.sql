-- CADIR-OUTLET migration reconciliation (READ-ONLY)
-- Run only as a read-only diagnostic. This file contains SELECT statements only.
-- Do not use db push, migration repair, or replay DDL based on a missing history row.
-- Compare every reported object with the corresponding source migration before deciding status.

WITH expected_migrations(version, filename, purpose) AS (
  VALUES
    ('20261206090000', '20261206090000_shipment_rejected_dispositions.sql', 'rejected disposition table/RPC/RLS'),
    ('20261206092500', '20261206092500_add_return_scope.sql', 'return scope column and RPC overload'),
    ('20261206094000', '20261206094000_require_payment_proof_for_paid_shipments.sql', 'payment proof trigger'),
    ('20261206100000', '20261206100000_allow_admin_payment_receipts.sql', 'admin receipt storage policies'),
    ('20261206102000', '20261206102000_business_staff_permissions.sql', 'business staff permissions and RPCs'),
    ('20261206105000', '20261206105000_staff_usernames_and_passwords.sql', 'staff username and admin RPC update'),
    ('20261206110000', '20261206110000_staff_customer_name_only.sql', 'profile restriction and customer-name RPC'),
    ('20261206111000', '20261206111000_fix_staff_permission_update_rpc.sql', 'staff permission RPC correction'),
    ('20261206112000', '20261206112000_staff_without_mfa.sql', 'staff MFA policy and admin AAL2'),
    ('20261206113000', '20261206113000_staff_shipment_controls.sql', 'staff shipment/payment trigger'),
    ('20261206114000', '20261206114000_hide_terminal_shipments_from_staff.sql', 'terminal shipment visibility restrictions'),
    ('20261206120000', '20261206120000_delete_own_account.sql', 'self-service account deletion RPC'),
    ('20261207100000', '20261207100000_require_aal2_for_sensitive_admin_reads.sql', 'AAL2 sensitive SELECT policies (PR only)'),
    ('20261207110000', '20261207110000_enforce_admin_aal2_in_staff_permission_helper.sql', 'admin/staff permission helper AAL2 separation (PR only)')
)
SELECT
  e.version,
  e.filename,
  e.purpose,
  (m.version IS NOT NULL) AS recorded_in_migration_history
FROM expected_migrations e
LEFT JOIN supabase_migrations.schema_migrations m
  ON m.version = e.version
ORDER BY e.version;

-- Object inventory: presence is not proof of semantic equivalence.
WITH expected_objects(object_type, object_name, schema_name) AS (
  VALUES
    ('table', 'shipment_rejected_dispositions', 'public'),
    ('table', 'business_staff', 'public'),
    ('column', 'shipment_rejected_dispositions.return_scope', 'public'),
    ('column', 'business_staff.username', 'public'),
    ('function', 'is_business_admin_for_rejected_dispositions()', 'public'),
    ('function', 'submit_shipment_rejected_disposition(uuid,text)', 'public'),
    ('function', 'submit_shipment_rejected_disposition(uuid,text,text)', 'public'),
    ('function', 'require_payment_proof_for_paid_shipment()', 'public'),
    ('function', 'admin_list_business_staff()', 'public'),
    ('function', 'admin_update_business_staff_permissions(uuid,text[])', 'public'),
    ('function', 'admin_list_customer_names(uuid[],text,integer)', 'public'),
    ('function', 'admin_customer_profile_count()', 'public'),
    ('function', 'has_business_staff_permission(text)', 'public'),
    ('function', 'enforce_staff_shipment_operation_limits()', 'public'),
    ('function', 'staff_can_view_shipment(uuid)', 'public'),
    ('function', 'delete_own_account()', 'public')
),
resolved AS (
  SELECT
    e.*,
    CASE
      WHEN e.object_type = 'table' THEN to_regclass(format('%I.%I', e.schema_name, e.object_name)) IS NOT NULL
      WHEN e.object_type = 'column' THEN EXISTS (
        SELECT 1
        FROM information_schema.columns c
        WHERE c.table_schema = e.schema_name
          AND format('%s.%s', c.table_name, c.column_name) = e.object_name
      )
      WHEN e.object_type = 'function' THEN to_regprocedure(format('%I.%s', e.schema_name, e.object_name)) IS NOT NULL
      ELSE false
    END AS exists_in_live_schema
  FROM expected_objects e
)
SELECT object_type, object_name, schema_name, exists_in_live_schema
FROM resolved
ORDER BY object_type, object_name;

-- Security-sensitive live policy definitions for manual semantic comparison.
SELECT schemaname, tablename, policyname, permissive, roles, cmd, qual, with_check
FROM pg_policies
WHERE (schemaname = 'public' AND tablename IN (
  'business_staff',
  'shipment_rejected_dispositions',
  'profiles',
  'shipments',
  'shipment_operations'
))
   OR (schemaname = 'storage' AND tablename = 'objects'
       AND policyname ILIKE '%receipt%')
ORDER BY schemaname, tablename, policyname;

-- SECURITY DEFINER RPC signatures, grants and source definitions.
SELECT
  p.oid::regprocedure::text AS function_signature,
  p.prosecdef AS security_definer,
  has_function_privilege('authenticated', p.oid, 'EXECUTE') AS authenticated_can_execute,
  has_function_privilege('anon', p.oid, 'EXECUTE') AS anon_can_execute,
  pg_get_functiondef(p.oid) AS live_definition
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
  AND p.prosecdef
  AND p.proname IN (
    'is_business_admin_for_rejected_dispositions',
    'submit_shipment_rejected_disposition',
    'admin_list_business_staff',
    'admin_update_business_staff_permissions',
    'admin_list_customer_names',
    'admin_customer_profile_count',
    'has_business_staff_permission',
    'enforce_staff_shipment_operation_limits',
    'staff_can_view_shipment',
    'delete_own_account'
  )
ORDER BY p.proname, p.oid::regprocedure::text;
