#!/usr/bin/env python3
"""Write the reviewed forward and reverse SQL bundles. Never connects to a database."""
import argparse
import hashlib
import json
from pathlib import Path
import re

SUPABASE = Path(__file__).resolve().parents[1]
TARGET = (
    "20261214115825_require_live_sessions_and_deduplicate_payment_audits.sql",
    "20261214122005_authorize_finance_realtime_notifications.sql",
    "20261215002847_protect_support_contact.sql",
)


def literal(value):
    return "'" + value.replace("'", "''") + "'"


def guard(versions, installed):
    fingerprint = hashlib.md5(",".join(sorted(versions)).encode(), usedforsecurity=False).hexdigest()
    hook = 'public.cadir_require_active_api_session' if installed else None
    expected_hook = literal(hook) if hook else 'NULL'
    return f"""DO $release_guard$
DECLARE
  actual_count bigint;
  actual_fingerprint text;
  configured_hook text;
BEGIN
  IF pg_catalog.to_regclass('supabase_migrations.schema_migrations') IS NULL
      OR pg_catalog.to_regclass('public.business_finance_entries') IS NULL
      OR pg_catalog.to_regclass('realtime.messages') IS NULL
      OR pg_catalog.to_regprocedure('realtime.send(jsonb,text,text,boolean)') IS NULL THEN
    RAISE EXCEPTION 'CADIR release prerequisites are missing';
  END IF;

  SELECT count(*), md5(string_agg(version, ',' ORDER BY version))
  INTO actual_count, actual_fingerprint
  FROM supabase_migrations.schema_migrations;
  IF actual_count <> {len(versions)} OR actual_fingerprint IS DISTINCT FROM '{fingerprint}' THEN
    RAISE EXCEPTION 'CADIR release migration history does not match the reviewed snapshot';
  END IF;

  SELECT max(substring(value FROM length('pgrst.db_pre_request=') + 1))
  INTO configured_hook
  FROM pg_db_role_setting s
  JOIN pg_roles r ON r.oid=s.setrole
  CROSS JOIN LATERAL unnest(s.setconfig) AS value
  WHERE r.rolname='authenticator' AND value LIKE 'pgrst.db_pre_request=%';
  IF configured_hook IS DISTINCT FROM {expected_hook} THEN
    RAISE EXCEPTION 'CADIR release PostgREST hook does not match the reviewed state';
  END IF;
END
$release_guard$;
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    out = parser.parse_args().output
    archive = json.loads((SUPABASE / "history" / "reconciliation.json").read_text())
    original = sorted(row['version'] for row in archive['production'])
    current = [*original, *(name.split('_', 1)[0] for name in TARGET)]
    release = []
    for name in TARGET:
        sql = (SUPABASE / "migrations" / name).read_text()
        version, title = name.removesuffix('.sql').split('_', 1)
        release.append(sql + "\nINSERT INTO supabase_migrations.schema_migrations (version, name, statements) VALUES ("
                       + ", ".join((literal(version), literal(title), f"ARRAY[{literal(sql)}]")) + ");\n")
    baseline = next((SUPABASE / "migrations").glob("*_recover_production_application_schema.sql")).read_text()
    original_audit = re.search(
        r'CREATE OR REPLACE FUNCTION public\.audit_shipment_operation\(\).*?\$function\$;',
        baseline, flags=re.S
    ).group()
    rollback = [
        "DROP TRIGGER cadir_guard_support_contact ON public.app_content;",
        "DROP FUNCTION private.cadir_guard_support_contact();",
        "DROP TRIGGER cadir_finance_shipment_changes ON public.shipment_operations;",
        "DROP TRIGGER cadir_finance_entry_changes ON public.business_finance_entries;",
        'DROP POLICY "Active AAL2 administrator receives finance notifications" ON realtime.messages;',
        "DROP FUNCTION private.cadir_notify_finance_changed();",
        "ALTER ROLE authenticator RESET pgrst.db_pre_request;",
        'DROP POLICY "Active session required for CADIR Storage objects" ON storage.objects;',
        "DROP FUNCTION public.cadir_require_active_api_session();",
        "DROP FUNCTION private.cadir_has_active_session();",
        original_audit,
        "DELETE FROM supabase_migrations.schema_migrations WHERE version IN ("
        + ', '.join(map(literal, current[-len(TARGET):])) + ");",
        "NOTIFY pgrst, 'reload config';",
    ]
    out.mkdir(parents=True, exist_ok=True)
    lock = "BEGIN;\nSET LOCAL standard_conforming_strings = on;\nSELECT pg_advisory_xact_lock(6234072653111325);\n"
    (out / "upgrade.sql").write_text(lock + guard(original, False) + "\n".join(release) + "\nCOMMIT;\n")
    (out / "rollback.sql").write_text(lock + guard(current, True) + "\n".join(rollback) + "\nCOMMIT;\n")
    print("Generated upgrade.sql and rollback.sql")


if __name__ == '__main__':
    main()
