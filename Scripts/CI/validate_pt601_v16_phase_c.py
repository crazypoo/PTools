#!/usr/bin/env python3
"""PT601-V16-003: verify host-selectable and resource-language contracts."""

from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def fail(message: str) -> int:
    print(f"FAIL [PT601_V16_PHASE_C] {message}", file=sys.stderr)
    return 1


def blocked(message: str) -> int:
    print(f"BLOCKED_ENV [PT601_V16_PHASE_C] {message}", file=sys.stderr)
    return 78


def main() -> int:
    try:
        core = (ROOT / "PooToolsSource/PToolsLocalization/PTLocalizationCore.swift").read_text(encoding="utf-8")
        service = (ROOT / "PooToolsSource/PToolsLocalization/PTLocalizationService.swift").read_text(encoding="utf-8")
        language = (ROOT / "PooToolsSource/Language/PTLanguage.swift").read_text(encoding="utf-8")
        demo = (ROOT / "PooTools/PTDemoSelectionCoordinator.swift").read_text(encoding="utf-8")
        tests = (ROOT / "Tests/PToolsLocalizationTests/PTLocalizationTests.swift").read_text(encoding="utf-8")
        en_only = json.loads((ROOT / "Tests/PToolsLocalizationTests/Fixtures/host-en-only.json").read_text(encoding="utf-8"))
        preview = json.loads((ROOT / "Tests/PToolsLocalizationTests/Fixtures/resource-preview.json").read_text(encoding="utf-8"))
        ledger = json.loads((ROOT / "Data/pt601-v16-task-ledger.json").read_text(encoding="utf-8"))
        regression = json.loads((ROOT / "Data/pt601-v16-regression-evidence.json").read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        return fail(f"phase input unreadable: {error}")

    for marker in (
        "public static func selectableLanguages(",
        "public static func normalizedLanguages(",
        "public class func resourceLanguages(",
        "PTLocalizationCore.selectableLanguages(",
        "PTLanguage.availableLanguages(true)",
    ):
        if marker not in core + service + language + demo:
            return fail(f"language selector contract is missing {marker!r}")
    for marker in (
        "testSelectableLanguagesPreferTheHostInventory",
        "testResourceLanguagesRemainSeparateForStandalonePreview",
        "hostAvailableLanguages: [\"en\", \"ja\", \"km\"]",
    ):
        if marker not in tests:
            return fail(f"language regression test is missing {marker!r}")

    if en_only.get("expectedSelectableLanguages") != ["en"] or en_only.get("expectedResolvedLanguage") != "en":
        return fail("en-only host fixture is invalid")
    if preview.get("resourceLanguages") != ["en", "es", "zh-Hans", "zh-Hant", "zh-HK"]:
        return fail("resource preview fixture does not preserve the five PTools locales")
    if ledger.get("plan") != "PT601-V16-001..003" or regression.get("tagPolicy") != "JAX_DECIDES":
        return fail("V16 handoff metadata is invalid")

    for relative in (
        "PooToolsSource/PToolsLocalization/PTLocalizationCore.swift",
        "PooToolsSource/PToolsLocalization/PTLocalizationService.swift",
        "PooToolsSource/Language/PTLanguage.swift",
    ):
        if subprocess.run(["which", "swiftc"], capture_output=True, text=True, check=False).returncode != 0:
            return blocked("swiftc is unavailable")
        result = subprocess.run(
            ["swiftc", "-parse", "-DSWIFT_PACKAGE", relative],
            cwd=ROOT,
            capture_output=True,
            text=True,
            check=False,
        )
        if result.returncode:
            return fail(f"Swift parser failed for {relative}: {(result.stderr or result.stdout).strip()}")

    print("PASS [PT601_V16_PHASE_C] task=PT601-V16-003 hostSelectableContract=true resourcePreviewSeparate=true enOnlyFixture=true")
    print("NOTE: consumer, Archive, runtime and device evidence remain PENDING_JAX")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
