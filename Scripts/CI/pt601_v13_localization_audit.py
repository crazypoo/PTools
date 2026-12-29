#!/usr/bin/env python3
"""Produce a review-only translation audit from the checked-in catalogs."""

from __future__ import annotations

import argparse
import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
CATALOGS = [
    ROOT / "PooToolsSource/PToolsLocalization/Resources/Localizable.xcstrings",
    ROOT / "PooToolsSource/Inspector/Resources/Inspector.xcstrings",
]
LOCALES = ["en", "es", "zh-Hans", "zh-Hant", "zh-HK"]


def values(node: object) -> list[str]:
    result: list[str] = []
    if isinstance(node, dict):
        unit = node.get("stringUnit")
        if isinstance(unit, dict) and isinstance(unit.get("value"), str):
            result.append(unit["value"])
        for child in node.values():
            result.extend(values(child))
    elif isinstance(node, list):
        for child in node:
            result.extend(values(child))
    return result


def audit() -> dict[str, object]:
    candidates: list[dict[str, object]] = []
    catalog_reports: list[dict[str, object]] = []
    for path in CATALOGS:
        document = json.loads(path.read_text(encoding="utf-8"))
        strings = document["strings"]
        catalog_reports.append({"path": str(path.relative_to(ROOT)), "keys": len(strings)})
        for key, entry in strings.items():
            localized = entry.get("localizations", {})
            source = values(localized.get("en", {}))
            if not source:
                continue
            source_value = source[0]
            same_locales = [
                locale for locale in LOCALES[1:]
                if values(localized.get(locale, {})) and values(localized[locale])[0] == source_value
            ]
            if same_locales:
                candidates.append({
                    "catalog": str(path.relative_to(ROOT)),
                    "key": key,
                    "locales": same_locales,
                    "source": source_value,
                })
    return {
        "schema": "PT601-V13-Localization-Audit/1",
        "catalogs": catalog_reports,
        "sameAsEnglishCandidates": candidates,
        "policy": "review-only; no automatic translation changes",
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    report = audit()
    payload = json.dumps(report, ensure_ascii=False, indent=2) + "\n"
    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(payload, encoding="utf-8")
        print(f"PASS [PT601_V13_TRANSLATION_AUDIT] output={args.output} candidates={len(report['sameAsEnglishCandidates'])}")
    else:
        print(f"PASS [PT601_V13_TRANSLATION_AUDIT] catalogs={len(report['catalogs'])} candidates={len(report['sameAsEnglishCandidates'])} reviewOnly=true")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
