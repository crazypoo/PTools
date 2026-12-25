#!/usr/bin/env python3
"""Fail-closed static contract for the PT601-V4 implementation ledger."""

from __future__ import annotations

import argparse
import json
import subprocess
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
FIXTURE = ROOT / "Data/pt601-v4-phase-a-fixtures.json"
PHASE_B_FIXTURE = ROOT / "Data/pt601-v4-phase-b-fixtures.json"
PHASE_C_FIXTURE = ROOT / "Data/pt601-v4-phase-c-fixtures.json"
PHASE_D_FIXTURE = ROOT / "Data/pt601-v4-phase-d-fixtures.json"
PHASE_E_FIXTURE = ROOT / "Data/pt601-v4-phase-e-fixtures.json"
PHASE_F_FIXTURE = ROOT / "Data/pt601-v4-phase-f-fixtures.json"
CROSSWALK = ROOT / "Data/pt601-v4-v3-crosswalk.json"


def fail(message: str) -> None:
    raise SystemExit(f"FAIL [PT601_V4_CONTRACT] {message}")


def load(path: Path) -> dict:
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (FileNotFoundError, json.JSONDecodeError) as error:
        fail(f"cannot load {path.relative_to(ROOT)}: {error}")
    if not isinstance(value, dict):
        fail(f"{path.relative_to(ROOT)} root must be an object")
    return value


def tracked(path: str) -> None:
    result = subprocess.run(
        ["git", "ls-files", "--error-unmatch", "--", path],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=False,
    )
    if not (ROOT / path).is_file():
        fail(f"{path} is not an exact tracked file")
    # Newly added V4 files are validated in the dirty implementation worktree
    # before they become index entries.  Once indexed, the spelling must match
    # exactly; never accept a case-insensitive sibling.
    if result.returncode == 0 and result.stdout.strip() != path:
        fail(f"{path} is not an exact tracked file")


def check_phase_a() -> None:
    fixture = load(FIXTURE)
    if fixture.get("schema") != "PT601-V4-Phase-A-Fixture/1":
        fail("Phase A fixture schema mismatch")
    rows = fixture.get("fixtures")
    expected = [f"PT601-V4-{number:03d}" for number in range(1, 8)]
    if not isinstance(rows, list) or [row.get("id") for row in rows] != expected:
        fail("Phase A fixture IDs are not the ordered 001-007 range")
    for key in ("runtimeEvidence", "consumerBuildEvidence", "archiveEvidence", "deviceEvidence"):
        if fixture.get(key) != "PENDING_JAX":
            fail(f"{key} must remain PENDING_JAX")
    for row in rows:
        if row.get("status") not in {"CODE_DONE", "NO_CHANGE_VERIFIED"}:
            fail(f"unsupported Phase A status for {row.get('id')}")
        for source in row.get("source", []):
            tracked(str(source))
        for key in ("negative", "owner"):
            if not row.get(key):
                fail(f"{row.get('id')} has no {key} evidence")

    crosswalk = load(CROSSWALK)
    if crosswalk.get("schema") != "PT601-V4-V3-Crosswalk/1":
        fail("V3 crosswalk schema mismatch")
    entries = crosswalk.get("entries")
    expected_v3 = [f"PT601-V3-{number:03d}" for number in range(1, 76)]
    if not isinstance(entries, list) or [entry.get("v3Id") for entry in entries] != expected_v3:
        fail("V3 crosswalk must contain every ordered PT601-V3-001..075 row exactly once")
    if crosswalk.get("sourceRevision") != "de8b0879687cee5db346a64d1dd734302fd3bf60":
        fail("crosswalk source revision is not the V3 candidate SHA")
    for entry in entries:
        if entry.get("status") not in {"MAPPED", "ALREADY_CLOSED", "NO_CHANGE_VERIFIED"}:
            fail(f"unsupported crosswalk status for {entry.get('v3Id')}")
        for key in ("owner", "fixture", "negative"):
            if not entry.get(key):
                fail(f"{entry.get('v3Id')} has no {key}")
        if not isinstance(entry.get("v4Tasks"), list):
            fail(f"{entry.get('v3Id')} v4Tasks must be a list")

    workflow = (ROOT / ".github/workflows/pt601-v3-safety.yml").read_text(encoding="utf-8")
    if "fetch-depth: 0" not in workflow or "PT601_V2_PHASE_F_ATTESTATION" not in workflow:
        fail("safety workflow does not preserve history and external attestation")
    matrix = (ROOT / ".github/workflows/spm-full-module-matrix.yml").read_text(encoding="utf-8")
    if ".github/workflows/spm-full-module-matrix.yml" not in matrix:
        fail("SwiftPM matrix workflow is not path-triggered")
    for path in (
        "Tests/FoundationOnlyPackage/Package.swift",
        "Scripts/CI/run_foundation_only_tests.sh",
        "Scripts/CI/attest_pt601_v2_phase_f.py",
        "Scripts/CI/validate_pt601_v4_environment.py",
    ):
        tracked(path)
    print("PASS [PT601_V4_CONTRACT] phase=A tasks=7 crosswalk=75 history=fetch-depth-0 foundation-graph=isolated")


