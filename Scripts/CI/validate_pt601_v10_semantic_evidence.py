#!/usr/bin/env python3
"""Validate the current V10 Inspector and V9 closure evidence artifacts."""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
OWNER_AUDIT = ROOT / "Data/pt601-v10-inspector-owner-audit.json"
CLOSURE = ROOT / "Data/pt601-v10-v9-closure-evidence.json"
INSPECTOR_ROOT = ROOT / "PooToolsSource/Inspector"


def fail(message: str) -> int:
    print(f"FAIL [PT601_V10_SEMANTIC_EVIDENCE] {message}", file=sys.stderr)
    return 1


def main() -> int:
    try:
        owner = json.loads(OWNER_AUDIT.read_text(encoding="utf-8"))
        closure = json.loads(CLOSURE.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        return fail(f"cannot read evidence: {error}")

    files = sorted(INSPECTOR_ROOT.glob("*.swift"))
    rows = owner.get("rows", [])
    current = owner.get("current", {})
    if owner.get("semanticStatus") != "VERIFIED":
        return fail("Inspector semantic owner audit is not VERIFIED")
    if len(rows) != len(files):
        return fail(f"owner row count {len(rows)} != current Inspector files {len(files)}")
    if any(row.get("semanticStatus") != "VERIFIED" for row in rows):
        return fail("owner audit contains unresolved rows")
    if current.get("currentRetroactiveCount") != 0:
        return fail("current Inspector source still contains retroactive signals")
    if current.get("currentUmbrellaImportCount") != 0:
        return fail("current Inspector source still contains umbrella imports")
    if any("@retroactive" in path.read_text(encoding="utf-8") for path in files):
        return fail("@retroactive residual found in Inspector source")
    if any(re.search(r"^\s*public\s+extension\s+(UI|NS|CALayer|Notification|NumberFormatter|UIImage|UILabel|UIView)", path.read_text(encoding="utf-8"), re.MULTILINE) for path in files):
        return fail("public framework extension residual found in Inspector source")

    closure_rows = closure.get("rows", [])
    if closure.get("v9LedgerUnchanged") is not True or len(closure_rows) != 19:
        return fail("V9 closure evidence must contain all 19 routed rows and preserve the V9 ledger")
    if closure.get("sourceClosedCount") != 19:
        return fail("not all routed V9 rows are source-closed")
    if any(row.get("closureStatus") != "SOURCE_CLOSED_STATIC_PASS" for row in closure_rows):
        return fail("V9 closure evidence contains unresolved rows")

    print(
        f"PASS [PT601_V10_SEMANTIC_EVIDENCE] inspectorFiles={len(files)} "
        "retroactive=0 frameworkPublicExtensions=0 v9ClosureRows=19"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
