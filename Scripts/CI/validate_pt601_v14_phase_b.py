#!/usr/bin/env python3
"""Static and deterministic gate for PT601-V14 Phase B (006..010)."""

from __future__ import annotations

import json
import re
import shutil
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def fail(message: str) -> int:
    print(f"FAIL [PT601_V14_PHASE_B] {message}", file=sys.stderr)
    return 1


def read(relative: str) -> str:
    return (ROOT / relative).read_text(encoding="utf-8")


def main() -> int:
    try:
        service = read("PooToolsSource/PToolsLocalization/PTLocalizationService.swift")
        core = read("PooToolsSource/PToolsLocalization/PTLocalizationCore.swift")
        language = read("PooToolsSource/Language/PTLanguage.swift")
        demo = read("PooTools/PTDemoCatalog.swift")
        tests = read("Tests/PToolsLocalizationTests/PTLocalizationTests.swift")
        ledger = json.loads((ROOT / "Data/pt601-v14-task-ledger.json").read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        return fail(f"phase input unreadable: {error}")

    phase_tasks = [task for task in ledger.get("tasks", []) if task.get("phase") == "B"]
    if [task.get("id") for task in phase_tasks] != [f"PT601-V14-{number:03d}" for number in range(6, 11)]:
        return fail("Phase B task IDs are incomplete or out of order")
    if any(task.get("sourceStatus") not in {"CODE_DONE", "NO_CHANGE_VERIFIED"} for task in phase_tasks):
        return fail("Phase B source tasks are not all closed")

    for marker in (
        "public protocol PTLocalizationPersistence: Sendable",
        "PTUserDefaultsLocalizationPersistence",
        "MyAppLanguage",
        "persistence.saveLanguage(resolved)",
        "public func formattedArguments(",
        "snapshot: PTLocalizationSnapshot",
        "missingSentinel",
    ):
        if marker not in service:
            return fail(f"localization service missing {marker!r}")
    if "if value == key" in service or "catalogValue == key" in service:
        return fail("localization service still uses key equality as its primary missing test")

    for marker in (
        "let script = components.dropFirst().first(where:",
        "region == \"TW\"",
        "preferred = [\"zh-Hant\", \"zh-HK\"]",
        "preferred = [\"zh-Hans\"]",
    ):
        if marker not in core:
            return fail(f"Chinese locale policy missing {marker!r}")

    package_block = re.search(r"public var language: String \{(?P<body>.*?)\n    \}\n\n    /// 当前选中语言", language, re.DOTALL)
    if package_block is None:
        return fail("PTLanguage language property is missing")
    body = package_block.group("body")
    if "PTLocalizationService.shared.snapshot.language" not in body:
        return fail("SwiftPM language getter does not read the canonical service snapshot")
    if "PTCoreUserDefaultsWrapper.shared.AppLanguage" in body.split("#else", 1)[0]:
        return fail("SwiftPM language getter still reads legacy storage directly")
    for marker in ("latestPostedRevision", "revision > Self.latestPostedRevision", "lastRevision", "revision > self.lastRevision"):
        if marker not in language:
            return fail(f"language notification generation guard missing {marker!r}")
    if "PTLanguage.share.language = requested" not in demo:
        return fail("localization Demo still commits the service directly instead of using PTLanguage")

    for marker in (
        "MemoryPersistence",
        "testInjectedPersistenceIsLoadedAndCommittedWithSnapshot",
        "testServiceDoesNotTreatAKeyEqualTranslationAsMissing",
        "zh-Hant-TW",
    ):
        if marker not in tests:
            return fail(f"localization consumer regression fixture missing {marker!r}")

    if shutil.which("swiftc") is None:
        print("BLOCKED_ENV [PT601_V14_PHASE_B] swiftc is unavailable", file=sys.stderr)
        return 78
    try:
        parse_result = subprocess.run(
            ["swiftc", "-parse", "PooToolsSource/Language/PTLanguage.swift"],
            cwd=ROOT,
            capture_output=True,
            text=True,
            check=False,
        )
    except OSError as error:
        print(f"BLOCKED_ENV [PT601_V14_PHASE_B] swiftc invocation unavailable: {error}", file=sys.stderr)
        return 78
    if parse_result.returncode:
        return fail("PTLanguage parser failed: " + (parse_result.stderr or parse_result.stdout).strip())
    print("PASS [PT601_V14_PHASE_B] tasks=5 stateOwner=PTLocalizationService persistence=injectable locale=script-aware notification=revision-guarded")
    print("NOTE: SwiftPM/Xcode consumer, Archive, runtime and device evidence remain PENDING_JAX")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
