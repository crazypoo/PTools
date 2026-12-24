#!/usr/bin/env python3
"""Validate the active PT6-V3-001..060 SwiftPM and API contract.

This is an active-source guard. Historical reports and migration notes may
mention retired names, but source declarations, imports, package products,
consumer fixtures, and the Demo dependency graph must use the 6.0 canonical
surface.
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OVERLAP_PRODUCTS = {
    "Alamofire",
    "CryptoSwift",
    "IQKeyboardToolbarManager",
    "SmartCodable",
    "SnapKit",
}
RETIRED_NAMES = {
    "PooTools",
    "PooToolsDataEncrypt",
    "PooToolsNetWork",
    "PooToolsIAP",
    "PooToolsTabbar",
    "PooToolsFlag",
    "PooToolsNotificationBanner",
    "PTDataEncryption",
    "PTKeyChain",
    "PTCoreUserDefultsWrapper",
    "gobal_drop",
    "pullDismissThreshod",
    "NetWorkStatus",
    "NetWorkEnvironment",
    "NetWorkStatusBlock",
    "PTSegmentControlBaseModel",
    "PTMainSegmentModel",
    "PTMainSegmentDataSource",
    "PTSocketManager",
    "PTPhoneFeedBackControl",
    "PTLoadedLibsFunction",
    "FontName",
}
RETIRED_IMPORTS = RETIRED_NAMES | {"PooToolsAll"}


def load_manifest(path: Path | None) -> dict:
    if path is not None:
        return json.loads(path.read_text(encoding="utf-8"))
    sys.path.insert(0, str(ROOT / "Scripts/CI"))
    from pt6_swiftpm import swift_package_command

    command = swift_package_command(ROOT, "dump-package")
    result = subprocess.run(command, cwd=ROOT, text=True, capture_output=True, check=False)
    if result.returncode != 0:
        raise RuntimeError(result.stderr or result.stdout)
    return json.loads(result.stdout)


def active_lines(path: Path) -> list[tuple[int, str]]:
    lines: list[tuple[int, str]] = []
    for number, line in enumerate(path.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
        stripped = line.lstrip()
        if stripped.startswith(("//", "*", "/*", "#")):
            continue
        lines.append((number, line))
    return lines


def source_files() -> list[Path]:
    files: list[Path] = []
    for directory in (ROOT / "PooTools", ROOT / "PooToolsSource", ROOT / "Tests/Fixtures"):
        if directory.exists():
            files.extend(directory.rglob("*.swift"))
    return sorted(path for path in files if path.is_file())


def pod_names(path: Path) -> set[str]:
    names: set[str] = set()
    in_pods = False
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        if line == "PODS:":
            in_pods = True
            continue
        if in_pods and line and not line.startswith(" "):
            break
        if in_pods:
            match = re.match(r"^  - ([A-Za-z0-9_]+)(?:\s|$)", line)
            if match:
                names.add(match.group(1))
    return names


def project_products(project: Path) -> tuple[set[str], set[str], set[str], list[str]]:
    text = project.read_text(encoding="utf-8", errors="replace")
    target = re.search(
        r"name = PooTools_Example;.*?packageProductDependencies = \(\n(.*?)\n\s*\);",
        text,
        re.S,
    )
    if not target:
        raise RuntimeError("PooTools_Example packageProductDependencies block is missing")
    target_ids = re.findall(r"\b([A-F0-9]{24})\s*/\*", target.group(1))
    definitions: dict[str, tuple[str, str]] = {}
    for match in re.finditer(
        r"\b([A-F0-9]{24})\s*/\* ([^*]+) \*/ = \{\n\s*isa = XCSwiftPackageProductDependency;\n"
        r"\s*package = ([A-F0-9]{24}) /\* ([^*]+) \*/;\n\s*productName = ([^;]+);",
        text,
    ):
        identifier, _, package_id, package_label, product = match.groups()
        definitions[identifier] = (product.strip(), package_label.strip())
    missing_ids = [identifier for identifier in target_ids if identifier not in definitions]
    if missing_ids:
        raise RuntimeError(f"Xcode target references undefined package products: {missing_ids}")
    target_products = {definitions[identifier][0] for identifier in target_ids}
    local_products = {product for product, package in definitions.values() if package.startswith("XCLocalSwiftPackageReference")}
    remote_products = {product for product, package in definitions.values() if package.startswith("XCRemoteSwiftPackageReference")}
    return target_products, local_products, remote_products, [definitions[item][0] for item in target_ids]


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--manifest-json", type=Path)
    args = parser.parse_args()
    failures: list[str] = []

    version = (ROOT / "VERSION").read_text(encoding="utf-8").strip()
    if version != "6.0.0":
        failures.append(f"VERSION must be 6.0.0, got {version}")

    try:
        manifest = load_manifest(args.manifest_json)
    except (OSError, ValueError, RuntimeError) as error:
        failures.append(f"cannot load SwiftPM manifest: {error}")
        manifest = {}
    products = {item.get("name") for item in manifest.get("products", [])}
    targets = {item.get("name") for item in manifest.get("targets", [])}
    for retired in RETIRED_NAMES & (products | targets):
        failures.append(f"retired product/target remains in live manifest: {retired}")
    if "PooToolsSecurity" not in products or "PooToolsSecurity" not in targets:
        failures.append("canonical PooToolsSecurity product/target is missing")
    if not products or not targets:
        failures.append(f"manifest snapshot is empty: products={len(products)} targets={len(targets)}")

    for path in source_files():
        relative = path.relative_to(ROOT)
        lines = active_lines(path)
        for number, line in lines:
            import_match = re.match(r"\s*(?:@testable\s+)?import\s+([A-Za-z_][A-Za-z0-9_]*)", line)
            if import_match and import_match.group(1) in RETIRED_IMPORTS:
                failures.append(f"retired import {import_match.group(1)} at {relative}:{number}")
            for retired in RETIRED_NAMES:
                if re.search(rf"\b{re.escape(retired)}\b", line):
                    declaration = re.search(
                        rf"\b(?:class|struct|enum|protocol|actor|typealias|func|var|let)\s+{re.escape(retired)}\b",
                        line,
                    )
                    if declaration:
                        failures.append(f"retired declaration {retired} at {relative}:{number}")
            if "@available" in line and "deprecated" in line and "introduced:" not in line:
                failures.append(f"PTools-owned deprecated availability remains at {relative}:{number}")

    package_text = (ROOT / "Package.swift").read_text(encoding="utf-8", errors="replace")
    project_text = (ROOT / "PooTools.xcodeproj/project.pbxproj").read_text(encoding="utf-8", errors="replace")
    if re.search(r"\.library\(name:\s*\"PooTools\"", package_text):
        failures.append("PooTools umbrella product remains in Package.swift")
    if "PooTools.podspec" in project_text or (ROOT / "PooTools.podspec").exists():
        failures.append("PooTools podspec is still part of the active distribution")
    if "POOTOOLS_COCOAPODS" in package_text or any("POOTOOLS_COCOAPODS" in path.read_text(errors="replace") for path in source_files()):
        failures.append("POOTOOLS_COCOAPODS remains in active Package.swift/source")

    try:
        target_products, local_products, remote_products, _ = project_products(ROOT / "PooTools.xcodeproj/project.pbxproj")
        missing_local = sorted((local_products & RETIRED_NAMES) | (local_products - products))
        if missing_local:
            failures.append(f"Xcode target references non-live local products: {missing_local}")
        required_remote = {"Alamofire", "CryptoSwift", "IQKeyboardToolbarManager", "SmartCodable", "SnapKit"}
        if remote_products != required_remote:
            failures.append(f"Demo remote SPM product set drift: {sorted(remote_products)}")
        if "PooToolsSecurity" not in target_products:
            failures.append("Demo target is missing direct PooToolsSecurity product dependency")
    except (OSError, RuntimeError) as error:
        failures.append(str(error))

    lock_names = pod_names(ROOT / "Podfile.lock")
    overlap = sorted(lock_names & OVERLAP_PRODUCTS)
    if overlap:
        failures.append(f"Demo SPM/Pod overlap is non-zero in Podfile.lock: {overlap}")
    podfile = (ROOT / "Podfile").read_text(encoding="utf-8", errors="replace")
    for dependency in OVERLAP_PRODUCTS:
        if re.search(rf"^\s*pod\s+['\"]{re.escape(dependency)}['\"]", podfile, re.M):
            failures.append(f"Demo Podfile still declares SPM-owned dependency: {dependency}")

    try:
        matrix = json.loads((ROOT / "Scripts/CI/yd1688_spm_products.json").read_text(encoding="utf-8"))
        if not matrix.get("entries"):
            failures.append("YD1688 mapping is empty")
    except (OSError, ValueError) as error:
        failures.append(f"YD1688 mapping cannot be read: {error}")

    for relative in (
        "Tests/SPMConsumerFixtures/Generated/ProductIndex.json",
        "Tests/SPMConsumerFixtures/ProductImportMatrix.json",
    ):
        try:
            payload = json.loads((ROOT / relative).read_text(encoding="utf-8"))
            entries = payload if isinstance(payload, list) else payload.get("products", [])
            names = {item.get("product") for item in entries}
            if names != products:
                failures.append(f"{relative} product set differs from live manifest")
        except (OSError, ValueError) as error:
            failures.append(f"{relative} cannot be read: {error}")

    if failures:
        for failure in failures:
            print(f"FAIL [PT6_V3_CONTRACT] {failure}", file=sys.stderr)
        return 1
    print(
        "PASS [PT6_V3_CONTRACT] version=6.0.0 "
        f"products={len(products)} targets={len(targets)} retired_active_symbols=0 "
        f"pod_spm_overlap=0 yd1688_rows={len(matrix.get('entries', []))}"
    )
    print("NOTE: independent consumer builds, archive/signing and real-device validation remain external gates")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
