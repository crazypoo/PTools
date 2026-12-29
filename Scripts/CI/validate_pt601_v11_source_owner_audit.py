#!/usr/bin/env python3
"""Validate that the V11 owner audit covers the live Swift source set."""

from __future__ import annotations

import json
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
AUDIT = ROOT / "Data/pt601-v11-source-owner-audit.json"
DISPOSITIONS = {"change", "keep", "migrate", "delete", "test"}


def fail(message: str) -> int:
    print(f"FAIL [PT601_V11_SOURCE_AUDIT] {message}", file=sys.stderr)
    return 1


def main() -> int:
    try:
        payload = json.loads(AUDIT.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        return fail(f"cannot read audit: {error}")
    current = sorted(path.relative_to(ROOT).as_posix() for path in (ROOT / "PooToolsSource").rglob("*.swift") if path.is_file())
    rows = payload.get("rows")
    if payload.get("schema") != "PT601-V11-Source-Owner-Audit/1" or not isinstance(rows, list):
        return fail("invalid audit schema")
    row_paths = [row.get("path") for row in rows]
    if row_paths != current:
        return fail("audit paths do not match the current Git source inventory")
    for row in rows:
        if not row.get("ownerTargets"):
            return fail(f"missing owner target for {row.get('path')}")
        if row.get("disposition") not in DISPOSITIONS:
            return fail(f"invalid disposition for {row.get('path')}")
        if row.get("sourceStatus") != "INVENTORIED_NOT_BEHAVIOR_VERIFIED":
            return fail(f"source status overclaims behavior for {row.get('path')}")
    if payload.get("fileCount") != len(current):
        return fail("fileCount is not dynamic")
    print(f"PASS [PT601_V11_SOURCE_AUDIT] files={len(current)} dispositions=explicit behavior=not-self-attested")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
