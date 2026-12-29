#!/usr/bin/env python3
"""Static gate for PT601-V13 Phase C (String Catalog/localization closure)."""

from __future__ import annotations

import json
import re
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def fail(message: str) -> None:
    print(f"FAIL [PT601_V13_PHASE_C] {message}", file=sys.stderr)
    raise SystemExit(1)


def main() -> int:
    validator = ROOT / "Scripts/Localization/validate_string_catalog.py"
    result = subprocess.run([sys.executable, str(validator)], cwd=ROOT, text=True, capture_output=True)
    if result.returncode:
        fail(result.stderr.strip() or "String Catalog validator failed")

    package = (ROOT / "Package.swift").read_text(encoding="utf-8")
    if '"PToolsLocalization"' not in package:
        fail("ptools does not depend on PToolsLocalization")
    if 'PooToolsSource/PToolsLocalization' not in package:
        fail("PToolsLocalization target is not rooted at its independent resource owner")
    if re.search(r'Resource/(?:en|es|zh-Hans|zh-Hant|zh-HK)\.lproj/Localizable\.strings', package):
        fail("Package.swift still contains legacy localization resource exclusions")

    service = (ROOT / "PooToolsSource/PToolsLocalization/PTLocalizationService.swift").read_text(encoding="utf-8")
    for marker in ("NSLock", "PTLocalizationCore.matchingLanguage", "PTLocalizationKey", "localizedPlural"):
        if marker not in service:
            fail(f"localization service missing {marker}")

    catalog = json.loads((ROOT / "PooToolsSource/PToolsLocalization/Resources/Localizable.xcstrings").read_text())
    if '"variations"' not in json.dumps(catalog.get("strings", {}), ensure_ascii=False):
        fail("no String Catalog plural variation is present")

    static_files = [
        "PooToolsSource/Category/String+PTEX.swift",
        "PooToolsSource/ActionsheetAndAlert/PTMapActionSheet.swift",
        "PooToolsSource/ApplicationFunction/PTOpenSystemFunction.swift",
        "PooToolsSource/Debug/PTDebugViewController.swift",
    ]
    for relative in static_files:
        text = (ROOT / relative).read_text(encoding="utf-8")
        if re.search(r"static\s+let\s+[^\n=]+=[^\n]*\.localized\(\)", text):
            fail(f"static localized value remains in {relative}")

    config_files = [
        "PooToolsSource/VideoEditor/PTVideoEditorConfig.swift",
        "PooToolsSource/MediaViewer/PTMediaBrowserConfig.swift",
        "PooToolsSource/ImageEditor/PTImageEditorConfig.swift",
    ]
    for relative in config_files:
        text = (ROOT / relative).read_text(encoding="utf-8")
        if re.search(r"public\s+var\s+\w+\s*:\s*String\s*=\s*[^\n]*\.localized\(\)", text):
            fail(f"eager localized configuration default remains in {relative}")

    language = (ROOT / "PooToolsSource/Language/PTLanguage.swift").read_text(encoding="utf-8")
    if "PTLocalizationService.shared.commit" not in language or "#if SWIFT_PACKAGE" not in language:
        fail("PTLanguage is not wired to the Foundation localization state")

    print("PASS [PT601_V13_PHASE_C] catalog=sole-source placeholders=verified plural=verified state=atomic staticDefaults=lazy")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
