#!/usr/bin/env python3
"""Fail-closed static contract for PT601-V5-044..059."""

from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
FIXTURE = ROOT / "Data/pt601-v5-phase-e-fixtures.json"
EXPECTED_IDS = [f"PT601-V5-{number:03d}" for number in range(44, 60)]


def fail(message: str) -> None:
    raise SystemExit(f"FAIL [PT601_V5_PHASE_E] {message}")


def load(path: Path) -> dict:
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (FileNotFoundError, json.JSONDecodeError) as error:
        fail(f"cannot load {path.relative_to(ROOT)}: {error}")
    if not isinstance(value, dict):
        fail(f"{path.relative_to(ROOT)} root must be an object")
    return value


def source_text(relative: str) -> str:
    path = ROOT / relative
    if not path.is_file():
        fail(f"missing source evidence: {relative}")
    return path.read_text(encoding="utf-8")


def main() -> int:
    fixture = load(FIXTURE)
    if fixture.get("schema") != "PT601-V5-Phase-E-Fixture/1":
        fail("fixture schema mismatch")
    if fixture.get("plan") != "PT601-V5-044..059":
        fail("fixture plan mismatch")
    for key in ("runtimeEvidence", "consumerBuildEvidence", "archiveEvidence", "deviceEvidence"):
        if fixture.get(key) != "PENDING_JAX":
            fail(f"{key} must remain PENDING_JAX")

    rows = fixture.get("fixtures")
    if not isinstance(rows, list) or [row.get("id") for row in rows] != EXPECTED_IDS:
        fail("fixture IDs are not the ordered 044..059 range")

    all_text = ""
    for row in rows:
        task_id = row.get("id")
        if row.get("status") not in {"CODE_DONE", "NO_CHANGE_VERIFIED"}:
            fail(f"unsupported status for {task_id}")
        if row.get("staticStatus") != "STATIC_PASS":
            fail(f"{task_id} is not statically complete")
        sources = row.get("source")
        if not isinstance(sources, list) or not sources:
            fail(f"{task_id} has no source evidence")
        combined = "\n".join(source_text(str(source)) for source in sources)
        all_text += "\n" + combined
        for needle in row.get("needles", []):
            if str(needle) not in combined:
                fail(f"{task_id} missing static needle: {needle}")
        for key in ("behaviorTest", "negative", "owner"):
            if not str(row.get(key, "")).strip():
                fail(f"{task_id} has no {key} evidence")

    if "PTTimeSchedulerDuration" not in all_text:
        fail("checked duration conversion is missing")
    if "PTNotificationDelegateMultiplexer" not in all_text:
        fail("notification delegate ownership marker is missing")
    if "pendingTransactions" not in all_text or "listenerGeneration" not in all_text:
        fail("StoreKit listener generation markers are incomplete")
    if "PTLogFlushOutcome" not in all_text:
        fail("typed log flush outcome is missing")

    print("PASS [PT601_V5_PHASE_E] tasks=16 form-time-layout-picker-tabbar-theme-notification-storekit-background-logging")
    print("NOTE: SwiftPM/Xcode execution, Archive, runtime, device and performance evidence remain PENDING_JAX")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
