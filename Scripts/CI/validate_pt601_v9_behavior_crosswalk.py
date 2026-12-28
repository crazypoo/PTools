#!/usr/bin/env python3
"""Validate PT601-V9 two-sided Inspector behavior routes.

This is intentionally a static route check.  It proves that a fixture names
real source files and real test methods; it never upgrades NOT_RUN or
PENDING_JAX into an execution/device PASS.
"""

from __future__ import annotations

import json
import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
FIXTURE = ROOT / "Data/pt601-v9-behavior-crosswalk.json"


def fail(message: str) -> None:
    raise SystemExit(f"FAIL [PT601_V9_BEHAVIOR_CROSSWALK] {message}")


def main() -> int:
    try:
        payload = json.loads(FIXTURE.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        fail(f"cannot read fixture: {error}")

    rows = payload.get("behaviorMappings")
    if not isinstance(rows, list):
        fail("behaviorMappings must be an array")

    required = {"sensitive-preview", "stale-revision", "foreground-scene", "budget", "cancellation"}
    actual = {row.get("id") for row in rows if isinstance(row, dict)}
    if actual != required:
        fail(f"expected behavior IDs {sorted(required)}, got {sorted(actual)}")

    for row in rows:
        if not isinstance(row, dict):
            fail("behavior row is not an object")
        row_id = row.get("id", "<missing>")
        for key in ("sourcePaths", "implementationPaths", "testPaths", "testMethods"):
            if not isinstance(row.get(key), list) or not row[key]:
                fail(f"{row_id}: {key} must be non-empty")
        for relative in row["sourcePaths"] + row["testPaths"]:
            if not (ROOT / relative).is_file():
                fail(f"{row_id}: missing path {relative}")

        test_sources = "\n".join(
            (ROOT / relative).read_text(encoding="utf-8", errors="replace")
            for relative in row["testPaths"]
        )
        for method in row["testMethods"]:
            if not re.search(rf"\bfunc\s+{re.escape(method)}\b", test_sources):
                fail(f"{row_id}: missing test method {method}")

        if row.get("executedStatus") == "PASS":
            fail(f"{row_id}: static fixture cannot claim executed PASS")
        if row.get("externalStatus") != "PENDING_JAX":
            fail(f"{row_id}: external status must remain PENDING_JAX")

    print(
        f"PASS [PT601_V9_BEHAVIOR_CROSSWALK] mappings={len(rows)} "
        "routes=source+implementation+test executed=NOT_RUN external=PENDING_JAX"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
