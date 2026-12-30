#!/usr/bin/env python3
"""Validate the PT602 V4 eight-item Debug closure ledger.

The validator is intentionally source-only.  Apple SDK, consumer, Archive,
runtime, device and performance evidence remain external to the repository
gate and are kept as explicit PENDING_JAX fields in the ledger.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path

from validate_pt602_v3_phase import debug_catalog_errors


ROOT = Path(__file__).resolve().parents[2]
LEDGER = ROOT / "Data/pt602-v4-task-ledger.json"


def fail(message: str) -> int:
    print(f"FAIL [PT602_V4_LEDGER] {message}")
    return 1


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--ledger", default=str(LEDGER))
    parser.add_argument(
        "--require-complete",
        action="store_true",
        help="require all eight code/static rows to be complete",
    )
    args = parser.parse_args()

    try:
        ledger = json.loads(Path(args.ledger).read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        return fail(f"ledger unreadable: {error}")

    errors: list[str] = []
    if ledger.get("schema") != "PT602-V4-Debug-Minimal-Task-Ledger/1":
        errors.append("unexpected V4 ledger schema")
    if ledger.get("plan") != "PT602-V4-001..008" or ledger.get("version") != "6.0.2":
        errors.append("V4 ledger has the wrong plan or version")
    if ledger.get("baseline", {}).get("commit") != "7e9bda3b1e930dbc45a3c0d6fda48568b7162cc6":
        errors.append("V4 baseline commit must remain the frozen V3 candidate")

    tasks = ledger.get("tasks")
    expected_ids = [f"PT602-V4-{index:03d}" for index in range(1, 9)]
    if not isinstance(tasks, list) or [task.get("id") for task in tasks] != expected_ids:
        errors.append("task ids are not exactly PT602-V4-001..008")
        tasks = tasks if isinstance(tasks, list) else []

    priorities = {task.get("priority") for task in tasks}
    if sum(task.get("priority") == "P0" for task in tasks) != 7 or \
            sum(task.get("priority") == "P1" for task in tasks) != 1 or \
            priorities - {"P0", "P1"}:
        errors.append("task priorities must be exactly P0=7 and P1=1")

    allowed_code = {"DONE", "NO_CHANGE_VERIFIED", "IN_PROGRESS", "BLOCKED"}
    allowed_static = {"PASS", "FAIL", "BLOCKED_ENV"}
    allowed_unit = {"PASS", "FAIL", "NOT_RUN"}
    allowed_external = {"PENDING_JAX", "PASS", "FAIL"}
    for task in tasks:
        task_id = task.get("id", "<unknown>")
        if task.get("codeStatus") not in allowed_code:
            errors.append(f"{task_id}: invalid codeStatus")
        if task.get("staticStatus") not in allowed_static:
            errors.append(f"{task_id}: invalid staticStatus")
        if task.get("unitStatus") not in allowed_unit:
            errors.append(f"{task_id}: invalid unitStatus")
        for key in ("consumerStatus", "archiveStatus", "runtimeStatus", "deviceStatus", "performanceStatus"):
            if task.get(key) not in allowed_external:
                errors.append(f"{task_id}: invalid {key}")
        if task.get("codeStatus") == "DONE" and task.get("staticStatus") != "PASS":
            errors.append(f"{task_id}: DONE requires static PASS")
        if args.require_complete and task.get("codeStatus") not in {"DONE", "NO_CHANGE_VERIFIED"}:
            errors.append(f"{task_id}: code is not complete")
        evidence = task.get("evidencePaths")
        if not isinstance(evidence, list) or not evidence:
            errors.append(f"{task_id}: missing evidence paths")
        else:
            for relative in evidence:
                if not isinstance(relative, str) or not (ROOT / relative).exists():
                    errors.append(f"{task_id}: missing evidence path {relative}")

    closure = ledger.get("v3Closure")
    expected_v3_ids = [f"PT602-V3-{index:03d}" for index in range(1, 15)]
    if not isinstance(closure, list) or [item.get("id") for item in closure] != expected_v3_ids:
        errors.append("V3 closure must contain exactly PT602-V3-001..014")
    else:
        valid_current_ids = set(expected_ids)
        for item in closure:
            if item.get("currentTaskId") not in valid_current_ids:
                errors.append(f"{item.get('id')}: invalid currentTaskId")
            if item.get("disposition") != "CARRIED_FORWARD_TO_V4":
                errors.append(f"{item.get('id')}: invalid V4 disposition")

    errors.extend(debug_catalog_errors())

    if errors:
        return fail("; ".join(errors))

    done = sum(task.get("codeStatus") in {"DONE", "NO_CHANGE_VERIFIED"} for task in tasks)
    pending_external = sum(
        any(task.get(key) == "PENDING_JAX" for key in (
            "consumerStatus", "archiveStatus", "runtimeStatus", "deviceStatus", "performanceStatus"
        ))
        for task in tasks
    )
    status = "complete" if done == len(tasks) else f"{done}/8-code-rows"
    print(f"PASS [PT602_V4_LEDGER] tasks=8 code={status} static=pass v3_closure=14 pending_external_rows={pending_external}")
    if pending_external:
        print("PENDING_JAX [PT602_V4_LEDGER] consumer/Archive/runtime/device/performance evidence")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
