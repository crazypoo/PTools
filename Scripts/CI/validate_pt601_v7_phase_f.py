#!/usr/bin/env python3
"""Static contract for PT601-V7 Phase F (050..056).

This validator proves ownership and fail-closed metadata only. It does not
claim a SwiftPM consumer build, Archive, runtime, performance or device pass.
"""

from __future__ import annotations

import json
import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
FIXTURE = ROOT / "Data/pt601-v7-phase-f-fixtures.json"
REGISTRY = ROOT / "Data/pt601-v7-phase-f-continuation-registry.json"
INVENTORY = ROOT / "Data/pt601-v7-phase-f-inventory.json"
CROSSWALK = ROOT / "Data/pt601-v7-phase-f-test-crosswalk.json"
MEASUREMENTS = ROOT / "Data/pt601-v7-phase-f-measurements.json"
MANIFEST_POLICY = ROOT / "Data/pt601-v7-phase-f-manifest-policy.json"
EXPECTED_IDS = [f"PT601-V7-{number:03d}" for number in range(50, 57)]
MARKERS = {
    "checkedContinuation": re.compile(r"with(?:Checked|Unsafe)(?:Throwing)?Continuation"),
    "taskDetached": re.compile(r"Task\.detached"),
    "uncheckedSendable": re.compile(r"@unchecked Sendable"),
}


def fail(message: str) -> None:
    raise SystemExit(f"FAIL [PT601_V7_PHASE_F] {message}")


def load(path: Path) -> dict:
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (FileNotFoundError, json.JSONDecodeError) as error:
        fail(f"cannot load {path.relative_to(ROOT)}: {error}")
    if not isinstance(value, dict):
        fail(f"{path.relative_to(ROOT)} root must be an object")
    return value


def read(relative: str) -> str:
    path = ROOT / relative
    if not path.is_file():
        fail(f"missing evidence: {relative}")
    return path.read_text(encoding="utf-8")


def source_marker_counts() -> dict[str, dict[str, int]]:
    counts: dict[str, dict[str, int]] = {}
    for path in sorted((ROOT / "PooToolsSource").rglob("*.swift")):
        text = path.read_text(encoding="utf-8", errors="replace")
        row = {key: len(pattern.findall(text)) for key, pattern in MARKERS.items()}
        if any(row.values()):
            counts[path.relative_to(ROOT).as_posix()] = row
    return counts


