#!/usr/bin/env python3
"""Check the recovery archive without connecting to a database."""
import hashlib
import json
from pathlib import Path


def main():
    history = Path(__file__).resolve().parent.parent / "history"
    manifest = json.loads((history / "reconciliation.json").read_text())
    expected = {
        "production": {f"{entry['version']}_{entry['name']}.sql": entry["sha256"]
                       for entry in manifest["production"]},
        "repository": {name: entry["sha256"] for name, entry in manifest["repository"].items()},
    }
    for directory, digests in expected.items():
        observed = {path.name: hashlib.sha256(path.read_bytes()).hexdigest()
                    for path in (history / directory).glob("*.sql")}
        if observed != digests:
            mismatches = sorted(name for name in observed.keys() | digests.keys()
                                if observed.get(name) != digests.get(name))
            raise SystemExit(f"Archive mismatch in {directory}: {', '.join(mismatches)}")
        print(f"OK {directory}: {len(digests)} migration digests")


if __name__ == "__main__":
    main()
