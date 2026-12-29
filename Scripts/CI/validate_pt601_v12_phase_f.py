#!/usr/bin/env python3
"""Validate V11 evidence reuse, owner continuity, consumer coverage, and handoff."""

from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def fail(message: str) -> int:
    print(f"FAIL [PT601_V12_PHASE_F] {message}", file=sys.stderr)
    return 1


def main() -> int:
    ledger = json.loads((ROOT / "Data/pt601-v12-task-ledger.json").read_text(encoding="utf-8"))
    history = json.loads((ROOT / "Data/pt601-v12-history-policy.json").read_text(encoding="utf-8"))
    policy = history.get("activeOwners", {})

    v11 = subprocess.run(
        [sys.executable, str(ROOT / "Scripts/CI/validate_pt601_v11_phase_e_contract.py")],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=False,
    )
    if v11.returncode != 0:
        return fail("V11 phase-E evidence regression failed: " + (v11.stdout + v11.stderr).strip())

    for name, relative in policy.items():
        path = ROOT / relative
        if not path.is_file():
            return fail(f"active owner is missing: {name} -> {relative}")
    if ledger.get("history", {}).get("v11Ledger") != "Data/pt601-v11-task-ledger.json":
        return fail("V11 ledger history binding is missing")
    if "candidateLock" in ledger:
        return fail("V12 handoff reintroduced the retired candidateLock")

    package = (ROOT / "Package.swift").read_text(encoding="utf-8")
    if 'name: "PToolsLocalizationTests"' not in package or 'dependencies: ["PToolsLocalization"]' not in package:
        return fail("independent localization consumer target is missing")
    if not (ROOT / "Tests/PToolsLocalizationTests/PTLocalizationTests.swift").is_file():
        return fail("localization consumer fixture is missing")

    for task in ledger["tasks"]:
        if task["sourceStatus"] not in {"CODE_DONE", "NO_CHANGE_VERIFIED"}:
            return fail(f"source task is not closed: {task['id']}")
        if task["deviceStatus"] != "PENDING_JAX":
            return fail(f"device validation must remain explicitly owned by Jax: {task['id']}")

    report = {
        "schema": "PT601-V12-Phase-F-Report/1",
        "v11PhaseEEvidence": "PASS",
        "activeOwners": policy,
        "consumerFixture": "Tests/PToolsLocalizationTests/PTLocalizationTests.swift",
        "candidateLockReused": False,
        "sourceTasksClosed": len(ledger["tasks"]),
        "deviceValidation": "PENDING_JAX",
    }
    report_path = ROOT / "report/PT601/pt601-v12-phase-f-report.json"
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text(json.dumps(report, ensure_ascii=False, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    print(f"PASS [PT601_V12_PHASE_F] v11Evidence=true owners={len(policy)} consumer=true sourceTasks={len(ledger['tasks'])}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
