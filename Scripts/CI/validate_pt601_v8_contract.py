#!/usr/bin/env python3
"""Validate the current PT601-V8 implementation/evidence boundary."""

from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
GOVERNANCE = ROOT / "Data/pt601-v8-release-governance.json"
PHASES = {"A": (1, 10), "B": (11, 23), "C": (24, 37), "D": (38, 47), "E": (48, 53), "F": (54, 54)}


def fail(message: str) -> None:
    raise SystemExit(f"FAIL [PT601_V8_CONTRACT] {message}")


def main() -> int:
    try:
        governance = json.loads(GOVERNANCE.read_text(encoding="utf-8"))
    except (FileNotFoundError, json.JSONDecodeError) as error:
        fail(f"cannot load governance: {error}")
    if governance.get("schema") != "PT601-V8-Release-Governance/1":
        fail("governance schema mismatch")
    if governance.get("plan") != "PT601-V8-001..054" or governance.get("version") != "6.0.1":
        fail("plan/version boundary mismatch")
    if governance.get("tagPolicy") != "JAX_DECIDES":
        fail("tag policy must remain JAX_DECIDES")
    if governance.get("policy", {}).get("swiftpmOnly") is not True:
        fail("SwiftPM-only policy is not enabled")
    external = governance.get("externalEvidence")
    if not isinstance(external, dict) or set(external.values()) != {"PENDING_JAX"}:
        fail("external evidence must remain PENDING_JAX")
    phases = governance.get("phases")
    if not isinstance(phases, dict) or set(phases) != set(PHASES):
        fail("phase status map is incomplete")
    allowed = {"NOT_STARTED", "CODE_DONE", "NO_CHANGE_VERIFIED", "BLOCKED_ENV", "PENDING_JAX"}
    for phase, status in phases.items():
        if status not in allowed:
            fail(f"phase {phase} has unsupported status {status}")
    print(f"PASS [PT601_V8_CONTRACT] plan=PT601-V8-001..054 phases={len(PHASES)} external=PENDING_JAX")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
