#!/usr/bin/env python3

"""Generate the reviewed font catalog and its canonical Swift sources.

English: The catalog is the source of truth; generated Swift must not be edited by hand.
Español: El catálogo es la fuente de verdad; el Swift generado no debe editarse manualmente.
中文：目录是唯一事实来源；生成的 Swift 禁止手工编辑。
"""

from __future__ import annotations

import argparse
import json
import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
DEFAULT_CATALOG = ROOT / "PooToolsSource/Font/Resources/FontCatalog/FontCatalog.json"
DEFAULT_OUTPUT = ROOT / "PooToolsSource/Font/Generated"


def load_catalog(path: Path) -> dict[str, object]:
    payload = json.loads(path.read_text(encoding="utf-8"))
    validate_catalog(payload)
    return payload


def validate_catalog(payload: dict[str, object]) -> None:
    fonts = payload.get("fonts")
    if not isinstance(fonts, list) or not fonts:
        raise ValueError("Font catalog must contain a non-empty fonts array")
    swift_names: set[str] = set()
    postscript_names: set[str] = set()
    for font in fonts:
        if not isinstance(font, dict):
            raise ValueError("Each font entry must be an object")
        required = {"swiftName", "postScriptName", "familyName", "introducedIOS", "deprecatedIOS", "aliases"}
        missing = required - set(font)
        if missing:
            raise ValueError(f"Font entry is missing {sorted(missing)}")
        swift_name = str(font["swiftName"])
        postscript = str(font["postScriptName"])
        family = str(font["familyName"])
        if not swift_name or not postscript or not family:
            raise ValueError("swiftName, postScriptName and familyName must be non-empty")
        if swift_name in swift_names:
            raise ValueError(f"Duplicate swiftName: {swift_name}")
        if postscript in postscript_names:
            raise ValueError(f"Duplicate postScriptName: {postscript}")
        swift_names.add(swift_name)
        postscript_names.add(postscript)
        introduced = str(font["introducedIOS"])
        deprecated = font["deprecatedIOS"]
        if not re.fullmatch(r"\d+(?:\.\d+){0,2}", introduced):
            raise ValueError(f"Invalid introducedIOS: {introduced}")
        if deprecated is not None and not re.fullmatch(r"\d+(?:\.\d+){0,2}", str(deprecated)):
            raise ValueError(f"Invalid deprecatedIOS: {deprecated}")
        if not isinstance(font["aliases"], list):
            raise ValueError(f"aliases must be an array for {postscript}")


def swift_string(value: str) -> str:
    return json.dumps(value, ensure_ascii=False)


def write_generated(payload: dict[str, object], output_dir: Path) -> None:
    fonts = payload["fonts"]
    assert isinstance(fonts, list)
    output_dir.mkdir(parents=True, exist_ok=True)

    catalog_lines = [
        "// AUTO-GENERATED FILE — DO NOT EDIT.",
        "// Generator: Scripts/Font/generate-font-catalog.py",
        f"// Catalog version: {payload.get('catalogVersion', 'unknown')}",
        "// English: Generated immutable metadata for the PTFont catalog.",
        "// Español: Metadatos inmutables generados para el catálogo PTFont.",
        "// 中文：PTFont 目录的不可变元数据生成文件。",
        "",
        "import Foundation",
        "",
        "public extension PTFont {",
    ]
    for font in fonts:
        assert isinstance(font, dict)
        name = str(font["swiftName"])
        catalog_lines.extend(
            [
                f"    static let {name} = PTFont(",
                f"        postScriptName: {swift_string(str(font['postScriptName']))},",
                f"        familyName: {swift_string(str(font['familyName']))},",
                f"        introducedIOS: {swift_string(str(font['introducedIOS']))}",
                "    )",
                "",
            ]
        )
    catalog_lines.extend(["}", "", "internal enum PTFontCatalogGenerated {", "    static let allFonts: [PTFont] = ["])
    catalog_lines.extend(f"        .{font['swiftName']}," for font in fonts)
    catalog_lines.extend(["    ]", "}", ""])
    (output_dir / "PTFontCatalog.generated.swift").write_text("\n".join(catalog_lines), encoding="utf-8")

def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--catalog", type=Path, default=DEFAULT_CATALOG)
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    parser.add_argument("--generate", action="store_true")
    args = parser.parse_args()

    if args.generate:
        write_generated(load_catalog(args.catalog), args.output)


if __name__ == "__main__":
    main()
