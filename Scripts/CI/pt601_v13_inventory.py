#!/usr/bin/env python3
"""Inventory the final V13 resource/module boundaries without writing reports."""

from __future__ import annotations

import json
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def fail(message: str) -> None:
    print(f"FAIL [PT601_V13_INVENTORY] {message}", file=sys.stderr)
    raise SystemExit(1)


def main() -> int:
    package = (ROOT / "Package.swift").read_text(encoding="utf-8")
    if not (ROOT / "PooToolsSource/PToolsLocalization/Resources/Localizable.xcstrings").is_file():
        fail("PToolsLocalization catalog owner is missing")
    if not (ROOT / "PooToolsSource/Inspector/Resources/Inspector.xcstrings").is_file():
        fail("Inspector catalog owner is missing")
    if list((ROOT / "PooToolsSource/Resource").glob("*/Localizable.strings")):
        fail("legacy Localizable.strings remain")
    if 'resources: [.process("Resources")]' not in package:
        fail("Inspector resource declaration is not target-rooted")
    if "PTLocalizationService.swift" not in "\n".join(
        str(path) for path in (ROOT / "PooToolsSource/PToolsLocalization").glob("*.swift")
    ):
        fail("localization service source is missing")

    catalog_count = sum(
        len(json.loads(path.read_text(encoding="utf-8")).get("strings", {}))
        for path in (ROOT / "PooToolsSource").rglob("*.xcstrings")
    )
    inspector_assets = len(list((ROOT / "PooToolsSource/Inspector/Resources/ElementLibrary.xcassets").rglob("*.imageset")))
    print(f"PASS [PT601_V13_INVENTORY] catalogs={catalog_count} inspectorImageSets={inspector_assets} legacyTables=0")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
