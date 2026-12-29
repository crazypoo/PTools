#!/usr/bin/env python3
"""Validate the PT601-V12 ledger and the Phase-A ownership contracts."""

from __future__ import annotations

import json
import re
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
LEDGER = ROOT / "Data/pt601-v12-task-ledger.json"
EXPECTED_IDS = [f"PT601-V12-{number:03d}" for number in range(1, 51)]
PHASES = {
    "A": range(1, 9),
    "B": range(9, 19),
    "C": range(19, 29),
    "D": range(29, 39),
    "E": range(39, 46),
    "F": range(46, 51),
}
SOURCE_STATUSES = {"TODO", "IN_PROGRESS", "CODE_DONE", "NO_CHANGE_VERIFIED", "BLOCKED"}
CHECK_STATUSES = {"NOT_RUN", "PASS", "FAIL", "BLOCKED_ENV", "NOT_APPLICABLE", "PENDING_JAX"}


def fail(message: str) -> int:
    print(f"FAIL [PT601_V12_CONTRACT] {message}", file=sys.stderr)
    return 1


def git(*args: str) -> str:
    result = subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True, check=False)
    return result.stdout.strip() if result.returncode == 0 else ""


def main() -> int:
    try:
        ledger = json.loads(LEDGER.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        return fail(f"cannot read ledger: {error}")

    if ledger.get("schema") != "PT601-V12-Task-Ledger/1":
        return fail("unexpected ledger schema")
    if ledger.get("plan") != "PT601-V12-001..050":
        return fail("unexpected ledger plan")
    if (ROOT / "VERSION").read_text(encoding="utf-8").strip() != "6.0.1":
        return fail("VERSION must remain 6.0.1")
    protected_tag = ledger.get("protectedTag")
    if protected_tag != "4eb621ff583cb9ffb6f12a5a605ef81a31e18888":
        return fail("protected 6.0.0 tag drifted in V12 ledger")
    if git("rev-parse", "6.0.0^{}") != protected_tag:
        return fail("protected 6.0.0 tag does not resolve to the ledger value")

    based_on = ledger.get("basedOn")
    if not isinstance(based_on, dict) or not based_on.get("sha") or not based_on.get("tree"):
        return fail("basedOn historical candidate is missing")
    if "candidateLock" in ledger:
        return fail("V12 must not reuse the V11 candidateLock field")

    tasks = ledger.get("tasks")
    if not isinstance(tasks, list) or [task.get("id") for task in tasks] != EXPECTED_IDS:
        return fail("ledger must contain PT601-V12-001..050 in order")
    for task in tasks:
        task_id = task.get("id")
        number = int(task_id.rsplit("-", 1)[1])
        phase = task.get("phase")
        if not any(number in numbers and phase == name for name, numbers in PHASES.items()):
            return fail(f"invalid phase for {task_id}")
        if task.get("priority") not in {"P0", "P1"}:
            return fail(f"invalid priority for {task_id}")
        if task.get("sourceStatus") not in SOURCE_STATUSES:
            return fail(f"invalid sourceStatus for {task_id}")
        for key in ("staticStatus", "unitStatus", "consumerStatus", "archiveStatus", "deviceStatus"):
            if task.get(key) not in CHECK_STATUSES:
                return fail(f"invalid {key} for {task_id}")
        for key in ("sourceEvidence", "testEvidence", "blockers"):
            if not isinstance(task.get(key), list):
                return fail(f"{task_id} missing list field {key}")

    history = ledger.get("history")
    if not isinstance(history, dict) or history.get("v11Ledger") != "Data/pt601-v11-task-ledger.json":
        return fail("V11 history binding is missing")
    if not (ROOT / "Data/pt601-v11-task-ledger.json").is_file():
        return fail("historical V11 ledger is missing")

    policy = json.loads((ROOT / "Data/pt601-v12-history-policy.json").read_text(encoding="utf-8"))
    if policy.get("activeOwners", {}).get("instruments") != "PooToolsSource/PToolsDebugRuntime/PTInstruments.swift":
        return fail("active Instruments owner drifted")
    if not (ROOT / policy["activeOwners"]["instruments"]).is_file():
        return fail("active Instruments owner file is missing")
    if (ROOT / "PooToolsSource/Debug/PTInstruments.swift").is_file():
        return fail("legacy active Debug/PTInstruments.swift path re-entered")

    growing = (ROOT / "PooToolsSource/Input/PTGrowingText.swift").read_text(encoding="utf-8")
    if "registerForTraitChanges" not in growing:
        return fail("PTGrowingText has no modern trait registration")
    if "traitCollectionDidChange(" in growing:
        return fail("deprecated traitCollectionDidChange re-entered PTGrowingText")

    scheme = (ROOT / "PooTools.xcodeproj/xcshareddata/xcschemes/PooTools-Example.xcscheme").read_text(encoding="utf-8")
    if 'parallelizeBuildables = "NO"' not in scheme:
        return fail("Demo scheme must preserve explicit dependency order")
    if scheme.index("Pods_PooTools_Example.framework") > scheme.index("PooTools_Example.app"):
        return fail("Demo scheme dependency must precede the app")

    for relative in (
        "Data/pt601-v12-toolchain-warning-policy.json",
        "Data/pt601-v12-resource-ownership.json",
        "Data/pt601-v12-user-visible-string-classification.json",
        "Data/pt601-v12-localization-fixtures.json",
        "docs/architecture/LOCALIZATION_ARCHITECTURE.md",
        "docs/PT601/PT601_V12_LOCALIZATION_PLAYGROUND.md",
        "docs/PT601/PT601_V12_IMPLEMENTATION_STATUS.md",
        "Scripts/CI/validate_pt601_v12_phase_e.py",
        "Scripts/CI/validate_pt601_v12_phase_f.py",
        "Tests/PToolsLocalizationTests/PTLocalizationTests.swift",
    ):
        if not (ROOT / relative).is_file():
            return fail(f"Phase-A governance artifact missing: {relative}")

    package = (ROOT / "Package.swift").read_text(encoding="utf-8")
    if 'name: "PToolsLocalizationTests"' not in package:
        return fail("independent PToolsLocalization consumer test target is missing")

    print(f"PASS [PT601_V12_CONTRACT] tasks={len(tasks)} version=6.0.1 protectedTag=true basedOn=true modernTraits=true")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
