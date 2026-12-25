#!/usr/bin/env python3
"""Fail-closed static contract for PT601-V5-060..069."""

from __future__ import annotations

import json
import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
FIXTURE = ROOT / "Data/pt601-v5-phase-f-fixtures.json"
INVENTORY = ROOT / "Data/pt601-v5-phase-f-inventory.json"
CONTINUATIONS = ROOT / "Data/pt601-v5-phase-f-continuation-registry.json"
EXPECTED_IDS = [f"PT601-V5-{number:03d}" for number in range(60, 70)]


def fail(message: str) -> None:
    raise SystemExit(f"FAIL [PT601_V5_PHASE_F] {message}")


def load(path: Path) -> dict:
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (FileNotFoundError, json.JSONDecodeError) as error:
        fail(f"cannot load {path.relative_to(ROOT)}: {error}")
    if not isinstance(value, dict):
        fail(f"{path.relative_to(ROOT)} root must be an object")
    return value


def text(relative: str) -> str:
    path = ROOT / relative
    if not path.is_file():
        fail(f"missing evidence: {relative}")
    return path.read_text(encoding="utf-8")


def main() -> int:
    fixture = load(FIXTURE)
    if fixture.get("schema") != "PT601-V5-Phase-F-Fixture/1":
        fail("fixture schema mismatch")
    if fixture.get("plan") != "PT601-V5-060..069":
        fail("fixture plan mismatch")
    for key in ("runtimeEvidence", "consumerBuildEvidence", "archiveEvidence", "deviceEvidence"):
        if fixture.get(key) != "PENDING_JAX":
            fail(f"{key} must remain PENDING_JAX")

    rows = fixture.get("fixtures")
    if not isinstance(rows, list) or [row.get("id") for row in rows] != EXPECTED_IDS:
        fail("fixture IDs are not the ordered 060..069 range")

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
        combined = "\n".join(text(str(source)) for source in sources)
        all_text += "\n" + combined
        for needle in row.get("needles", []):
            if str(needle) not in combined:
                fail(f"{task_id} missing static needle: {needle}")
        for forbidden in row.get("forbidden", []):
            if str(forbidden) in combined:
                fail(f"{task_id} retains forbidden marker: {forbidden}")
        for key in ("behaviorTest", "negative", "owner"):
            if not str(row.get(key, "")).strip():
                fail(f"{task_id} has no {key} evidence")

    inventory = load(INVENTORY)
    if inventory.get("schema") != "PT601-V5-Phase-F-Source-Inventory/1":
        fail("source inventory schema mismatch")
    swift_directories = {
        path.parent.relative_to(ROOT).as_posix()
        for path in (ROOT / str(inventory.get("sourceRoot"))).rglob("*.swift")
    }
    expected_count = inventory.get("expectedSwiftDirectoryCount")
    if len(swift_directories) != expected_count:
        fail(f"Swift source directory count drift: expected {expected_count}, got {len(swift_directories)}")
    if inventory.get("unanchoredStatus") != "PENDING_DEVICE":
        fail("unanchored directories must remain PENDING_DEVICE")

    continuation_registry = load(CONTINUATIONS)
    if continuation_registry.get("schema") != "PT601-V5-Phase-F-Continuation-Registry/1":
        fail("continuation registry schema mismatch")
    for owner in continuation_registry.get("owners", []):
        if owner.get("status") not in continuation_registry.get("ownerStates", []):
            fail(f"invalid continuation owner state: {owner.get('path')}")
        if not owner.get("terminalPaths"):
            fail(f"continuation owner has no terminal paths: {owner.get('path')}")
    source_text = "\n".join(path.read_text(encoding="utf-8") for path in (ROOT / "PooToolsSource").rglob("*.swift"))
    actual_counts = {
        "checkedContinuation": len(re.findall(r"with(?:Checked|Unsafe)(?:Throwing)?Continuation", source_text)),
        "taskDetached": len(re.findall(r"Task\.detached", source_text)),
        "uncheckedSendable": len(re.findall(r"@unchecked Sendable", source_text)),
    }
    for key, minimum in continuation_registry.get("minimumCounts", {}).items():
        if actual_counts.get(key, 0) < int(minimum):
            fail(f"continuation inventory {key} is below recorded minimum")

    # Phase F explicitly retires these source-level aliases and prompt paths.
    for forbidden in ("PTLegacyStructModel", "PTLegacyDefaultValueProviding", "legacyPromptEnabled", "handleLegacyPrompt", "legacyPromptDisabled"):
        if forbidden in source_text:
            fail(f"retired active source marker remains: {forbidden}")

    package = text("Package.swift")
    podfile = text("Podfile")
    lockfile = ROOT / "Podfile.lock"
    if not lockfile.is_file():
        fail("Demo Podfile.lock must remain present")
    for needle in ("SnapKit", "PhoneNumberKit", "IQKeyboardManager"):
        if needle not in package:
            fail(f"Package.swift missing dependency policy root: {needle}")
    if "local Swift Package reference" not in podfile:
        fail("Podfile does not declare the local SwiftPM PTools ownership")

    governance = load(ROOT / "Data/pt601-v5-release-governance.json")
    if governance.get("tagPolicy") != "JAX_DECIDES":
        fail("release tag policy must remain JAX_DECIDES")
    if any(value != "PENDING_JAX" for value in governance.get("externalEvidence", {}).values()):
        fail("release governance cannot self-attest external evidence")

    print(f"PASS [PT601_V5_PHASE_F] tasks=10 source_directories={len(swift_directories)} continuation_inventory={actual_counts}")
    print("NOTE: consumer build, Archive, runtime, device and release-tag evidence remain PENDING_JAX")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
