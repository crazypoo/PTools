#!/usr/bin/env python3
"""Static contract for the PT601-V10 task ledger and release governance."""

from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LEDGER = ROOT / "Data/pt601-v10-task-ledger.json"
GOVERNANCE = ROOT / "Data/pt601-v10-release-governance.json"
ROUTING = ROOT / "Data/pt601-v10-v9-continuation-routing.json"
EXPECTED = [f"PT601-V10-{number:03d}" for number in range(1, 65)]


def fail(message: str) -> int:
    print(f"FAIL [PT601_V10_CONTRACT] {message}", file=sys.stderr)
    return 1


def main() -> int:
    try:
        ledger = json.loads(LEDGER.read_text(encoding="utf-8"))
        governance = json.loads(GOVERNANCE.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        return fail(f"cannot read contract: {error}")

    if (ROOT / "VERSION").read_text(encoding="utf-8").strip() != "6.0.1":
        return fail("VERSION must remain 6.0.1")
    if ledger.get("schema") != "PT601-V10-Task-Ledger/1":
        return fail("unexpected ledger schema")
    if ledger.get("plan") != "PT601-V10-001..064":
        return fail("unexpected ledger plan")
    if ledger.get("protectedTag") != "4eb621ff583cb9ffb6f12a5a605ef81a31e18888":
        return fail("protected 6.0.0 tag drifted")
    tasks = ledger.get("tasks")
    if not isinstance(tasks, list) or [task.get("id") for task in tasks] != EXPECTED:
        return fail("ledger must contain PT601-V10-001..064 in order")
    for task in tasks:
        if task.get("phase") not in {"A", "B", "C", "D", "E", "F"}:
            return fail(f"invalid phase for {task.get('id')}")
        if task.get("priority") not in {"P0", "P1"}:
            return fail(f"invalid priority for {task.get('id')}")
        for key in ("sourceStatus", "staticStatus", "unitStatus", "consumerStatus",
                    "archiveStatus", "deviceStatus", "externalStatus"):
            if key not in task:
                return fail(f"{task.get('id')} missing {key}")
    if governance.get("schema") != "PT601-V10-Release-Governance/1":
        return fail("unexpected governance schema")
    if governance.get("plan") != ledger.get("plan"):
        return fail("governance/ledger plan mismatch")
    if governance.get("version") != "6.0.1":
        return fail("governance version drifted")
    try:
        routing = json.loads(ROUTING.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        return fail(f"cannot read V9 continuation routing: {error}")
    routes = routing.get("routes")
    if not isinstance(routes, list) or len(routes) != 19:
        return fail("V9 continuation routing must contain all 19 IN_PROGRESS tasks")
    sources = [route.get("source") for route in routes if isinstance(route, dict)]
    if len(sources) != len(set(sources)) or any(not source.startswith("PT601-V9-") for source in sources):
        return fail("V9 continuation routing has invalid or duplicate source IDs")
    print(f"PASS [PT601_V10_CONTRACT] tasks={len(tasks)} version=6.0.1 protectedTag=true")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
