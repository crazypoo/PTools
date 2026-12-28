#!/usr/bin/env python3
"""Static contract for PT601-V8 Phase E (048..053).

This validator checks the source-level closure for storage streams, the single
SwiftPM Keychain owner, the seven historical comments, dictionary ownership,
scene geometry and the complete source-owner inventory. It does not claim a
host build, runtime, performance, Archive or device result.
"""

from __future__ import annotations

import json
import re
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
DICTIONARY_REGISTRY = ROOT / "Data/pt601-v8-dictionary-ownership.json"
INVENTORY_SCRIPT = ROOT / "Scripts/CI/validate_pt601_v8_source_inventory.py"
COCOAPODS_COMMENT_FILES = [
    "PooToolsSource/Base/PTTabBarState.swift",
    "PooToolsSource/PhotoPicker/PTMediaAlbumRepository.swift",
    "PooToolsSource/C7Collector/C7Collector.swift",
    "PooToolsSource/ProgressBar/PTFlexibleSteppedProgressBar.swift",
    "PooToolsSource/Core/PTGCDManager.swift",
    "PooToolsSource/DebugNetwork/PTNetworkCaptureCoreExport.swift",
    "PooToolsSource/PToolsDebugMetricsUI/PTDebugMetricsTrackRenderer.swift",
]


def fail(message: str) -> None:
    raise SystemExit(f"FAIL [PT601_V8_PHASE_E] {message}")


def read(relative: str) -> str:
    path = ROOT / relative
    if not path.is_file():
        fail(f"missing source: {relative}")
    return path.read_text(encoding="utf-8")


def main() -> int:
    storage = read("PooToolsSource/PToolsStorage/PTStorage.swift")
    for needle in (
        "private enum PTStoragePublishedValue",
        "private var lastPublishedValues",
        "AsyncStream<Data?>(bufferingPolicy: .bufferingNewest(1))",
        "lastPublishedValues.removeAll",
        "lastPublishedValues[key] = PTStoragePublishedValue(value)",
    ):
        if needle not in storage:
            fail(f"storage backpressure contract missing {needle}")

    core_error = read("PooToolsSource/PToolsSecurityCore/PTKeychainError.swift")
    legacy_error = read("PooToolsSource/Core/PTKeychainError.swift")
    all_sources = "\n".join(
        path.read_text(encoding="utf-8", errors="replace")
        for path in (ROOT / "PooToolsSource").rglob("*.swift")
    )
    if len(re.findall(r"public\s+enum\s+PTKeychainError\b", all_sources)) != 1:
        fail("PTKeychainError has more than one source declaration")
    if "@_exported import PToolsSecurityCore" not in legacy_error or "public enum PTKeychainError" in legacy_error:
        fail("legacy Core Keychain error still owns a duplicate declaration")
    if "PTSecurityKeychainEngine.shared.withExclusiveAccess" not in read("PooToolsSource/Security/PTSecurity.swift"):
        fail("PTSecurity is not routed through the canonical Keychain engine")
    if "PTSecurityKeychainEngine.shared.withExclusiveAccess" not in read("PooToolsSource/PToolsSecurityCore/PTKeychainService.swift"):
        fail("PTKeychainService is not routed through the canonical Keychain engine")
    if "public final class PTSecurityKeychainEngine" not in read("PooToolsSource/PToolsSecurityCore/PTSecurityKeychainQuery.swift"):
        fail("canonical Keychain engine is missing")

    for relative in COCOAPODS_COMMENT_FILES:
        if re.search(r"cocoapods", read(relative), flags=re.IGNORECASE):
            fail(f"historical CocoaPods comment remains in {relative}")

    try:
        registry = json.loads(DICTIONARY_REGISTRY.read_text(encoding="utf-8"))
    except (FileNotFoundError, json.JSONDecodeError) as error:
        fail(f"cannot load dictionary registry: {error}")
    if registry.get("schema") != "PT601-V8-Dictionary-Ownership/1" or registry.get("baselineHitCount") != 17:
        fail("dictionary registry schema or baseline count mismatch")
    entries = registry.get("entries")
    if not isinstance(entries, list) or len(entries) != 11:
        fail("dictionary registry must cover all 11 baseline files")
    for entry in entries:
        path = ROOT / str(entry.get("path"))
        if not path.is_file():
            fail(f"dictionary registry references missing path {entry.get('path')}")
        current = len(re.findall(r"Dictionary\(uniqueKeysWithValues", path.read_text(encoding="utf-8")))
        if current != entry.get("currentOccurrences"):
            fail(f"dictionary occurrence drift in {entry.get('path')}: {current} != {entry.get('currentOccurrences')}")
        for key in ("owner", "duplicatePolicy", "status"):
            if not entry.get(key):
                fail(f"dictionary registry row lacks {key}: {entry.get('path')}")
        if entry.get("status") == "NO_CHANGE_VERIFIED" and not entry.get("rationale"):
            fail(f"NO_CHANGE_VERIFIED row lacks rationale: {entry.get('path')}")
        if entry.get("status") == "CODE_DONE" and not entry.get("negativeFixture"):
            fail(f"CODE_DONE row lacks negative fixture: {entry.get('path')}")

    geometry_checks = {
        "PooToolsSource/Category/AutoScale+PTEX.swift": ("resolvedWindow = window ?? PTSceneContext.activeWindow()", "resolvedWindow?.safeAreaInsets"),
        "PooToolsSource/Category/UIImage+PTEX+GIF.swift": ("PTSceneContext.activeWindow()?.screen.maximumFramesPerSecond",),
        "PooToolsSource/Category/UIScrollView+PTEX.swift": ("PTSceneContext.activeWindow()?.screen.scale",),
        "PooToolsSource/DebugCrash/PTDebugUserInfo.swift": ("PTSceneContext.activeWindow()?.screen",),
        "PooToolsSource/Inspector/IconKit.swift": ("PTSceneContext.activeWindow()?.screen.scale",),
        "PooToolsSource/Core/PTMarcos_swift.swift": ("PTSceneContext.activeWindow()?.bounds", "PTSceneContext.activeWindow()?.screen.scale"),
        "PooToolsSource/Category/UIScreen+PTEX.swift": ("display metadata only; do not use it for layout", "size(for window"),
    }
    for relative, needles in geometry_checks.items():
        content = read(relative)
        for needle in needles:
            if needle not in content:
                fail(f"scene geometry contract missing {needle} in {relative}")

    result = subprocess.run(
        [sys.executable, str(INVENTORY_SCRIPT)],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=False,
    )
    if result.returncode != 0:
        output = (result.stdout + result.stderr).strip().replace("\n", " ")
        if result.returncode == 78:
            print(f"BLOCKED_ENV [PT601_V8_PHASE_E] source inventory unavailable: {output}", file=sys.stderr)
            return 78
        fail(f"source inventory failed: {output}")

    print("PASS [PT601_V8_PHASE_E] tasks=6 storage=bounded keychain=single-owner comments=clean dictionary=audited scene=scene-aware inventory=complete")
    print("NOTE: host compile, runtime, performance, Archive and device evidence remain PENDING_JAX")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