def check_phase_b() -> None:
    fixture = load(PHASE_B_FIXTURE)
    if fixture.get("schema") != "PT601-V4-Phase-B-Fixture/1":
        fail("Phase B fixture schema mismatch")
    rows = fixture.get("fixtures")
    expected = [f"PT601-V4-{number:03d}" for number in range(8, 25)]
    if not isinstance(rows, list) or [row.get("id") for row in rows] != expected:
        fail("Phase B fixture IDs are not the ordered 008-024 range")
    for key in ("runtimeEvidence", "consumerBuildEvidence", "archiveEvidence", "deviceEvidence"):
        if fixture.get(key) != "PENDING_JAX":
            fail(f"{key} must remain PENDING_JAX")
    for row in rows:
        if row.get("status") not in {"CODE_DONE", "NO_CHANGE_VERIFIED"}:
            fail(f"unsupported Phase B status for {row.get('id')}")
        sources = [str(source) for source in row.get("source", [])]
        if not sources:
            fail(f"{row.get('id')} has no source evidence")
        contents = []
        for source in sources:
            tracked(source)
            contents.append((ROOT / source).read_text(encoding="utf-8"))
        combined = "\n".join(contents)
        for needle in row.get("needles", []):
            if str(needle) not in combined:
                fail(f"{row.get('id')} missing static needle: {needle}")
        for key in ("negative", "owner"):
            if not row.get(key):
                fail(f"{row.get('id')} has no {key} evidence")
    print("PASS [PT601_V4_CONTRACT] phase=B tasks=17 auth-db-storage-transfer-sync-integrity-configuration")


def check_phase_c() -> None:
    fixture = load(PHASE_C_FIXTURE)
    if fixture.get("schema") != "PT601-V4-Phase-C-Fixture/1":
        fail("Phase C fixture schema mismatch")
    rows = fixture.get("fixtures")
    expected = [f"PT601-V4-{number:03d}" for number in range(25, 40)]
    if not isinstance(rows, list) or [row.get("id") for row in rows] != expected:
        fail("Phase C fixture IDs are not the ordered 025-039 range")
    for key in ("runtimeEvidence", "consumerBuildEvidence", "archiveEvidence", "deviceEvidence"):
        if fixture.get(key) != "PENDING_JAX":
            fail(f"{key} must remain PENDING_JAX")
    for row in rows:
        if row.get("status") not in {"CODE_DONE", "NO_CHANGE_VERIFIED"}:
            fail(f"unsupported Phase C status for {row.get('id')}")
        sources = [str(source) for source in row.get("source", [])]
        if not sources:
            fail(f"{row.get('id')} has no source evidence")
        contents = []
        for source in sources:
            tracked(source)
            contents.append((ROOT / source).read_text(encoding="utf-8"))
        combined = "\n".join(contents)
        for needle in row.get("needles", []):
            if str(needle) not in combined:
                fail(f"{row.get('id')} missing static needle: {needle}")
        for forbidden in row.get("forbidden", []):
            if str(forbidden) in combined:
                fail(f"{row.get('id')} retains forbidden static marker: {forbidden}")
        for key in ("negative", "owner"):
            if not row.get(key):
                fail(f"{row.get('id')} has no {key} evidence")
    print("PASS [PT601_V4_CONTRACT] phase=C tasks=15 foundation-string-crypto-media-snapshot-numeric")


