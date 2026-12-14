#!/usr/bin/env python3
"""Compare a local Supabase database with the captured application schema."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("container", help="Name of the local Supabase database container")
    parser.add_argument("--assert-empty", action="store_true",
                        help="Require empty application tables, Auth users and Storage objects")
    args = parser.parse_args()

    here = Path(__file__).resolve().parent
    catalog = (here / "catalog.sql").read_text().strip().removesuffix(";")
    expected = json.loads((here / "production-fingerprints.json").read_text())
    docker_env = {key: value for key, value in os.environ.items()
                  if key not in {"DOCKER_HOST", "DOCKER_CONTEXT", "DOCKER_TLS",
                                 "DOCKER_TLS_VERIFY", "DOCKER_CERT_PATH"}}
    docker = ["docker", "--host=unix:///var/run/docker.sock", "exec", "-i", args.container,
              "psql", "-U", "postgres", "-d", "postgres", "-XqAt", "-v", "ON_ERROR_STOP=1"]

    def query(sql):
        return subprocess.run(docker, env=docker_env, input=sql, text=True,
                              stdout=subprocess.PIPE, check=True).stdout.strip()

    observed = json.loads(query(f"""
        BEGIN READ ONLY;
        SET LOCAL search_path = public, extensions;
        SELECT json_agg(f ORDER BY section)
        FROM (
          SELECT section, count(*) AS entries,
            md5(string_agg(jsonb_build_array(identity, definition)::text, E'\\n'
                           ORDER BY identity COLLATE "C")) AS md5
          FROM ({catalog}) AS objects GROUP BY section
        ) AS f;
        COMMIT;
    """))
    by_section = {row["section"]: row for row in observed}
    expected_sections = {row["section"]: row for row in expected["sections"]}
    differences = 0
    for section in sorted(by_section.keys() | expected_sections.keys()):
        expected_row = expected_sections.get(section)
        actual_row = by_section.get(section)
        if expected_row == actual_row:
            print(f"OK {section} ({actual_row['entries']})")
        else:
            print(f"MISMATCH {section}: expected {expected_row}, observed {actual_row}", file=sys.stderr)
            differences += 1

    if args.assert_empty:
        remaining = query("""
            BEGIN READ ONLY;
            SELECT format(
              'SELECT %L WHERE EXISTS (SELECT 1 FROM %I.%I LIMIT 1);',
              n.nspname || '.' || c.relname, n.nspname, c.relname
            )
            FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
            WHERE c.relkind IN ('r', 'p') AND (
              (n.nspname IN ('public', 'private') AND NOT EXISTS (
                SELECT 1 FROM pg_depend d
                WHERE d.classid='pg_class'::regclass AND d.objid=c.oid AND d.deptype='e'
              )) OR (n.nspname='auth' AND c.relname='users')
                 OR (n.nspname='storage' AND c.relname='objects')
            )
            \\gexec
            COMMIT;
        """)
        if remaining:
            print(f"DATA FOUND in: {remaining}", file=sys.stderr)
            differences += 1
        else:
            print("OK no application rows, Auth users or Storage objects")

    return int(differences != 0)


if __name__ == "__main__":
    sys.exit(main())
