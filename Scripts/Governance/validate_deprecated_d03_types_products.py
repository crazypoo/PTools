#!/usr/bin/env python3
# English: Validate the D03 canonical type, product and compile-flag migration.
# Español: Valida la migración canónica de tipos, productos y flags de compilación D03.
# 中文：验证 D03 类型、产品和编译旗标的规范化迁移。

from __future__ import annotations

import json
import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def text(path: str) -> str:
    return (ROOT / path).read_text(errors="ignore")


def main() -> int:
    failures: list[str] = []
    package = text("Package.swift")
    podspec = text("PooTools.podspec")
    user_defaults = text("PooToolsSource/Core/PTAppUserdefault.swift")
    network_types = text("PooToolsSource/NetWork/NetworkTypes.swift")
    sheet_options = text("PooToolsSource/FloatPanel/PTSheetOptions.swift")
    picker = text("PooToolsSource/ImagePicker/PTImagePicker.swift")
    probe = text("PooToolsSource/NetWorkCompatibility/PooToolsNetWork.swift")

    if "public final class PTCoreUserDefaultsWrapper" not in user_defaults:
        failures.append("canonical PTCoreUserDefaultsWrapper class is missing")
    if '@available(*, deprecated, renamed: "PTCoreUserDefaultsWrapper")' not in user_defaults or "typealias PTCoreUserDefultsWrapper" not in user_defaults:
        failures.append("PTCoreUserDefultsWrapper compatibility typealias is not deprecated/renamed")
    if "func drop(" not in text("PooToolsSource/Category/UIViewController+PTEX.swift") or "func gobal_drop(" not in text("PooToolsSource/Category/UIViewController+PTEX.swift"):
        failures.append("drop/gobal_drop canonical and compatibility entries are incomplete")
    if "renamed: \"drop(" not in text("PooToolsSource/Category/UIViewController+PTEX.swift"):
        failures.append("gobal_drop is missing a compiler rename fix-it")
    if "pullDismissThreshold" not in sheet_options or "pullDismissThreshod" not in sheet_options:
        failures.append("pullDismissThreshold compatibility pair is incomplete")

    for legacy, canonical in {
        "NetWorkStatus": "NetworkStatus",
        "NetWorkEnvironment": "NetworkEnvironment",
        "NetWorkStatusBlock": "NetworkStatusBlock",
    }.items():
        if f"typealias {legacy} = {canonical}" not in network_types:
            failures.append(f"{legacy} does not forward to {canonical}")
        if f'renamed: "{canonical}"' not in network_types:
            failures.append(f"{legacy} is missing the {canonical} rename fix-it")

    if '.library(name: "PooToolsNetwork", targets: ["PooToolsNetwork"])' not in package:
        failures.append("canonical PooToolsNetwork product must target PooToolsNetwork")
    if '.library(name: "PooToolsNetWork", targets: ["PooToolsNetWork"])' not in package:
        failures.append("legacy PooToolsNetWork product boundary is missing")
    if 'name: "PooToolsNetWork"' not in package or 'path: "PooToolsSource/NetWorkCompatibility"' not in package:
        failures.append("legacy PooToolsNetWork re-export target is missing")
    if "@_exported import PooToolsNetwork" not in probe:
        failures.append("legacy Network module does not re-export the canonical module")

    for path in (ROOT / "PooToolsSource").rglob("*.swift"):
        if path.as_posix().endswith("NetWorkCompatibility/PooToolsNetWork.swift"):
            continue
        for line_number, line in enumerate(path.read_text(errors="ignore").splitlines(), 1):
            if "import PooToolsNetWork" in line:
                failures.append(f"internal source still imports legacy module at {path.relative_to(ROOT)}:{line_number}")

    for legacy_flag in ("POOTOOLS_BILOGYID", "POOTOOLS_ZIPARCHINE", "POOTOOLS_MXMERRICKITMANAGER"):
        if legacy_flag in package or legacy_flag in podspec:
            failures.append(f"legacy compile flag remains active in Package.swift/podspec: {legacy_flag}")

    for canonical in ("PooToolsBioID", "PTMediaPermission"):
        if canonical not in package:
            failures.append(f"canonical SwiftPM product is missing: {canonical}")
    for canonical in ("subspec 'BioID'", "subspec 'MediaPermission'"):
        if canonical not in podspec:
            failures.append(f"canonical CocoaPods subspec is missing: {canonical}")

    if "case ObjFetchFaild" not in picker or picker.count("ObjFetchFaild") < 2:
        failures.append("ObjFetchFaild retention evidence is missing")

    alias_targets = {
        "PooToolsTabbar": "ptools",
        "PooToolsFlag": "ptools",
        "PooToolsNotificationBanner": "PooToolsBanner",
    }
    for product, target in alias_targets.items():
        expected = f'.library(name: "{product}", targets: ["{target}"])'
        if expected not in package:
            failures.append(f"approved compatibility product mapping missing: {product}->{target}")

    matrix = json.loads(text("Scripts/CI/yd1688_spm_products.json"))
    network_entries = [entry for entry in matrix.get("entries", []) if entry.get("pod_subspec") == "NetWork"]
    if not network_entries or network_entries[0].get("spm_product") != "PooToolsNetwork" or network_entries[0].get("import_module") != "PooToolsNetwork":
        failures.append("YD1688 SPM product matrix is not canonicalized to PooToolsNetwork")

    if failures:
        for failure in failures:
            print(f"FAIL [DEPRECATED_D03_TYPES_PRODUCTS] {failure}")
        return 1

    print("PASS [DEPRECATED_D03_TYPES_PRODUCTS] canonical_types=true canonical_products=true legacy_flags_removed=true")
    print("NOTE: ObjFetchFaild and three dependency-only product aliases remain explicitly retained compatibility surfaces")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
