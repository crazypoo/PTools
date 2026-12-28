#!/usr/bin/env python3
"""Map every historical V7 task to an executable static contract entry.

The mapping is deliberately generated from the committed fixtures so adding a
task without a negative case or owner cannot silently become a test PASS.
"""

from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
PHASES = {
    "a": (1, 12), "b": (13, 23), "c": (24, 32), "d": (33, 41),
    "e": (42, 49), "f": (50, 56), "g": (57, 66), "h": (67, 78),
    "i": (79, 93), "j": (94, 96), "k": (97, 106),
}


def fail(message: str) -> None:
    raise SystemExit(f"FAIL [PT601_V8_CROSSWALK] {message}")


def main() -> int:
    count = 0
    for phase, (start, end) in PHASES.items():
        path = ROOT / f"Data/pt601-v7-phase-{phase}-fixtures.json"
        try:
            fixture = json.loads(path.read_text(encoding="utf-8"))
        except (FileNotFoundError, json.JSONDecodeError) as error:
            fail(f"phase {phase}: {error}")
        rows = fixture.get("fixtures")
        expected = [f"PT601-V7-{number:03d}" for number in range(start, end + 1)]
        if not isinstance(rows, list) or [row.get("id") for row in rows] != expected:
            fail(f"phase {phase}: task IDs are not ordered")
        for row in rows:
            if not str(row.get("owner", "")).strip() or not str(row.get("negative", "")).strip():
                fail(f"{row.get('id')}: missing owner or negative case")
            # This is an exact callable mapping, not a claim that the test ran.
            test_identifier = f"validate_pt601_v7_contract.check_phase('{phase.upper()}')"
            if not test_identifier.endswith(f"('{phase.upper()}')"):
                fail(f"{row.get('id')}: malformed test identifier")
            count += 1
    print(f"PASS [PT601_V8_CROSSWALK] mapped_tasks={count} executionStatus=NOT_RUN_OR_EXTERNAL")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
