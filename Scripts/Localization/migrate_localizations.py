#!/usr/bin/env python3
"""Convert the five PTools Localizable.strings tables to one deterministic catalog.

The parser intentionally handles the small OpenStep subset used by Apple
``.strings`` files instead of using a permissive regular expression.  Duplicate
keys, malformed quoted strings, trailing tokens, and placeholder drift are
reported as errors so a catalog can never silently lose a translation.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path
from typing import Iterable


ROOT = Path(__file__).resolve().parents[2]
RESOURCE_ROOT = ROOT / "PooToolsSource/Resource"
CATALOG = ROOT / "PooToolsSource/PToolsLocalization/Resources/Localizable.xcstrings"
BASELINE = ROOT / "Data/pt601-v12-localization-baseline.json"
OWNERSHIP = ROOT / "Data/pt601-v12-resource-ownership.json"
LOCALES = ("en", "es", "zh-Hans", "zh-Hant", "zh-HK")
PLACEHOLDER = re.compile(r"%(?:[0-9]+\$)?[-+0-9.#*]*[hlLzjtq]*[@aAeEfFgGdiouxXcCsSp]")


class StringsParseError(ValueError):
    pass


def decode(path: Path) -> str:
    data = path.read_bytes()
    for encoding in ("utf-8-sig", "utf-16"):
        try:
            return data.decode(encoding)
        except UnicodeDecodeError:
            continue
    raise StringsParseError(f"{path}: unsupported text encoding")


def quoted(text: str, index: int, path: Path) -> tuple[str, int]:
    if index >= len(text) or text[index] != '"':
        raise StringsParseError(f"{path}: expected quote at offset {index}")
    index += 1
    result: list[str] = []
    while index < len(text):
        char = text[index]
        index += 1
        if char == '"':
            return "".join(result), index
        if char != "\\":
            result.append(char)
            continue
        if index >= len(text):
            raise StringsParseError(f"{path}: unterminated escape at offset {index}")
        escaped = text[index]
        index += 1
        escapes = {"n": "\n", "r": "\r", "t": "\t", '"': '"', "\\": "\\"}
        if escaped in escapes:
            result.append(escapes[escaped])
            continue
        if escaped == "U" and index + 4 <= len(text):
            codepoint = text[index:index + 4]
            if re.fullmatch(r"[0-9A-Fa-f]{4}", codepoint):
                result.append(chr(int(codepoint, 16)))
                index += 4
                continue
        # Apple accepts escaped punctuation. Preserve the escaped character
        # rather than changing the user's key/value during migration.
        result.append(escaped)
    raise StringsParseError(f"{path}: unterminated quoted string")


def skip(text: str, index: int, path: Path) -> int:
    while index < len(text):
        if text[index].isspace():
            index += 1
            continue
        if text.startswith("//", index):
            newline = text.find("\n", index + 2)
            return len(text) if newline < 0 else skip(text, newline + 1, path)
        if text.startswith("/*", index):
            end = text.find("*/", index + 2)
            if end < 0:
                raise StringsParseError(f"{path}: unterminated block comment")
            index = end + 2
            continue
        break
    return index


def parse_strings(path: Path) -> dict[str, str]:
    text = decode(path)
    index = 0
    values: dict[str, str] = {}
    while True:
        index = skip(text, index, path)
        if index >= len(text):
            break
        key, index = quoted(text, index, path)
        index = skip(text, index, path)
        if index >= len(text) or text[index] != "=":
            raise StringsParseError(f"{path}: expected '=' after key {key!r}")
        index = skip(text, index + 1, path)
        value, index = quoted(text, index, path)
        index = skip(text, index, path)
        if index >= len(text) or text[index] != ";":
            raise StringsParseError(f"{path}: expected ';' after key {key!r}")
        index += 1
        if key in values:
            raise StringsParseError(f"{path}: duplicate key {key!r}")
        if key.strip() != key:
            raise StringsParseError(f"{path}: key has leading/trailing whitespace: {key!r}")
        values[key] = value
    return dict(sorted(values.items()))


def signatures(value: str) -> list[str]:
    return PLACEHOLDER.findall(value)


def load_tables() -> dict[str, dict[str, str]]:
    tables: dict[str, dict[str, str]] = {}
    for locale in LOCALES:
        path = RESOURCE_ROOT / f"{locale}.lproj/Localizable.strings"
        if not path.is_file():
            raise StringsParseError(f"missing source table: {path.relative_to(ROOT)}")
        tables[locale] = parse_strings(path)
    reference_keys = set(tables["en"])
    for locale, table in tables.items():
        if set(table) != reference_keys:
            missing = sorted(reference_keys - set(table))
            extra = sorted(set(table) - reference_keys)
            raise StringsParseError(f"{locale}: key mismatch missing={missing} extra={extra}")
    reference_signatures = {key: signatures(value) for key, value in tables["en"].items()}
    for locale, table in tables.items():
        for key, value in table.items():
            if signatures(value) != reference_signatures[key]:
                raise StringsParseError(f"{locale}: placeholder mismatch for {key!r}")
    return tables


def build_catalog(tables: dict[str, dict[str, str]]) -> dict:
    strings: dict[str, dict] = {}
    for key in sorted(tables["en"]):
        strings[key] = {
            "localizations": {
                locale: {
                    "stringUnit": {
                        "state": "translated",
                        "value": tables[locale][key],
                    }
                }
                for locale in LOCALES
            }
        }
    return {"sourceLanguage": "en", "strings": strings, "version": "1.0"}


def stable_json(value: object) -> str:
    return json.dumps(value, ensure_ascii=False, indent=2, sort_keys=True) + "\n"


def build_baseline(tables: dict[str, dict[str, str]], catalog: dict) -> dict:
    entries = {}
    for key in sorted(tables["en"]):
        entries[key] = {
            "values": {locale: tables[locale][key] for locale in LOCALES},
            "placeholderSignatures": {locale: signatures(tables[locale][key]) for locale in LOCALES},
        }
    catalog_bytes = stable_json(catalog).encode("utf-8")
    return {
        "schema": "PT601-V12-Localization-Baseline/1",
        "sourceLanguage": "en",
        "locales": list(LOCALES),
        "table": "Localizable",
        "sourceFiles": [f"PooToolsSource/Resource/{locale}.lproj/Localizable.strings" for locale in LOCALES],
        "catalog": "PooToolsSource/PToolsLocalization/Resources/Localizable.xcstrings",
        "keyCount": len(entries),
        "catalogSHA256": hashlib.sha256(catalog_bytes).hexdigest(),
        "entries": entries,
    }


def validate_catalog(catalog: dict, tables: dict[str, dict[str, str]]) -> list[str]:
    failures: list[str] = []
    if catalog.get("sourceLanguage") != "en":
        failures.append("catalog sourceLanguage must be en")
    if catalog.get("version") != "1.0":
        failures.append("catalog version must be 1.0")
    strings = catalog.get("strings")
    if not isinstance(strings, dict):
        return ["catalog strings must be an object"]
    expected_keys = set(tables["en"])
    if set(strings) != expected_keys:
        failures.append("catalog keys do not match the five-table baseline")
    for key in sorted(expected_keys & set(strings)):
        localizations = strings[key].get("localizations")
        if not isinstance(localizations, dict) or set(localizations) != set(LOCALES):
            failures.append(f"{key}: catalog locale set mismatch")
            continue
        for locale in LOCALES:
            value = localizations[locale].get("stringUnit", {}).get("value")
            if value != tables[locale][key]:
                failures.append(f"{locale}/{key}: catalog value differs from source")
    return failures


def used_literal_keys() -> set[str]:
    pattern = re.compile(r'"((?:\\.|[^"\\])*)"\s*\.\s*(?:localized|localizedFormat|localizedPlural)\b')
    legacy_pattern = re.compile(r'NSLocalizedString\(\s*"((?:\\.|[^"\\])*)"')
    keys: set[str] = set()
    roots = (ROOT / "PooToolsSource", ROOT / "PooTools")
    for root in roots:
        if not root.is_dir():
            continue
        for path in root.rglob("*.swift"):
            for match in pattern.finditer(path.read_text(encoding="utf-8", errors="replace")):
                raw = match.group(1)
                # Interpolated Swift strings are dynamic messages, not catalog
                # keys. They are migrated to stable keys in the D phase.
                if "\\(" in raw:
                    continue
                keys.add(raw.replace('\\"', '"').replace("\\\\", "\\"))
            for match in legacy_pattern.finditer(path.read_text(encoding="utf-8", errors="replace")):
                raw = match.group(1)
                if "\\(" in raw:
                    continue
                keys.add(raw.replace('\\"', '"').replace("\\\\", "\\"))
    return keys


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--write", action="store_true")
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--report", type=Path)
    args = parser.parse_args()
    if not args.write and not args.check:
        parser.error("choose --write or --check")
    try:
        tables = load_tables()
        catalog = build_catalog(tables)
        if args.write:
            CATALOG.parent.mkdir(parents=True, exist_ok=True)
            CATALOG.write_text(stable_json(catalog), encoding="utf-8")
            BASELINE.write_text(stable_json(build_baseline(tables, catalog)), encoding="utf-8")
            OWNERSHIP.write_text(stable_json({
                "schema": "PT601-V12-Resource-Ownership/1",
                "textOwner": "PToolsLocalization",
                "catalog": str(CATALOG.relative_to(ROOT)),
                "legacyBaseline": [str((RESOURCE_ROOT / f"{locale}.lproj/Localizable.strings").relative_to(ROOT)) for locale in LOCALES],
                "systemExceptions": [
                    "PooToolsSource/Resource/Settings.bundle/Root.strings",
                    "PooTools/*lproj/LaunchScreen.strings",
                ],
                "nonTextOwner": "ptools Resource (images, assets, fonts, privacy)",
                "packagingRule": "legacy Localizable.strings are parity inputs and are excluded from the ptools resource bundle",
            }), encoding="utf-8")
        if CATALOG.is_file():
            try:
                actual_catalog = json.loads(CATALOG.read_text(encoding="utf-8"))
            except json.JSONDecodeError as error:
                print(f"FAIL [PT601_V12_LOCALIZATION] invalid catalog JSON: {error}", file=sys.stderr)
                return 1
            failures = validate_catalog(actual_catalog, tables)
            if failures:
                for failure in failures:
                    print(f"FAIL [PT601_V12_LOCALIZATION] {failure}", file=sys.stderr)
                return 1
        elif args.check:
            print(f"FAIL [PT601_V12_LOCALIZATION] missing {CATALOG.relative_to(ROOT)}", file=sys.stderr)
            return 1
        missing = sorted(used_literal_keys() - set(tables["en"]))
        if missing:
            print("FAIL [PT601_V12_LOCALIZATION] source keys missing from baseline:", file=sys.stderr)
            print("\n".join(missing), file=sys.stderr)
            return 1
        report = {
            "schema": "PT601-V12-Localization-Report/1",
            "locales": list(LOCALES),
            "keyCount": len(tables["en"]),
            "usedLiteralKeyCount": len(used_literal_keys()),
            "missingKeys": missing,
            "placeholderChecked": True,
            "catalogChecked": CATALOG.is_file(),
        }
        if args.report:
            args.report.write_text(stable_json(report), encoding="utf-8")
        action = "written" if args.write else "validated"
        print(f"PASS [PT601_V12_LOCALIZATION] {action} locales={len(LOCALES)} keys={len(tables['en'])} catalog=true")
        return 0
    except (OSError, StringsParseError) as error:
        print(f"FAIL [PT601_V12_LOCALIZATION] {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
