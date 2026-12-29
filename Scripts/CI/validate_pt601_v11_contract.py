#!/usr/bin/env python3
"""Validate the PT601-V11 task, candidate and evidence contract."""

from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
LEDGER = ROOT / "Data/pt601-v11-task-ledger.json"
EXPECTED_IDS = [f"PT601-V11-{number:03d}" for number in range(1, 61)]
PHASES = {"A": range(1, 10), "B": range(10, 24), "C": range(24, 34), "D": range(34, 46), "E": range(46, 55), "F": range(55, 61)}
SOURCE_STATUSES = {"TODO", "IN_PROGRESS", "CODE_DONE", "NO_CHANGE_VERIFIED", "BLOCKED"}
CHECK_STATUSES = {"NOT_RUN", "PASS", "FAIL", "BLOCKED_ENV", "NOT_APPLICABLE", "PENDING_JAX"}


def fail(message: str) -> int:
    print(f"FAIL [PT601_V11_CONTRACT] {message}", file=sys.stderr)
    return 1


def git(*args: str) -> str:
    result = subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True, check=False)
    return result.stdout.strip() if result.returncode == 0 else ""


def main() -> int:
    try:
        ledger = json.loads(LEDGER.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        return fail(f"cannot read ledger: {error}")

    if ledger.get("schema") != "PT601-V11-Task-Ledger/1":
        return fail("unexpected ledger schema")
    if ledger.get("plan") != "PT601-V11-001..060":
        return fail("unexpected ledger plan")
    if (ROOT / "VERSION").read_text(encoding="utf-8").strip() != "6.0.1":
        return fail("VERSION must remain 6.0.1")
    if ledger.get("protectedTag") != "4eb621ff583cb9ffb6f12a5a605ef81a31e18888":
        return fail("protected 6.0.0 tag drifted in V11 ledger")
    if git("rev-parse", "6.0.0^{}") != ledger.get("protectedTag"):
        return fail("protected 6.0.0 tag does not resolve to the ledger value")

    lock = ledger.get("candidateLock")
    if not isinstance(lock, dict):
        return fail("candidateLock is missing")
    if lock.get("sha") != git("rev-parse", "HEAD"):
        return fail("candidate lock SHA is not the current HEAD")
    if lock.get("tree") != git("rev-parse", "HEAD^{tree}"):
        return fail("candidate lock tree is not the current HEAD tree")
    if lock.get("version") != "6.0.1" or lock.get("workingTreeAtLock") != "CLEAN":
        return fail("candidate lock does not protect the clean 6.0.1 baseline")

    tasks = ledger.get("tasks")
    if not isinstance(tasks, list) or [task.get("id") for task in tasks] != EXPECTED_IDS:
        return fail("ledger must contain PT601-V11-001..060 in order")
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
    if not isinstance(history, dict) or history.get("v10Ledger") != "Data/pt601-v10-task-ledger.json":
        return fail("V10 history binding is missing")
    if not (ROOT / "Data/pt601-v10-task-ledger.json").is_file():
        return fail("historical V10 ledger is missing")

    print(
        f"PASS [PT601_V11_CONTRACT] tasks={len(tasks)} version=6.0.1 "
        "protectedTag=true candidateLock=true"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
