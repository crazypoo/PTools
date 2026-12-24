#!/usr/bin/env python3
# English: Validate the D02 historical naming migration contract.
# Español: Valida el contrato de migración de nombres históricos D02.
# 中文：验证 D02 历史命名迁移契约。

from __future__ import annotations

from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]

MIGRATIONS = {
    "gobalUrl": "globalURL",
    "socketGobalUrl": "socketGlobalURL",
    "GobalNavControl": "globalNavControl",
    "gobalWebImageLoadOption": "webImageLoadOptions",
    "heightlightColor": "highlightColor",
    "netRequsetTime": "requestTimeout",
    "downloadRequsetTime": "downloadRequestTimeout",
    "downloadEndTime": "resourceTimeout",
    "networkCacheEXPTime": "networkCacheExpiration",
    "networkDudupOption": "networkDedupOption",
}

ALLOWED_SOURCE_LINES = {
    "gobalUrl": [("PooToolsSource/NetWork/Network.swift", "func gobalUrl")],
    "socketGobalUrl": [("PooToolsSource/NetWork/Network.swift", "func socketGobalUrl")],
    "GobalNavControl": [("PooToolsSource/Base/PTBaseNavControl.swift", "func GobalNavControl")],
    "gobalWebImageLoadOption": [
        ("PooToolsSource/Base/PTAppBaseConfig.swift", "func gobalWebImageLoadOption"),
        ("PooToolsSource/Debug/PTDevFunction.swift", "func gobalWebImageLoadOption"),
    ],
    "heightlightColor": [
        ("PooToolsSource/ActionsheetAndAlert/PTActionSheetController.swift", "var heightlightColor"),
        ("PooToolsSource/ActionsheetAndAlert/PTActionSheetController.swift", "heightlightColor: UIColor"),
        ("PooToolsSource/ActionsheetAndAlert/PTActionSheetController.swift", "highlightColor: heightlightColor"),
    ],
    "netRequsetTime": [("PooToolsSource/NetWork/NetworkTypes.swift", "var netRequsetTime")],
    "downloadRequsetTime": [("PooToolsSource/NetWork/NetworkTypes.swift", "var downloadRequsetTime")],
    "downloadEndTime": [("PooToolsSource/NetWork/NetworkTypes.swift", "var downloadEndTime")],
    "networkCacheEXPTime": [("PooToolsSource/NetWork/NetworkTypes.swift", "var networkCacheEXPTime")],
    "networkDudupOption": [("PooToolsSource/NetWork/NetworkTypes.swift", "var networkDudupOption")],
}


def swift_files(root: Path) -> list[Path]:
    if not root.exists():
        return []
    return sorted(root.rglob("*.swift"))


def main() -> int:
    failures: list[str] = []
    source_files = swift_files(ROOT / "PooToolsSource")
    consumer_files = swift_files(ROOT / "PooTools") + swift_files(ROOT / "Tests") + swift_files(ROOT / "Macros")

    removed_legacy = 0
    for legacy, canonical in MIGRATIONS.items():
        source_hits: list[tuple[str, int, str]] = []
        for path in source_files:
            for line_number, line in enumerate(path.read_text(errors="ignore").splitlines(), 1):
                if legacy in line:
                    source_hits.append((path.relative_to(ROOT).as_posix(), line_number, line.strip()))
        allowed = ALLOWED_SOURCE_LINES[legacy]
        for path, line_number, line in source_hits:
            if not any(path == expected_path and needle in line for expected_path, needle in allowed):
                failures.append(f"{legacy} has an unapproved source reference at {path}:{line_number}: {line}")
        # PT6-V3 removes the historical spelling instead of retaining a public
        # wrapper.  Absence is therefore the expected 6.0 closure state.
        if not source_hits:
            removed_legacy += 1

        canonical_hits = []
        for path in source_files:
            text = path.read_text(errors="ignore")
            if canonical in text:
                canonical_hits.append(path.relative_to(ROOT).as_posix())
        if not canonical_hits:
            failures.append(f"{legacy} has no canonical replacement evidence for {canonical}")

    for path in consumer_files:
        text = path.read_text(errors="ignore")
        for legacy in MIGRATIONS:
            if legacy in text:
                failures.append(f"legacy name {legacy} remains in consumer file {path.relative_to(ROOT)}")

    action_sheet = (ROOT / "PooToolsSource/ActionsheetAndAlert/PTActionSheetController.swift").read_text(errors="ignore")
    if "highlightColor: UIColor = .systemGray4" not in action_sheet:
        failures.append("PTActionSheetItem canonical highlightColor initializer is missing")
    if "public var highlightColor" not in action_sheet:
        failures.append("PTActionSheetItem canonical highlightColor property is missing")

    if failures:
        for failure in failures:
            print(f"FAIL [DEPRECATED_D02_NAMING] {failure}")
        return 1

    print(f"PASS [DEPRECATED_D02_NAMING] migrations={len(MIGRATIONS)} removed_legacy={removed_legacy} canonical_replacements=true")
    print("NOTE: PT6-V3 treats retired spellings as absent; no public compatibility wrapper is retained")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
