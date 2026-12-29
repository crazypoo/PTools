#!/usr/bin/env python3
"""Final static gate for PT601-V14 Phase C (011..012)."""

from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def fail(message: str) -> int:
    print(f"FAIL [PT601_V14_PHASE_C] {message}", file=sys.stderr)
    return 1


def run(command: list[str]) -> tuple[int, str]:
    result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, check=False)
    return result.returncode, (result.stdout + result.stderr).strip()


def main() -> int:
    try:
        ledger = json.loads((ROOT / "Data/pt601-v14-task-ledger.json").read_text(encoding="utf-8"))
        regression = json.loads((ROOT / "Data/pt601-v14-regression-evidence.json").read_text(encoding="utf-8"))
        version = (ROOT / "VERSION").read_text(encoding="utf-8").strip()
    except (OSError, json.JSONDecodeError) as error:
        return fail(f"final handoff input unreadable: {error}")

    if ledger.get("schema") != "PT601-V14-Task-Ledger/1" or ledger.get("plan") != "PT601-V14-001..012":
        return fail("V14 ledger schema or plan boundary is invalid")
    if version != "6.0.1":
        return fail(f"VERSION changed unexpectedly: {version}")
    if ledger.get("protectedTag") != "4eb621ff583cb9ffb6f12a5a605ef81a31e18888":
        return fail("protected 6.0.0 tag contract changed")
    tasks = ledger.get("tasks", [])
    if [task.get("id") for task in tasks] != [f"PT601-V14-{number:03d}" for number in range(1, 13)]:
        return fail("V14 task IDs are incomplete or out of order")
    if any(task.get("sourceStatus") not in {"CODE_DONE", "NO_CHANGE_VERIFIED"} for task in tasks):
        return fail("a V14 source task is still open")
    if any(task.get("staticStatus") != "PASS" for task in tasks):
        return fail("a V14 static task is not PASS")

    if regression.get("schema") != "PT601-V14-Regression-Evidence/1":
        return fail("regression evidence schema mismatch")
    external = regression.get("externalValidation", {})
    if set(external) != {"consumer", "archive", "runtime", "device"}:
        return fail("regression evidence external keys are incomplete")
    if any(value != "PENDING_JAX" for value in external.values()):
        return fail("regression evidence must not claim external validation")

    for relative in ("Data/pt601-v13-task-ledger.json", "Data/pt601-v12-task-ledger.json"):
        tracked = subprocess.run(
            ["git", "show", f"HEAD:{relative}"],
            cwd=ROOT,
            capture_output=True,
            text=True,
            check=False,
        )
        if tracked.returncode != 0 or tracked.stdout != (ROOT / relative).read_text(encoding="utf-8"):
            return fail(f"historical ledger was modified: {relative}")

    for relative in (
        "Tests/SPMConsumerFixtures/Generated/PToolsInspectorFontRuntime/ImportSmoke.swift",
        "Tests/SPMConsumerFixtures/Generated/PToolsLocalization/ImportSmoke.swift",
        "Tests/PToolsLocalizationTests/PTLocalizationTests.swift",
        "Scripts/CI/validate_pt601_release_gate.py",
        ".github/workflows/release-validation.yml",
    ):
        if not (ROOT / relative).is_file():
            return fail(f"final handoff input is missing: {relative}")

    # The Demo may retain third-party Pods, but PTools itself must not be
    # declared through CocoaPods or compiled twice beside its SwiftPM products.
    podfile = (ROOT / "Podfile").read_text(encoding="utf-8") if (ROOT / "Podfile").is_file() else ""
    if any(line.lstrip().startswith(("pod 'PTools", 'pod "PTools', "pod 'PooTools", 'pod "PooTools'))
           for line in podfile.splitlines() if not line.lstrip().startswith("#")):
        return fail("PTools/PooTools remains declared as a CocoaPods dependency")
    lockfile = (ROOT / "Podfile.lock").read_text(encoding="utf-8") if (ROOT / "Podfile.lock").is_file() else ""
    if any("PTools/" in line or "PooTools/" in line for line in lockfile.splitlines()):
        return fail("Podfile.lock still contains a PTools/PooTools pod entry")
    tracked_removed = run(["git", "ls-files"])[1].splitlines()
    if any("KakaJSON" in path or "SmartCodable" in path for path in tracked_removed):
        return fail("retired KakaJSON/SmartCodable source remains tracked")

    diff_check = subprocess.run(["git", "diff", "--check"], cwd=ROOT, capture_output=True, text=True, check=False)
    if diff_check.returncode:
        return fail("git diff --check failed")

    print("PASS [PT601_V14_PHASE_C] tasks=2 sourceClosed=12 historicalLedgers=immutable ptoolsSPMOnly=true demoPods=allowed external=PENDING_JAX")
    print("NOTE: final consumer, Archive, runtime, device and release-tag decisions remain with Jax")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
