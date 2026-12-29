#!/usr/bin/env python3
"""Validate PTools String Catalogs as the sole runtime localization source."""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
CATALOGS = (
    ROOT / "PooToolsSource/PToolsLocalization/Resources/Localizable.xcstrings",
    ROOT / "PooToolsSource/Inspector/Resources/Inspector.xcstrings",
)
LOCALES = {"en", "es", "zh-Hans", "zh-Hant", "zh-HK"}
PLACEHOLDER = re.compile(r"%(?!%)(?:\d+\$)?(?:[-+0 #]*\d*(?:\.\d+)?)?(?:@|[diouxXfFeEgGcCsSpa])")


def fail(message: str) -> None:
    raise ValueError(message)


def placeholders(value: str) -> tuple[str, ...]:
    return tuple(PLACEHOLDER.findall(value.replace("%%", "")))


def string_units(node: object) -> list[str]:
    result: list[str] = []
    if isinstance(node, dict):
        unit = node.get("stringUnit")
        if isinstance(unit, dict) and isinstance(unit.get("value"), str):
            result.append(unit["value"])
        for value in node.values():
            result.extend(string_units(value))
    elif isinstance(node, list):
        for value in node:
            result.extend(string_units(value))
    return result


def validate_catalog(path: Path) -> dict[str, object]:
    if not path.is_file():
        fail(f"missing catalog: {path.relative_to(ROOT)}")
    try:
        document = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as error:
        fail(f"invalid JSON in {path.name}: {error}")
    if document.get("sourceLanguage") != "en":
        fail(f"{path.name} must use sourceLanguage=en")
    strings = document.get("strings")
    if not isinstance(strings, dict) or not strings:
        fail(f"{path.name} has no string entries")

    missing: list[str] = []
    invalid: list[str] = []
    for key, entry in strings.items():
        if not isinstance(key, str) or not isinstance(entry, dict):
            invalid.append(str(key))
            continue
        localizations = entry.get("localizations", {})
        if not isinstance(localizations, dict):
            invalid.append(key)
            continue
        locales = set(localizations)
        if locales != LOCALES:
            missing.append(f"{key}: {sorted(LOCALES - locales)} / extra={sorted(locales - LOCALES)}")
            continue
        source_units = string_units(localizations["en"])
        if not source_units:
            invalid.append(f"{key}: missing English stringUnit")
            continue
        source_signature = placeholders(source_units[-1])
        for locale in sorted(LOCALES):
            units = string_units(localizations[locale])
            if not units or any(not value.strip() for value in units):
                invalid.append(f"{key}/{locale}: empty stringUnit")
            if not any(placeholders(value) == source_signature for value in units):
                invalid.append(f"{key}/{locale}: placeholder mismatch")

    if missing:
        fail(f"{path.name} locale coverage mismatch: {'; '.join(missing[:5])}")
    if invalid:
        fail(f"{path.name} invalid entries: {'; '.join(invalid[:5])}")
    return {"path": str(path.relative_to(ROOT)), "keys": len(strings)}


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--json", action="store_true", help="emit machine-readable output")
    args = parser.parse_args()
    try:
        reports = [validate_catalog(path) for path in CATALOGS]
        legacy = sorted(ROOT.glob("PooToolsSource/Resource/*/Localizable.strings"))
        if legacy:
            fail("legacy Localizable.strings remain: " + ", ".join(str(p.relative_to(ROOT)) for p in legacy))
    except ValueError as error:
        print(f"FAIL [STRING_CATALOG] {error}", file=sys.stderr)
        return 1
    if args.json:
        print(json.dumps({"catalogs": reports, "locales": sorted(LOCALES)}, ensure_ascii=False, indent=2))
    else:
        print(f"PASS [STRING_CATALOG] catalogs={len(reports)} keys={sum(r['keys'] for r in reports)} locales={len(LOCALES)} legacy=0")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
