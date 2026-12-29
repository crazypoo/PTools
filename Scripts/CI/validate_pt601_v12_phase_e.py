#!/usr/bin/env python3
"""Validate the V12 localization quality, extraction, and resource contracts."""

from __future__ import annotations

import importlib.util
import json
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
LOCALES = {"en", "es", "zh-Hans", "zh-Hant", "zh-HK"}


def fail(message: str) -> int:
    print(f"FAIL [PT601_V12_PHASE_E] {message}", file=sys.stderr)
    return 1


def no_duplicate_pairs(pairs: list[tuple[str, object]]) -> dict[str, object]:
    result: dict[str, object] = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"duplicate JSON key: {key}")
        result[key] = value
    return result


def load_json(relative: str) -> dict:
    path = ROOT / relative
    try:
        return json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=no_duplicate_pairs)
    except (OSError, json.JSONDecodeError, ValueError) as error:
        raise ValueError(f"{relative}: {error}") from error


def load_migration_module():
    path = ROOT / "Scripts/Localization/migrate_localizations.py"
    spec = importlib.util.spec_from_file_location("pt601_v12_migration", path)
    if spec is None or spec.loader is None:
        raise ValueError("cannot load localization migration module")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def main() -> int:
    try:
        migration = load_migration_module()
        tables = migration.load_tables()
        catalog = load_json("PooToolsSource/PToolsLocalization/Resources/Localizable.xcstrings")
        inspector = load_json("PooToolsSource/Inspector/Resources/Inspector.xcstrings")
        ownership = load_json("Data/pt601-v12-resource-ownership.json")
        classification = load_json("Data/pt601-v12-user-visible-string-classification.json")
        fixtures = load_json("Data/pt601-v12-localization-fixtures.json")
    except ValueError as error:
        return fail(str(error))

    failures = migration.validate_catalog(catalog, tables)
    if failures:
        return fail("main catalog parity failed: " + "; ".join(failures[:4]))

    strings = catalog.get("strings", {})
    if len(strings) != len(tables["en"]):
        return fail("main catalog key count differs from the five-language baseline")
    for key, entry in inspector.get("strings", {}).items():
        locales = entry.get("localizations", {})
        if set(locales) != LOCALES:
            return fail(f"Inspector catalog locale mismatch for {key}")
        for locale in LOCALES:
            value = locales[locale].get("stringUnit", {}).get("value")
            if not isinstance(value, str) or not value:
                return fail(f"Inspector catalog has empty value for {locale}/{key}")

    if catalog.get("sourceLanguage") != "en" or catalog.get("version") != "1.0":
        return fail("main catalog schema metadata is invalid")
    if inspector.get("sourceLanguage") != "en" or inspector.get("version") != "1.0":
        return fail("Inspector catalog schema metadata is invalid")

    package = (ROOT / "Package.swift").read_text(encoding="utf-8")
    required_package_fragments = (
        '.library(name: "PToolsLocalization", targets: ["PToolsLocalization"])',
        'name: "PToolsLocalization",\n            path: "PooToolsSource/PToolsLocalization"',
        '"PToolsLocalization",\n                "SnapKit"',
        'resources: [.process("Resource"), .process("Inspector/Resources")]',
        '"Resource/en.lproj/Localizable.strings"',
    )
    for fragment in required_package_fragments:
        if fragment not in package:
            return fail(f"Package.swift missing resource contract: {fragment}")

    for path in (ROOT / "PooToolsSource/PToolsLocalization").rglob("*.swift"):
        text = path.read_text(encoding="utf-8")
        if "import UIKit" in text or "import SwiftUI" in text:
            return fail(f"Foundation-only localization target imports UI framework: {path.relative_to(ROOT)}")

    project = (ROOT / "PooTools.xcodeproj/project.pbxproj").read_text(encoding="utf-8")
    if "Localizable.strings in Resources" in project or "Localizable.strings in Sources" in project:
        return fail("legacy Localizable.strings re-entered the Xcode project resources")

    inspector_texts = (ROOT / "PooToolsSource/Inspector/Texts.swift").read_text(encoding="utf-8")
    if ".module" not in inspector_texts or 'tableName: "Inspector"' not in inspector_texts:
        return fail("Inspector text owner is not using its independent module catalog")

    tabbar_item = (ROOT / "PooToolsSource/Base/PTTabBarItemView.swift").read_text(encoding="utf-8")
    if 'NSLocalizedString("Tab"' in tabbar_item:
        return fail("TabBar overflow still has an inline NSLocalizedString key")

    filter_source = (ROOT / "PooToolsSource/C7Collector/PTHarBethFilter.swift").read_text(encoding="utf-8")
    if "localizedName" not in filter_source:
        return fail("HarBeth built-in filter names have no current-language display accessor")

    dark_mode = (ROOT / "PooToolsSource/DarkMode/PTDrakModeOption.swift").read_text(encoding="utf-8")
    media_config = (ROOT / "PooToolsSource/PhotoPicker/PTMediaLibConfig.swift").read_text(encoding="utf-8")
    for text, label in ((dark_mode, "DarkMode"), (media_config, "MediaLib")):
        if "localizedTextOverrides" not in text or "resetLocalizedTextOverrides" not in text:
            return fail(f"{label} default/override contract is incomplete")

    if ownership.get("textOwner") != "PToolsLocalization":
        return fail("resource ownership does not designate PToolsLocalization")
    if len(classification.get("entries", [])) < 10:
        return fail("user-visible string classification is incomplete")
    if not any(entry.get("path", "").endswith("PTMap.swift") and entry.get("category") == "typed-error-diagnostic"
               for entry in classification["entries"]):
        return fail("Map diagnostic classification is missing")

    fixture_cases = fixtures.get("cases", [])
    if not any(case.get("direction") == "rtl" for case in fixture_cases):
        return fail("RTL fixture is missing")
    if not any(case.get("key") == "PT FileManager transaction partially committed" for case in fixture_cases):
        return fail("format placeholder fixture is missing")

    validator = (ROOT / "Scripts/validate_localizations.sh").read_text(encoding="utf-8")
    if "Scripts/Localization/migrate_localizations.py" not in validator:
        return fail("validate_localizations.sh does not invoke the V12 catalog validator")

    report = {
        "schema": "PT601-V12-Phase-E-Report/1",
        "catalogKeyCount": len(strings),
        "locales": sorted(LOCALES),
        "inspectorKeyCount": len(inspector.get("strings", {})),
        "placeholderParity": True,
        "resourceOwner": ownership["textOwner"],
        "rtlFixture": True,
        "formatFixture": True,
        "externalRuntimeValidation": "PENDING_JAX",
    }
    report_path = ROOT / "report/localization/pt601-v12-phase-e-report.json"
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text(json.dumps(report, ensure_ascii=False, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    print(f"PASS [PT601_V12_PHASE_E] catalogKeys={len(strings)} inspectorKeys={len(inspector.get('strings', {}))} locales={len(LOCALES)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
