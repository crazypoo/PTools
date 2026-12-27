#!/usr/bin/env python3
"""Static gate for PT601-V2 phase B legacy/source-ownership work.

This gate deliberately validates ownership and compatibility boundaries. It does
not claim an Xcode target build, an Archive, or a device run.
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
FIXTURES = ROOT / "Data/pt601-v2-phase-b-fixtures.json"


def fail(message: str) -> None:
    print(f"FAIL [PT601_V2_PHASE_B] {message}", file=sys.stderr)
    raise SystemExit(1)


def require(path: Path, needle: str) -> None:
    if needle not in path.read_text(encoding="utf-8"):
        fail(f"missing {needle!r} in {path.relative_to(ROOT)}")


def condition_inventory() -> tuple[int, int, int, int]:
    exact_simple = 0
    positive = 0
    all_swift_package = 0
    files = 0
    for path in (ROOT / "PooToolsSource").rglob("*.swift"):
        text = path.read_text(encoding="utf-8", errors="ignore")
        for line in text.splitlines():
            stripped = line.strip()
            if stripped.startswith("#if SWIFT_PACKAGE"):
                positive += 1
            if re.fullmatch(r"#if SWIFT_PACKAGE", stripped):
                exact_simple += 1
            if stripped.startswith("#if") and "SWIFT_PACKAGE" in stripped:
                all_swift_package += 1
        if "SWIFT_PACKAGE" in text:
            files += 1
    return exact_simple, positive, all_swift_package, files


def classify_condition(path: Path, lines: list[str], index: int) -> str:
    condition = lines[index].strip()
    window = "\n".join(lines[index : min(len(lines), index + 8)])
    if "POOTOOLS_SPLIT" in condition or "EMBED" in condition:
        return "legacy-merge-fallback"
    if "canImport(" in condition or any(token in window for token in ("UIKit", "AppKit", "WatchKit", "CoreGraphics")):
        return "platform-or-extension"
    if re.search(r"^\s*(?:@_exported\s+)?import\s+", window, re.MULTILINE):
        return "import-bridge"
    if "Legacy" in path.name or "Compatibility" in path.name:
        return "legacy-merge-fallback"
    return "shared-source"


def main() -> None:
    fixtures = json.loads(FIXTURES.read_text(encoding="utf-8"))
    ids = [item["id"] for item in fixtures["items"]]
    expected = [f"PT601-V2-{number:03d}" for number in range(17, 34)]
    if ids != expected:
        fail("fixture IDs are not the complete 017-033 sequence")

    permission = ROOT / "PooToolsSource/PermissionCore/PTPermission.swift"
    permission_core = ROOT / "PooToolsSource/PToolsPermissionCore/PTPermissionCore.swift"
    permission_ui = [
        ROOT / "PooToolsSource/PermissionCore/PTPermissionText.swift",
        ROOT / "PooToolsSource/PermissionCore/PTPermissionCell.swift",
        ROOT / "PooToolsSource/PermissionCore/PTPermissionViewController.swift",
    ]
    # SwiftPM has one canonical permission owner.  The old conditional facade
    # assertion was a historical implementation detail and incorrectly failed
    # after the duplicate direct-source fallback was removed.
    require(permission, "import PToolsPermissionCore")
    require(permission, "public typealias PTPermission = PToolsPermissionCore.PTPermission")
    if not re.search(r"^\s*(?:open|public)\s+class\s+PTPermission\b", permission_core.read_text(encoding="utf-8"), re.MULTILINE):
        fail("PToolsPermissionCore does not declare the canonical PTPermission owner")
    if re.search(r"^\s*(?:public\s+)?(?:final\s+)?(?:class|struct|enum)\s+PTPermission\b", permission.read_text(encoding="utf-8"), re.MULTILINE):
        fail("permission facade contains a duplicate PTPermission declaration")
    for path in permission_ui:
        text = path.read_text(encoding="utf-8")
        if re.search(r"^\s*(?:public\s+)?(?:final\s+)?(?:class|struct|enum|typealias)\s+PTPermission\b", text, re.MULTILINE):
            fail(f"permission UI declares a duplicate owner: {path.relative_to(ROOT)}")

    require(ROOT / "PooToolsSource/Core/PTAssociatedObjectStore.swift", "!POOTOOLS_SPLIT_CORE && !canImport(PToolsCore)")
    require(ROOT / "PooToolsSource/Core/PTUrlChange.swift", "!POOTOOLS_SPLIT_CORE && !canImport(PToolsCore)")
    require(ROOT / "PooToolsSource/Core/PTUtils+SceneConcurrency.swift", "!POOTOOLS_SPLIT_CORE && !canImport(PToolsCore)")
    require(ROOT / "PooToolsSource/Core/PTLayerExports.swift", "@_exported import PToolsCore")

    bridge = ROOT / "PooToolsSource/NetWork/PTNetworkModelBridge.swift"
    require(bridge, "#if SWIFT_PACKAGE || (canImport(PToolsCore) && canImport(PToolsModelCore))")
    require(bridge, "PToolsModelCore.PTJSONValue")
    require(bridge, "PToolsCore.PTCoreJSONValue")

    for removed in (ROOT / "PooToolsSource/Base/PTTabBarDynamicCore.swift", ROOT / "PooToolsSource/Base/PTSnapKitEX.swift"):
        if removed.exists():
            fail(f"empty compatibility stub remains: {removed.relative_to(ROOT)}")
    project = (ROOT / "PooTools.xcodeproj/project.pbxproj").read_text(encoding="utf-8")
    if "PTSnapKitEX.swift" in project or "PTTabBarDynamicCore.swift" in project:
        fail("removed compatibility stub still has an Xcode project reference")

    resize = ROOT / "PooToolsSource/LocalConsole/ResizeController.swift"
    resize_text = resize.read_text(encoding="utf-8")
    if "traitCollectionDidChange(" in resize_text:
        fail("deprecated traitCollectionDidChange override remains")
    require(resize, "registerForTraitChanges([UITraitUserInterfaceStyle.self])")

    package = (ROOT / "Package.swift").read_text(encoding="utf-8")
    for dependency in ("SnapKit/SnapKit.git", "IQKeyboardManager.git", "CryptoSwift.git", "PhoneNumberKit.git"):
        require(ROOT / "Package.swift", dependency)
    if re.search(r"\.target\([^\n]*dependencies:\s*\[[^\]]*(?:IQKeyboardManager|PhoneNumberKit)", package):
        fail("optional host dependency is forced into a PTools target")
    require(ROOT / "PooTools/PTSwiftViewController.swift", "import CryptoSwift")

    exact_simple, positive, all_swift_package, files = condition_inventory()
    expected_inventory = fixtures["condition_inventory"]
    if positive != expected_inventory["current_swift_package_if_lines"]:
        fail(f"unexpected SWIFT_PACKAGE line count: {positive}")
    if exact_simple != expected_inventory["current_exact_simple_swift_package_if"]:
        fail(f"unexpected exact simple SWIFT_PACKAGE count: {exact_simple}")
    if all_swift_package != expected_inventory["current_swift_package_condition_lines"]:
        fail(f"unexpected total SWIFT_PACKAGE condition count: {all_swift_package}")
    if files < 600:
        fail(f"unexpectedly small SWIFT_PACKAGE source inventory: {files} files")

    categories = {"import-bridge": 0, "shared-source": 0, "platform-or-extension": 0, "legacy-merge-fallback": 0}
    for path in (ROOT / "PooToolsSource").rglob("*.swift"):
        lines = path.read_text(encoding="utf-8", errors="ignore").splitlines()
        for index, line in enumerate(lines):
            if line.strip().startswith("#if SWIFT_PACKAGE"):
                categories[classify_condition(path, lines, index)] += 1
    if sum(categories.values()) != positive:
        fail("condition classification does not cover the current simple inventory")

    print(
        "PASS [PT601_V2_PHASE_B] "
        f"items={len(ids)} permission=canonical-first core-fallback=guarded "
        f"stubs=removed trait-api=modernized swift-package-if={positive} "
        f"swift-package-total={all_swift_package} files={files}"
    )
    print("INFO: condition categories=" + json.dumps(categories, sort_keys=True))
    print("NOTE: Xcode consumer builds, Archive, device, visual and runtime evidence remain PENDING_JAX")


if __name__ == "__main__":
    main()
