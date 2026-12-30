#!/usr/bin/env python3
"""Validate the concrete PT602 V2 001..027 residual task ledger.

This is a source/ledger check only. It deliberately reports consumer, archive,
runtime, device and performance evidence as pending until Jax supplies it.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
LEDGER = ROOT / "Data/pt602-v2-task-ledger.json"
PLAN = "PT602-V2-001..027"


def fail(message: str) -> int:
    print(f"FAIL [PT602_V2_LEDGER] {message}")
    return 1


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--ledger", default=str(LEDGER))
    args = parser.parse_args()
    path = Path(args.ledger)
    try:
        ledger = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        return fail(f"ledger unreadable: {error}")

    if ledger.get("schema") != "PT602-V2-Debug-Task-Ledger/1":
        return fail("unexpected ledger schema")
    tasks = ledger.get("tasks")
    if not isinstance(tasks, list):
        return fail("tasks must be an array")
    expected = [f"PT602-V2-{index:03d}" for index in range(1, 28)]
    actual = [task.get("id") for task in tasks if isinstance(task, dict)]
    if actual != expected:
        return fail(f"task ids are not exactly 001..027: {actual}")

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
        evidence = task.get("evidencePaths")
        if not isinstance(evidence, list) or not evidence:
            errors.append(f"{task_id}: missing evidence paths")
        else:
            for relative in evidence:
                if not isinstance(relative, str) or not (ROOT / relative).exists():
                    errors.append(f"{task_id}: missing evidence path {relative}")
    if errors:
        return fail("; ".join(errors))

    pending = sum(
        task.get("consumerStatus") == "PENDING_JAX"
        or task.get("archiveStatus") == "PENDING_JAX"
        or task.get("runtimeStatus") == "PENDING_JAX"
        or task.get("deviceStatus") == "PENDING_JAX"
        or task.get("performanceStatus") == "PENDING_JAX"
        for task in tasks
    )
    print(f"PASS [PT602_V2_LEDGER] tasks=27 code=pass static=pass pending_external_rows={pending}")
    print("PENDING_JAX [PT602_V2_LEDGER] consumer/Archive/runtime/device/performance evidence")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
