#!/usr/bin/env python3
"""Validate the concrete PT602 V3 001..014 closure ledger and V2 crosswalk."""

from __future__ import annotations

import argparse
import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
LEDGER = ROOT / "Data/pt602-v3-task-ledger.json"
V2_LEDGER = ROOT / "Data/pt602-v2-task-ledger.json"


def fail(message: str) -> int:
    print(f"FAIL [PT602_V3_LEDGER] {message}")
    return 1


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--ledger", default=str(LEDGER))
    args = parser.parse_args()
    try:
        ledger = json.loads(Path(args.ledger).read_text(encoding="utf-8"))
        v2_ledger = json.loads(V2_LEDGER.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        return fail(f"ledger unreadable: {error}")

    if ledger.get("schema") != "PT602-V3-Debug-Final-Task-Ledger/1":
        return fail("unexpected V3 ledger schema")
    if ledger.get("plan") != "PT602-V3-001..014" or ledger.get("version") != "6.0.2":
        return fail("V3 ledger has the wrong plan or version")

    tasks = ledger.get("tasks")
    expected_ids = [f"PT602-V3-{index:03d}" for index in range(1, 15)]
    if not isinstance(tasks, list) or [task.get("id") for task in tasks] != expected_ids:
        return fail("task ids are not exactly PT602-V3-001..014")

    priority_counts = {}
    for task in tasks:
        priority = task.get("priority")
        priority_counts[priority] = priority_counts.get(priority, 0) + 1
    if priority_counts != {"P0": 11, "P1": 3}:
        return fail("task priorities must be exactly P0=11 and P1=3")

    allowed_code = {"DONE", "NO_CHANGE_VERIFIED", "BLOCKED"}
    allowed_static = {"PASS", "FAIL", "BLOCKED_ENV"}
    allowed_unit = {"PASS", "FAIL", "NOT_RUN"}
    allowed_external = {"PENDING_JAX", "PASS", "FAIL"}
    errors: list[str] = []
    for task in tasks:
        task_id = task["id"]
        for key, values in (
            ("codeStatus", allowed_code),
            ("staticStatus", allowed_static),
            ("unitStatus", allowed_unit),
            ("consumerStatus", allowed_external),
            ("archiveStatus", allowed_external),
            ("runtimeStatus", allowed_external),
            ("deviceStatus", allowed_external),
            ("performanceStatus", allowed_external),
        ):
            if task.get(key) not in values:
                errors.append(f"{task_id}: invalid {key}")
        if task.get("codeStatus") == "DONE" and task.get("staticStatus") != "PASS":
            errors.append(f"{task_id}: DONE requires static PASS")
        if task.get("priority") == "P0" and task.get("codeStatus") == "BLOCKED":
            errors.append(f"{task_id}: P0 task remains blocked")
        evidence = task.get("evidencePaths")
        if not isinstance(evidence, list) or not evidence:
            errors.append(f"{task_id}: missing evidence paths")
        else:
            for relative in evidence:
                if not isinstance(relative, str) or not (ROOT / relative).exists():
                    errors.append(f"{task_id}: missing evidence path {relative}")

    if v2_ledger.get("schema") != "PT602-V2-Debug-Task-Ledger/1":
        errors.append("historical V2 ledger schema changed")
    v2_ids = [task.get("id") for task in v2_ledger.get("tasks", [])]
    if v2_ids != [f"PT602-V2-{index:03d}" for index in range(1, 28)]:
        errors.append("historical V2 ledger must remain exactly PT602-V2-001..027")

    closure = ledger.get("v2Closure")
    expected_closure = [f"PT602-V2-{index:03d}" for index in range(1, 33)]
    if not isinstance(closure, list) or [item.get("id") for item in closure] != expected_closure:
        errors.append("V2 closure must contain exactly PT602-V2-001..032")
    else:
        valid_current_ids = set(expected_ids)
        for item in closure:
            if item.get("currentTaskId") not in valid_current_ids:
                errors.append(f"{item.get('id')}: invalid currentTaskId")
            suffix = item.get("id", "").rsplit("-", 1)[-1]
            if suffix.isdigit() and int(suffix) <= 27:
                if item.get("disposition") != "CLOSED_BY_V2_LEDGER":
                    errors.append(f"{item.get('id')}: historical V2 task has wrong disposition")
            elif item.get("disposition") != "CARRIED_FORWARD_TO_V3":
                errors.append(f"{item.get('id')}: carry-forward task has wrong disposition")

    for relative, expected_count in (
        ("PooToolsSource/Inspector/Resources/Inspector.xcstrings", 35),
        ("PooToolsSource/PToolsLocalization/Resources/Localizable.xcstrings", 291),
    ):
        try:
            catalog = json.loads((ROOT / relative).read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as error:
            errors.append(f"{relative}: invalid catalog ({error})")
            continue
        strings = catalog.get("strings")
        if not isinstance(strings, dict) or len(strings) != expected_count:
            errors.append(f"{relative}: expected {expected_count} stable keys")
        if "extractionState" in json.dumps(catalog, ensure_ascii=False):
            errors.append(f"{relative}: generated extractionState drift remains")
        if relative.endswith("Localizable.xcstrings"):
            found = strings.get("Found %d results", {})
            localizations = found.get("localizations", {})
            if any("stringUnit" not in value for value in localizations.values()):
                errors.append(f"{relative}: plural structure drift remains for Found %d results")

    if errors:
        return fail("; ".join(errors))

    pending = sum(
        any(task.get(key) == "PENDING_JAX" for key in (
            "consumerStatus", "archiveStatus", "runtimeStatus", "deviceStatus", "performanceStatus"
        ))
        for task in tasks
    )
    print(f"PASS [PT602_V3_LEDGER] tasks=14 v2_closure=32 code=pass static=pass pending_external_rows={pending}")
    print("PENDING_JAX [PT602_V3_LEDGER] consumer/Archive/runtime/device/performance evidence")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
