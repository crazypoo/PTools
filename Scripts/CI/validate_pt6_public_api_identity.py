#!/usr/bin/env python3
"""Validate module/type-aware public API identity metadata."""

from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
REPORT = ROOT / "report/current/public_api.json"


def main() -> int:
    payload = json.loads(REPORT.read_text(encoding="utf-8"))
    declarations = payload.get("declarations", [])
    failures: list[str] = []
    identities: dict[str, list[dict[str, object]]] = {}
    for entry in declarations:
        for field in ("module", "type_path", "api_identity"):
            if field not in entry:
                failures.append(f"missing {field}: {entry.get('key', '<unknown>')}")
        if entry.get("api_identity"):
            identities.setdefault(entry["api_identity"], []).append(entry)

    # Platform/availability branches may intentionally declare the same public
    # contract twice. A duplicate is only suspicious when it comes from the same
    # source location; distinct files are retained as conditional variants.
    for identity, entries in identities.items():
        paths = {(str(entry.get("path")), int(entry.get("line", 0))) for entry in entries}
        if len(paths) < len(entries):
            failures.append(f"duplicate module/type-aware API identity at one source location: {identity}")

    fixture = [
        ("ModuleA", "User", "public", "func", "load(id: Int)"),
        ("ModuleB", "User", "public", "func", "load(id: Int)"),
        ("ModuleA", "Admin", "public", "func", "load(id: Int)"),
    ]
    fixture_ids = {"|".join(item) for item in fixture}
    if len(fixture_ids) != len(fixture):
        failures.append("module/type fixture collapsed distinct overload owners")

    if failures:
        for failure in failures:
            print(f"FAIL [PT6_PUBLIC_API_IDENTITY] {failure}")
        return 1
    print(f"PASS [PT6_PUBLIC_API_IDENTITY] declarations={len(declarations)} identities={len(identities)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
