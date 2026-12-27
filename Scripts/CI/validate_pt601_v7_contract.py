#!/usr/bin/env python3
"""Fail-closed static contract for the PT601-V7 implementation ledger.

This contract records source work separately from Xcode, Archive, device and
visual evidence.  It intentionally accepts BLOCKED_ENV for a local tool
preflight while keeping all external release evidence PENDING_JAX.
"""

from __future__ import annotations

import argparse
import json
import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
GOVERNANCE = ROOT / "Data/pt601-v7-release-governance.json"
PHASES = {
    "A": (1, 12),
    "B": (13, 23),
    "C": (24, 32),
    "D": (33, 41),
    "E": (42, 49),
    "F": (50, 56),
    "G": (57, 66),
    "H": (67, 78),
    "I": (79, 93),
    "J": (94, 96),
    "K": (97, 106),
}


def fail(message: str) -> None:
    raise SystemExit(f"FAIL [PT601_V7_CONTRACT] {message}")


def load(path: Path) -> dict:
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (FileNotFoundError, json.JSONDecodeError) as error:
        fail(f"cannot load {path.relative_to(ROOT)}: {error}")
    if not isinstance(value, dict):
        fail(f"{path.relative_to(ROOT)} root must be an object")
    return value


def check_governance() -> None:
    governance = load(GOVERNANCE)
    if governance.get("schema") != "PT601-V7-Release-Governance/1":
        fail("governance schema mismatch")
    if governance.get("plan") != "PT601-V7-001..106" or governance.get("version") != "6.0.1":
        fail("governance version or plan boundary mismatch")
    if governance.get("tagPolicy") != "JAX_DECIDES":
        fail("tag policy must remain JAX_DECIDES")
    external = governance.get("externalEvidence")
    if not isinstance(external, dict) or set(external.values()) != {"PENDING_JAX"}:
        fail("external evidence must remain explicitly PENDING_JAX")
    release_gate = governance.get("releaseGate")
    if not isinstance(release_gate, dict):
        fail("releaseGate must be an object")
    for key in ("consumerMatrix", "archive", "runtime", "device"):
        if release_gate.get(key) != "PENDING_JAX":
            fail(f"releaseGate.{key} must remain PENDING_JAX")


def check_phase(phase: str) -> None:
    start, end = PHASES[phase]
    fixture_path = ROOT / f"Data/pt601-v7-phase-{phase.lower()}-fixtures.json"
    fixture = load(fixture_path)
    if fixture.get("schema") != f"PT601-V7-Phase-{phase}-Fixture/1":
        fail(f"phase {phase} fixture schema mismatch")
    expected = [f"PT601-V7-{number:03d}" for number in range(start, end + 1)]
    rows = fixture.get("fixtures")
    if not isinstance(rows, list) or [row.get("id") for row in rows] != expected:
        fail(f"phase {phase} fixture IDs are not the ordered {start:03d}-{end:03d} range")
    for key in ("runtimeEvidence", "consumerBuildEvidence", "archiveEvidence", "deviceEvidence"):
        if fixture.get(key) != "PENDING_JAX":
            fail(f"phase {phase} {key} must remain PENDING_JAX")
    for row in rows:
        if row.get("status") not in {"CODE_DONE", "NO_CHANGE_VERIFIED"}:
            fail(f"unsupported implementation status for {row.get('id')}")
        if row.get("staticStatus") not in {"STATIC_PASS", "BLOCKED_ENV", "PENDING_JAX"}:
            fail(f"unsupported static status for {row.get('id')}")
        sources = row.get("source")
        if not isinstance(sources, list) or not sources:
            fail(f"{row.get('id')} has no source owner")
        for source in sources:
            path = ROOT / str(source)
            if not path.is_file():
                fail(f"{row.get('id')} references missing source {source}")
        for key in ("negative", "owner"):
            if not str(row.get(key, "")).strip():
                fail(f"{row.get('id')} has no {key} evidence")
    print(f"PASS [PT601_V7_CONTRACT] phase={phase} tasks={len(rows)} external=PENDING_JAX")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--phase", default="A", choices=[*PHASES, "all"])
    args = parser.parse_args()
    check_governance()
    phases = list(PHASES) if args.phase == "all" else [args.phase]
    for phase in phases:
        check_phase(phase)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
