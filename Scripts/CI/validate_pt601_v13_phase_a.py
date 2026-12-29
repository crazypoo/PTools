#!/usr/bin/env python3
"""Static contract for PT601-V13 Phase A (001..007)."""

from __future__ import annotations

import json
import re
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
EXPECTED_IDS = [f"PT601-V13-{number:03d}" for number in range(1, 8)]


def fail(message: str) -> int:
    print(f"FAIL [PT601_V13_PHASE_A] {message}", file=sys.stderr)
    return 1


def main() -> int:
    try:
        ledger = json.loads((ROOT / "Data/pt601-v13-task-ledger.json").read_text(encoding="utf-8"))
        package = (ROOT / "Package.swift").read_text(encoding="utf-8")
        fixture = json.loads((ROOT / "Data/pt601-v2-phase-e-fixtures.json").read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        return fail(f"input unreadable: {error}")

    if ledger.get("schema") != "PT601-V13-Task-Ledger/1":
        return fail("V13 ledger schema mismatch")
    if ledger.get("plan") != "PT601-V13-001..025" or ledger.get("version") != "6.0.1":
        return fail("V13 version/plan boundary is invalid")
    tasks = ledger.get("tasks", [])
    if [task.get("id") for task in tasks[:7]] != EXPECTED_IDS:
        return fail("Phase A task IDs are incomplete or out of order")
    if subprocess.run(["git", "rev-parse", "6.0.0^{}"], cwd=ROOT, capture_output=True, text=True).stdout.strip() != ledger.get("protectedTag"):
        return fail("protected 6.0.0 tag does not match the ledger")
    if "PooToolsSource/PToolsDebugRuntime/PTInstruments.swift" not in json.dumps(fixture):
        return fail("Safety fixture still points at the removed Debug/PTInstruments.swift owner")

    inspector = re.search(
        r"\.target\(\s*name:\s*\"PToolsDebugInspectorUI\"(?P<body>.*?)\n\s*\),",
        package,
        re.S,
    )
    if inspector is None:
        return fail("PToolsDebugInspectorUI target is missing")
    body = inspector.group("body")
    for fragment in ('path: "PooToolsSource/Inspector"', 'resources: [.process("Resources")]'):
        if fragment not in body:
            return fail(f"Inspector resource ownership missing {fragment}")
    if 'resources: [.process("Resource"), .process("Inspector/Resources")]' in package:
        return fail("obsolete nested Inspector resource contract remains")

    required_scripts = (
        "Scripts/CI/pt601_v13_provenance.py",
        "Scripts/CI/validate_pt601_v13_release_gate.py",
    )
    for relative in required_scripts:
        if not (ROOT / relative).is_file():
            return fail(f"missing V13 release input {relative}")
    print("PASS [PT601_V13_PHASE_A] tasks=7 candidate=independent resourceGate=manifest-aware safetyOwner=PToolsDebugRuntime")
    print("NOTE: consumer, Archive, runtime and device evidence remain PENDING_JAX")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
