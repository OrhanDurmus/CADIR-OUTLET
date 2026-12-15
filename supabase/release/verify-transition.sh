#!/usr/bin/env bash
# Rehearse against a disposable Supabase with a synthetic copy of migration IDs.
set -euo pipefail
repo="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$repo"
workspace="$(mktemp -d)"
out="${RUNNER_TEMP:-/tmp}/cadir-release-sql"
cli=(npx --yes supabase@2.122.1)
mkdir -p "$workspace/supabase/migrations"
sed -e 's/cadir-migration-check/cadir-release-rehearsal/' \
  -e 's/^port = 54322$/port = 59222/' -e 's/^shadow_port = 54320$/shadow_port = 59220/' \
  supabase/config.toml > "$workspace/supabase/config.toml"
cp supabase/migrations/20261214112826_recover_production_application_schema.sql "$workspace/supabase/migrations/"
trap '"${cli[@]}" stop --workdir "$workspace" --no-backup' EXIT
"${cli[@]}" db start --workdir "$workspace"
psql_local=(docker exec -i supabase_db_cadir-release-rehearsal psql -XqAt -v ON_ERROR_STOP=1 -U postgres)
python3 supabase/release/package.py "$out"

if "${psql_local[@]}" < "$workspace/supabase/migrations/20261214112826_recover_production_application_schema.sql" > "$workspace/bootstrap.log" 2>&1; then
  echo 'Bootstrap accepted a nonempty database'
  exit 1
fi
grep -F 'CADIR bootstrap is only for an empty local database' "$workspace/bootstrap.log"
if "${psql_local[@]}" < "$out/upgrade.sql" > "$workspace/drift.log" 2>&1; then
  echo 'Upgrade accepted an unreviewed migration history'
  exit 1
fi
grep -F 'CADIR release migration history does not match the reviewed snapshot' "$workspace/drift.log"
python3 - <<'PY' | "${psql_local[@]}"
from pathlib import Path
import json
history = json.loads(Path('supabase/history/reconciliation.json').read_text())
print("DELETE FROM supabase_migrations.schema_migrations WHERE version='20261214112826';")
for row in history['production']:
    version = row['version']
    assert len(version) == 14 and version.isdecimal()
    print(f"INSERT INTO supabase_migrations.schema_migrations(version) VALUES ('{version}');")
PY
"${psql_local[@]}" < "$out/upgrade.sql"
test "$("${psql_local[@]}" -c "select to_regprocedure('private.cadir_notify_finance_changed()') is not null and to_regprocedure('private.cadir_has_active_session()') is not null and exists (select from pg_trigger where tgrelid='public.app_content'::regclass and tgname='cadir_guard_support_contact' and tgenabled='O') and (select count(*)=117 from supabase_migrations.schema_migrations)")" = t
echo 'PASS reviewed upgrade installs exactly three migrations with the support contact guard'
"${psql_local[@]}" < "$out/rollback.sql"
test "$("${psql_local[@]}" -c "select to_regprocedure('private.cadir_notify_finance_changed()') is null and to_regprocedure('private.cadir_has_active_session()') is null and to_regprocedure('private.cadir_guard_support_contact()') is null and not exists (select from pg_trigger where tgrelid='public.app_content'::regclass and tgname='cadir_guard_support_contact') and (select count(*)=114 from supabase_migrations.schema_migrations)")" = t
python3 supabase/verification/verify.py supabase_db_cadir-release-rehearsal --assert-empty
echo 'PASS rollback restores the reviewed application schema and migration count'