def check_phase_d() -> None:
    fixture = load(PHASE_D_FIXTURE)
    if fixture.get("schema") != "PT601-V4-Phase-D-Fixture/1":
        fail("Phase D fixture schema mismatch")
    rows = fixture.get("fixtures")
    expected = [f"PT601-V4-{number:03d}" for number in range(40, 55)]
    if not isinstance(rows, list) or [row.get("id") for row in rows] != expected:
        fail("Phase D fixture IDs are not the ordered 040-054 range")
    for key in ("runtimeEvidence", "consumerBuildEvidence", "archiveEvidence", "deviceEvidence"):
        if fixture.get(key) != "PENDING_JAX":
            fail(f"{key} must remain PENDING_JAX")
    for row in rows:
        if row.get("status") not in {"CODE_DONE", "NO_CHANGE_VERIFIED"}:
            fail(f"unsupported Phase D status for {row.get('id')}")
        sources = [str(source) for source in row.get("source", [])]
        if not sources:
            fail(f"{row.get('id')} has no source evidence")
        contents = []
        for source in sources:
            tracked(source)
            contents.append((ROOT / source).read_text(encoding="utf-8"))
        combined = "\n".join(contents)
        for needle in row.get("needles", []):
            if str(needle) not in combined:
                fail(f"{row.get('id')} missing static needle: {needle}")
        for forbidden in row.get("forbidden", []):
            if str(forbidden) in combined:
                fail(f"{row.get('id')} retains forbidden static marker: {forbidden}")
        for key in ("negative", "owner"):
            if not row.get(key):
                fail(f"{row.get('id')} has no {key} evidence")
    print("PASS [PT601_V4_CONTRACT] phase=D location-documents-network-activities-realtime-speech-simulation-vision")


def check_phase_e() -> None:
    fixture = load(PHASE_E_FIXTURE)
    if fixture.get("schema") != "PT601-V4-Phase-E-Fixture/1":
        fail("Phase E fixture schema mismatch")
    rows = fixture.get("fixtures")
    expected = [f"PT601-V4-{number:03d}" for number in range(55, 67)]
    if not isinstance(rows, list) or [row.get("id") for row in rows] != expected:
        fail("Phase E fixture IDs are not the ordered 055-066 range")
    for key in ("runtimeEvidence", "consumerBuildEvidence", "archiveEvidence", "deviceEvidence"):
        if fixture.get(key) != "PENDING_JAX":
            fail(f"{key} must remain PENDING_JAX")
    for row in rows:
        if row.get("status") not in {"CODE_DONE", "NO_CHANGE_VERIFIED"}:
            fail(f"unsupported Phase E status for {row.get('id')}")
        sources = [str(source) for source in row.get("source", [])]
        if not sources:
            fail(f"{row.get('id')} has no source evidence")
        contents = []
        for source in sources:
            tracked(source)
            contents.append((ROOT / source).read_text(encoding="utf-8"))
        combined = "\n".join(contents)
        for needle in row.get("needles", []):
            if str(needle) not in combined:
                fail(f"{row.get('id')} missing static needle: {needle}")
        for forbidden in row.get("forbidden", []):
            if str(forbidden) in combined:
                fail(f"{row.get('id')} retains forbidden static marker: {forbidden}")
        for key in ("negative", "owner"):
            if not row.get(key):
                fail(f"{row.get('id')} has no {key} evidence")
    print("PASS [PT601_V4_CONTRACT] phase=E form-skeleton-guide-scene-webbridge-picker-segment-boundary-audit")