def main() -> int:
    fixture = load(FIXTURE)
    if fixture.get("schema") != "PT601-V7-Phase-F-Fixture/1" or fixture.get("plan") != "PT601-V7-050..056":
        fail("fixture schema or plan mismatch")
    for key in ("runtimeEvidence", "consumerBuildEvidence", "archiveEvidence", "deviceEvidence"):
        if fixture.get(key) != "PENDING_JAX":
            fail(f"{key} must remain PENDING_JAX")
    rows = fixture.get("fixtures")
    if not isinstance(rows, list) or [row.get("id") for row in rows] != EXPECTED_IDS:
        fail("fixture IDs are not the ordered 050..056 range")
    for row in rows:
        if row.get("status") not in {"CODE_DONE", "NO_CHANGE_VERIFIED"} or row.get("staticStatus") != "STATIC_PASS":
            fail(f"{row.get('id')} is not statically complete")
        if not row.get("behaviorTest") or not row.get("negative") or not row.get("owner"):
            fail(f"{row.get('id')} lacks test/negative/owner evidence")
        for source in row.get("source", []):
            if not (ROOT / str(source)).is_file():
                fail(f"{row.get('id')} references missing source {source}")

    registry = load(REGISTRY)
    if registry.get("schema") != "PT601-V7-Phase-F-Continuation-Registry/1":
        fail("continuation registry schema mismatch")
    owners = registry.get("owners")
    if not isinstance(owners, list):
        fail("continuation registry owners must be a list")
    actual = source_marker_counts()
    registered = {row.get("path"): row for row in owners}
    if set(registered) != set(actual):
        missing = sorted(set(actual) - set(registered))
        stale = sorted(set(registered) - set(actual))
        fail(f"continuation owner registry drift: missing={missing} stale={stale}")
    for path, counts in actual.items():
        row = registered[path]
        if row.get("markers") != counts:
            fail(f"marker count drift for {path}: expected {counts}, got {row.get('markers')}")
        if row.get("status") not in registry.get("ownerStates", []):
            fail(f"invalid owner state for {path}")
        for key in ("owner", "reason", "safeBoundary", "terminalTests"):
            if not row.get(key):
                fail(f"owner row {path} lacks {key}")
    if registry.get("minimumCounts") != {"checkedContinuation": 0, "taskDetached": 0, "uncheckedSendable": 0}:
        fail("continuation registry still uses a minimum-count release rule")

    inventory = load(INVENTORY)
    if inventory.get("schema") != "PT601-V7-Phase-F-Source-Inventory/1":
        fail("source inventory schema mismatch")
    directories = sorted({path.parent.relative_to(ROOT).as_posix() for path in (ROOT / "PooToolsSource").rglob("*.swift")})
    directory_rows = inventory.get("directoryOwners")
    if not isinstance(directory_rows, list) or [row.get("path") for row in directory_rows] != directories:
        fail("source directory owner inventory is not a complete ordered roster")
    if inventory.get("expectedSwiftDirectoryCount") != len(directories):
        fail("source directory count is stale")
    for row in directory_rows:
        if row.get("status") not in inventory.get("classificationStates", []):
            fail(f"invalid source directory state: {row.get('path')}")
    if inventory.get("unanchoredStatus") != "PENDING_DEVICE":
        fail("unanchored directories must remain PENDING_DEVICE")

    crosswalk = load(CROSSWALK)
    crosswalk_rows = crosswalk.get("rows")
    if crosswalk.get("schema") != "PT601-V7-Phase-F-Test-Crosswalk/1" or [row.get("id") for row in crosswalk_rows] != EXPECTED_IDS:
        fail("test crosswalk IDs are not the ordered 050..056 range")
    if any(row.get("executionStatus") not in {"NOT_RUN", "PENDING_JAX"} for row in crosswalk_rows):
        fail("test crosswalk cannot self-attest runtime execution")

    measurements = load(MEASUREMENTS)
    if measurements.get("status") != "PENDING_JAX" or measurements.get("externalEvidence") != "PENDING_JAX":
        fail("measurement evidence must remain PENDING_JAX")
    if measurements.get("results") != []:
        fail("measurement file contains unverified results")

    policy = load(MANIFEST_POLICY)
    if policy.get("generator") != "Scripts/CI/capture_pt601_v7_manifest.py":
        fail("manifest policy does not use the live capture script")
    if policy.get("requiredCommand") != "swift package dump-package" or policy.get("historicalSnapshotIsReleaseEvidence") is not False:
        fail("manifest policy is not fail-closed")
    capture_script = read("Scripts/CI/capture_pt601_v7_manifest.py")
    for needle in ("dump-package", "candidateRevision", "productCount", "targetCount", "BLOCKED_ENV"):
        if needle not in capture_script:
            fail(f"manifest capture script missing {needle}")

    bridge = read("PooToolsSource/Debug/PTDebugInspectorLegacyExports.swift")
    if "CocoaPods DEBUG" in bridge or "legacy compatibility branch" in bridge:
        fail("debug inspector bridge still describes a PTools CocoaPods compatibility branch")
    if not (ROOT / "Podfile.lock").is_file():
        fail("Demo Podfile.lock must remain present")
    for needle in ("SnapKit", "PhoneNumberKit", "IQKeyboardManager"):
        if needle not in read("Package.swift"):
            fail(f"Package.swift dependency policy lost {needle}")

    release_gate = read("Scripts/CI/validate_pt601_release_gate.py")
    if "validate_pt601_v7_contract.py" not in release_gate or "JAX_DECIDES" not in release_gate:
        fail("single release gate is not wired to the V7 contract or tag policy")

    print(f"PASS [PT601_V7_PHASE_F] tasks=7 source_owners={len(owners)} directories={len(directories)} markers={actual}")
    print("NOTE: SwiftPM consumer build, Archive, runtime, performance, accessibility, device and tag evidence remain PENDING_JAX")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
