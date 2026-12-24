#!/usr/bin/env python3
"""Check that Demo files declare every PTools product they import directly."""

from __future__ import annotations

import re
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
DEMO_FILES = (
    "PooTools/AppDelegate.swift",
    "PooTools/PTSoundRecorder.swift",
    "PooTools/PTDemoCatalog.swift",
)
SYSTEM_MODULES = {
    "AVFoundation", "FamilyControls", "Foundation", "MediaPlayer", "OSLog",
    "SwiftUI", "TipKit", "UIKit", "YCSymbolTracker",
}
REMOTE_SPM_PRODUCTS = {
    "Alamofire", "CryptoSwift", "IQKeyboardToolbarManager", "SmartCodable", "SnapKit",
}


def target_product_names() -> set[str]:
    text = (ROOT / "PooTools.xcodeproj/project.pbxproj").read_text(encoding="utf-8")
    target = re.search(
        r"name = PooTools_Example;.*?packageProductDependencies = \(\n(.*?)\n\s*\);",
        text,
        re.DOTALL,
    )
    if not target:
        raise ValueError("PooTools_Example packageProductDependencies block is missing")
    target_ids = set(re.findall(r"\b([A-F0-9]{24})\s*/\*", target.group(1)))
    products: dict[str, str] = {}
    for match in re.finditer(
        r"\b([A-F0-9]{24}) /\* [^*]+ \*/ = \{\n"
        r"\s*isa = XCSwiftPackageProductDependency;\n"
        r"\s*package = [A-F0-9]{24} /\* [^*]+ \*/;\n"
        r"\s*productName = ([^;]+);",
        text,
    ):
        products[match.group(1)] = match.group(2).strip()
    missing = sorted(target_ids - products.keys())
    if missing:
        raise ValueError(f"undefined package product dependency IDs: {missing}")
    return {products[item] for item in target_ids}


def imports(path: Path) -> list[tuple[int, str]]:
    result = []
    for number, line in enumerate(path.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
        match = re.match(r"\s*(?:@testable\s+)?import\s+([A-Za-z_][A-Za-z0-9_]*)", line)
        if match:
            result.append((number, match.group(1)))
    return result


def main() -> int:
    failures: list[str] = []
    try:
        products = target_product_names()
    except (OSError, ValueError) as error:
        print(f"FAIL [PT6_DEMO_DIRECT_DEPENDENCIES] {error}", file=sys.stderr)
        return 1

    checked: list[dict[str, str | int]] = []
    for relative in DEMO_FILES:
        path = ROOT / relative
        if not path.is_file():
            failures.append(f"missing Demo source: {relative}")
            continue
        for line, module in imports(path):
            if module in SYSTEM_MODULES:
                continue
            # The SwiftPM product is lower-case only for the umbrella product.
            product = "ptools" if module == "ptools" else module
            # Pods and optional host-only frameworks are intentionally outside
            # this P0 direct SwiftPM ownership check. PTools products and the
            # five explicitly retained remote SwiftPM products are checked.
            if product not in products and product not in REMOTE_SPM_PRODUCTS and not (
                product.startswith("PTools") or product.startswith("PooTools") or product.startswith("PT")
            ):
                continue
            checked.append({"file": relative, "line": line, "module": module, "product": product})
            if product not in products and product not in REMOTE_SPM_PRODUCTS:
                failures.append(f"{relative}:{line} imports {module}, but the Demo target has no direct {product} product")

    if failures:
        for failure in failures:
            print(f"FAIL [PT6_DEMO_DIRECT_DEPENDENCIES] {failure}", file=sys.stderr)
        return 1
    print(
        f"PASS [PT6_DEMO_DIRECT_DEPENDENCIES] files={len(DEMO_FILES)} "
        f"imports_checked={len(checked)} direct_products={len(products)}"
    )
    for item in checked:
        if item["module"] in {"PooToolsCheckDirtyWord", "PTMediaPermission", "PooToolsOSSKitSpeech", "PooToolsPhotoPicker", "PooToolsNetwork"}:
            print(f"DIRECT {item['file']}:{item['line']} {item['module']} -> {item['product']}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