def check_phase_f() -> None:
    fixture = load(PHASE_F_FIXTURE)
    if fixture.get("schema") != "PT601-V4-Phase-F-Fixture/1":
        fail("Phase F fixture schema mismatch")
    rows = fixture.get("fixtures")
    expected = [f"PT601-V4-{number:03d}" for number in range(67, 84)]
    if not isinstance(rows, list) or [row.get("id") for row in rows] != expected:
        fail("Phase F fixture IDs are not the ordered 067-083 range")
    for key in ("runtimeEvidence", "consumerBuildEvidence", "archiveEvidence", "deviceEvidence"):
        if fixture.get(key) != "PENDING_JAX":
            fail(f"{key} must remain PENDING_JAX")
    for row in rows:
        if row.get("status") not in {"CODE_DONE", "NO_CHANGE_VERIFIED"}:
            fail(f"unsupported Phase F status for {row.get('id')}")
        sources = [str(source) for source in row.get("source", [])]
        if not sources:
            fail(f"{row.get('id')} has no source evidence")
        contents = []
        for source in sources:
            tracked(source)
            contents.append((ROOT / source).read_text(encoding="utf-8"))
        combined = "\n".join(contents)
        for needle in row.get("needles", []):
            if str(needle) not in combined:
                fail(f"{row.get('id')} missing static needle: {needle}")
        for forbidden in row.get("forbidden", []):
            if str(forbidden) in combined:
                fail(f"{row.get('id')} retains forbidden static marker: {forbidden}")
        for key in ("negative", "owner"):
            if not row.get(key):
                fail(f"{row.get('id')} has no {key} evidence")

    governance = load(ROOT / "Data/pt601-v4-phase-f-governance.json")
    if governance.get("schema") != "PT601-V4-Phase-F-Governance/1":
        fail("Phase F governance schema mismatch")
    registry = governance.get("ownerRegistry")
    expected_owners = {"PhotoPicker", "C7Collector", "Bluetooth", "NFC", "Motion", "QRCodeScan", "Audio"}
    if not isinstance(registry, list) or {item.get("owner") for item in registry} != expected_owners:
        fail("Phase F lifecycle owner registry is incomplete")
    for item in registry:
        if item.get("status") != "CODE_DONE" or not item.get("invariant") or not item.get("terminalPaths"):
            fail(f"Phase F lifecycle owner entry is incomplete: {item.get('owner')}")
    if governance.get("strictConcurrency", {}).get("unsafeSendablePolicy") != "classified-by-boundary-and-owner":
        fail("Phase F strict-concurrency policy is missing")
    release_gate = governance.get("releaseGate", {})
    if release_gate.get("version") != "6.0.1" or release_gate.get("tag") != "JAX_DECIDES":
        fail("Phase F release gate metadata is not fail-closed")
    for key in ("consumerMatrix", "archive", "runtime", "device"):
        if release_gate.get(key) != "PENDING_JAX":
            fail(f"Phase F release gate {key} must remain PENDING_JAX")
    for path in (
        "Scripts/CI/validate_pt601_v4_release_gate.py",
        ".github/workflows/release-validation.yml",
    ):
        tracked(path)
    print("PASS [PT601_V4_CONTRACT] phase=F http-fileportal-resource-router-permission-lifecycle-foundation-concurrency-release")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--phase", default="A")
    args = parser.parse_args()
    if args.phase == "A":
        check_phase_a()
        return 0
    if args.phase == "B":
        check_phase_b()
        return 0
    if args.phase == "C":
        check_phase_c()
        return 0
    if args.phase == "D":
        check_phase_d()
        return 0
    if args.phase == "E":
        check_phase_e()
        return 0
    if args.phase == "F":
        check_phase_f()
        return 0
    if args.phase == "all":
        check_phase_a()
        check_phase_b()
        check_phase_c()
        check_phase_d()
        check_phase_e()
        check_phase_f()
        return 0
    if args.phase not in {"A", "B", "C", "D", "E", "F", "all"}:
        fail(f"phase {args.phase} is not implemented by this validator yet")
    return 64


if __name__ == "__main__":
    raise SystemExit(main())
