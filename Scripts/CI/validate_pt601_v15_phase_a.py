#!/usr/bin/env python3
"""Static gate for PT601-V15 Phase A (001..002).

Phase A keeps the host application's localization inventory separate from the
five locales shipped by PTools, while preserving the two historical String
facade semantics: an explicit nil bundle means Bundle.main and the no-argument
localized() helper means the PTools resource bundle.
"""

from __future__ import annotations

import re
import shutil
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def fail(message: str) -> int:
    print(f"FAIL [PT601_V15_PHASE_A] {message}", file=sys.stderr)
    return 1


def blocked(message: str) -> int:
    print(f"BLOCKED_ENV [PT601_V15_PHASE_A] {message}", file=sys.stderr)
    return 78


def read(relative: str) -> str:
    return (ROOT / relative).read_text(encoding="utf-8")


def parse_swift(relative: str) -> tuple[int, str]:
    if shutil.which("swiftc") is None:
        return 78, "swiftc is unavailable"
    result = subprocess.run(
        ["swiftc", "-parse", "-DSWIFT_PACKAGE", relative],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=False,
    )
    return result.returncode, (result.stderr or result.stdout).strip()


def main() -> int:
    try:
        service = read("PooToolsSource/PToolsLocalization/PTLocalizationService.swift")
        language = read("PooToolsSource/Language/PTLanguage.swift")
        tests = read("Tests/PToolsLocalizationTests/PTLocalizationTests.swift")
    except OSError as error:
        return fail(f"phase input unreadable: {error}")

    for marker in (
        "private let libraryLanguages: [String]",
        "private let hostLanguages: [String]",
        "let requestedHostLanguages = hostAvailableLanguages ?? Bundle.main.localizations",
        "public func commit(\n        language requested: String,\n        hostAvailableLanguages: [String]",
        "let candidates = normalizedAvailable == libraryLanguages ? hostLanguages : normalizedAvailable",
        "PTLocalizationCore.fallbackLanguage(\n                available: available,",
    ):
        if marker not in service:
            return fail(f"localization service missing host/resource separation marker: {marker!r}")

    if "PTLocalizationCore.supportedLanguages" in service.split("requestedHostLanguages", 1)[-1].split("self.currentSnapshot", 1)[0]:
        return fail("service initialization still replaces the host language list with PTools languages")

    host_method = re.search(
        r"static func hostAvailableLanguages\(.*?\n    \}",
        language,
        re.DOTALL,
    )
    if host_method is None or "Bundle.main.localizations" not in host_method.group(0):
        return fail("PTLanguage has no host-only localization inventory")
    if "hostAvailableLanguages: PTLocalizationResolver.hostAvailableLanguages()" not in language:
        return fail("PTLanguage setter does not commit against the host inventory")

    explicit_bundle = re.search(
        r"func localized\(tableName: String\?.*?bundle: Bundle\?.*?\n    \}",
        language,
        re.DOTALL,
    )
    if explicit_bundle is None or "bundle ?? Bundle.main" not in explicit_bundle.group(0):
        return fail("explicit localized(tableName:bundle:) no longer preserves Bundle.main semantics")
    no_argument = re.search(
        r"func localized\(\) -> String \{.*?\n    \}",
        language,
        re.DOTALL,
    )
    if no_argument is None or "PTLocalizationResolver.coreBundle" not in no_argument.group(0):
        return fail("no-argument localized() no longer uses the PTools resource bundle")

    for marker in (
        "testHostLanguagesAreNotReplacedByLibraryLanguages",
        "testInvalidHostLanguageUsesTheHostFallbackPolicy",
        "hostAvailableLanguages: [\"en\", \"ja\", \"km\"]",
    ):
        if marker not in tests:
            return fail(f"localization regression fixture missing {marker!r}")

    for relative in (
        "PooToolsSource/PToolsLocalization/PTLocalizationService.swift",
        "PooToolsSource/Language/PTLanguage.swift",
    ):
        code, detail = parse_swift(relative)
        if code == 78:
            return blocked(detail)
        if code:
            return fail(f"Swift parser failed for {relative}: {detail}")

    print("PASS [PT601_V15_PHASE_A] tasks=2 hostLanguages=preserved explicitNilBundle=Bundle.main noArgBundle=PTools")
    print("NOTE: consumer, Archive, runtime and device evidence remain PENDING_JAX")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
