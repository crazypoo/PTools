#!/usr/bin/env python3
"""Validate the PT601-V1 machine-readable task ledger."""

from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
LEDGER = ROOT / "Data/pt601-v1-status.json"
EXPECTED_PHASE_COUNTS = {"A": 21, "B": 33, "C": 18, "D": 17, "E": 27, "F": 12}
EXPECTED_PRIORITY_COUNTS = {"P0": 49, "P1": 70, "P2": 9}
PROTECTED_TAG_REVISION = "4eb621ff583cb9ffb6f12a5a605ef81a31e18888"


def git(*args: str) -> str:
    result = subprocess.run(
        ["git", *args], cwd=ROOT, capture_output=True, text=True, check=False
    )
    return (result.stdout + result.stderr).strip()


def main() -> int:
    failures: list[str] = []
    if not LEDGER.is_file():
        print(f"FAIL [PT601_V1_STATUS] missing {LEDGER.relative_to(ROOT)}")
        return 1
    try:
        payload = json.loads(LEDGER.read_text(encoding="utf-8"))
    except json.JSONDecodeError as error:
        print(f"FAIL [PT601_V1_STATUS] invalid JSON: {error}")
        return 1

    tasks = payload.get("tasks", [])
    expected_ids = {f"PT601-V1-{index:03d}" for index in range(1, 129)}
    actual_ids = [item.get("id") for item in tasks]
    if len(tasks) != 128:
        failures.append(f"task count is {len(tasks)}, expected 128")
    if len(set(actual_ids)) != len(actual_ids):
        failures.append("task IDs are not unique")
    if set(actual_ids) != expected_ids:
        failures.append("task ID set does not exactly cover PT601-V1-001..128")
    if payload.get("plan") != "PT601-V1-001..128":
        failures.append("ledger plan identifier is incorrect")
    if payload.get("currentVersion") != "6.0.1":
        failures.append(f"ledger currentVersion is {payload.get('currentVersion')!r}")
    if payload.get("targetVersion") != "6.0.1":
        failures.append("ledger targetVersion is not 6.0.1")
    if payload.get("protectedTagRevision") != PROTECTED_TAG_REVISION:
        failures.append("protected 6.0.0 tag revision changed in ledger")
    if git("rev-parse", "6.0.0^{commit}") != PROTECTED_TAG_REVISION:
        failures.append("repository 6.0.0 tag revision changed")

    actual_phase_counts: dict[str, int] = {}
    actual_priority_counts: dict[str, int] = {}
    for item in tasks:
        phase = item.get("phase")
        priority = item.get("priority")
        state = item.get("implementationStatus")
        actual_phase_counts[phase] = actual_phase_counts.get(phase, 0) + 1
        actual_priority_counts[priority] = actual_priority_counts.get(priority, 0) + 1
        if state not in {"CODE_DONE", "NO_CHANGE_VERIFIED", "TODO", "BLOCKED"}:
            failures.append(f"{item.get('id')} has unknown implementationStatus={state!r}")
        if item.get("staticStatus") != "STATIC_PASS":
            failures.append(f"{item.get('id')} is missing STATIC_PASS evidence")
        if item.get("deviceArchivePerformanceStatus") != "PENDING_JAX":
            failures.append(f"{item.get('id')} must remain PENDING_JAX for external validation")
        if item.get("devicePending") is not True:
            failures.append(f"{item.get('id')} is missing devicePending=true")

    if actual_phase_counts != EXPECTED_PHASE_COUNTS:
        failures.append(f"phase counts mismatch: {actual_phase_counts}")
    if actual_priority_counts != EXPECTED_PRIORITY_COUNTS:
        failures.append(f"priority counts mismatch: {actual_priority_counts}")
    if payload.get("counts", {}).get("TODO", 0) != 0 or payload.get("counts", {}).get("BLOCKED", 0) != 0:
        failures.append("ledger contains TODO/BLOCKED summary entries")

    if failures:
        for failure in failures:
            print(f"FAIL [PT601_V1_STATUS] {failure}")
        return 1
    counts = payload["counts"]
    print(
        "PASS [PT601_V1_STATUS] "
        f"tasks={len(tasks)} code_done={counts['CODE_DONE']} "
        f"no_change={counts['NO_CHANGE_VERIFIED']} device=PENDING_JAX"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
