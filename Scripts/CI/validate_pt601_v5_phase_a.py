#!/usr/bin/env python3
"""Fail-closed static contract for PT601-V5-001..007."""

from __future__ import annotations

import json
import re
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
FIXTURE = ROOT / "Data/pt601-v5-phase-a-fixtures.json"
EXPECTED_IDS = [f"PT601-V5-{number:03d}" for number in range(1, 8)]


def fail(message: str) -> None:
    raise SystemExit(f"FAIL [PT601_V5_PHASE_A] {message}")


def load(path: Path) -> dict:
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (FileNotFoundError, json.JSONDecodeError) as error:
        fail(f"cannot load {path.relative_to(ROOT)}: {error}")
    if not isinstance(value, dict):
        fail(f"{path.relative_to(ROOT)} root must be an object")
    return value


def require_file(relative: str) -> str:
    path = ROOT / relative
    if not path.is_file():
        fail(f"missing source evidence: {relative}")
    return path.read_text(encoding="utf-8")


def check_fixture() -> list[dict]:
    fixture = load(FIXTURE)
    if fixture.get("schema") != "PT601-V5-Phase-A-Fixture/1":
        fail("fixture schema mismatch")
    if fixture.get("plan") != "PT601-V5-001..007":
        fail("fixture plan mismatch")
    for key in ("runtimeEvidence", "consumerBuildEvidence", "archiveEvidence", "deviceEvidence"):
        if fixture.get(key) != "PENDING_JAX":
            fail(f"{key} must remain PENDING_JAX")
    rows = fixture.get("fixtures")
    if not isinstance(rows, list) or [row.get("id") for row in rows] != EXPECTED_IDS:
        fail("fixture IDs are not the ordered 001..007 range")
    for row in rows:
        if row.get("status") not in {"CODE_DONE", "NO_CHANGE_VERIFIED"}:
            fail(f"unsupported status for {row.get('id')}")
        if row.get("staticStatus") != "STATIC_PASS":
            fail(f"{row.get('id')} is not statically complete")
        for key in ("behavior", "negative", "owner"):
            if not str(row.get(key, "")).strip():
                fail(f"{row.get('id')} has no {key} evidence")
        for source in row.get("source", []):
            require_file(str(source))
    return rows


def check_behavior(rows: list[dict]) -> None:
    contents = "\n".join(
        require_file(str(source))
        for row in rows
        for source in row.get("source", [])
    )
    required = {
        "private let url",
        "public var urlDigest",
        "source_worktree_status",
        "postCommitVerification",
        "ls-files",
        "externalEvidence",
        "artifactDigest",
        "testFoundationValuesRoundTripAndRejectMalformedInput",
        "testFoundationTransportClampsTimeoutAndPreservesRequestContract",
        "api-baseline/6.0.0/public_api.json",
        "PT601-V5-API-Baseline-Lock/1",
    }
    for needle in required:
        if needle not in contents:
            fail(f"missing behavior marker: {needle}")
    forbidden = ("private let bodyIdentity", "private let headersIdentity")
    network_types = require_file("PooToolsSource/NetWork/NetworkTypes.swift")
    for needle in forbidden:
        if needle in network_types:
            fail(f"reversible request identity storage remains: {needle}")

    gate = require_file("Scripts/CI/validate_pt601_v4_release_gate.py")
    for needle in ("candidateRevision", "sdk", "host", "run", "artifact", "capturedAt"):
        if needle not in gate:
            fail(f"release gate missing exact evidence field: {needle}")

    governance = load(ROOT / "Data/pt601-v4-phase-f-governance.json")
    evidence = governance.get("externalEvidence")
    if not isinstance(evidence, dict) or evidence.get("schema") != "PT601-V5-ExternalEvidence/1":
        fail("governance external evidence schema is missing")
    for key in ("consumerMatrix", "archive", "runtime", "device"):
        row = evidence.get(key)
        if not isinstance(row, dict) or row.get("status") != "PENDING_JAX":
            fail(f"governance external evidence {key} must remain PENDING_JAX")

    baseline = load(ROOT / "api-baseline/6.0.0/public_api.json")
    if not isinstance(baseline.get("declarations"), list) or not baseline["declarations"]:
        fail("6.0.0 public API baseline has no declarations")
    removals = require_file("api-baseline/removals_6.0.1.txt")
    if "PT601-V4-083" not in removals or "Core||public|let" not in removals:
        fail("6.0.1 removal manifest is not the reviewed manifest")
    lock = load(ROOT / "Data/pt601-v5-api-baseline-lock.json")
    if lock.get("baseline") != "api-baseline/6.0.0/public_api.json":
        fail("API baseline lock does not point to exact 6.0.0 snapshot")


def main() -> int:
    rows = check_fixture()
    check_behavior(rows)
    print("PASS [PT601_V5_PHASE_A] tasks=7 provenance=digest-privacy-evidence-foundation-api")
    print("NOTE: Xcode consumer build, Archive, runtime, device and performance evidence remain PENDING_JAX")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
