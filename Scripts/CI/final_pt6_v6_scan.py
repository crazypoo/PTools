#!/usr/bin/env python3
"""Run the PT6-V6 active-source final scan and classify the docs index boundary."""

from __future__ import annotations

import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
RETIRED = (
    "SmartCodable",
    "KakaJSON",
    "PToolsModelLegacySmartCodable",
    "PToolsModelLegacyKakaJSON",
    "PToolsNetworkLegacyAdapters",
    "PTModelLegacySmartCodableFixture",
    "PTModelLegacyKakaJSONFixture",
    "PTModelMixedLegacyFixture",
)
ACTIVE_FILES = (
    "Package.swift",
    "Package.resolved",
    "PooTools.xcodeproj/project.pbxproj",
    "PooTools/PTTestNewModel.swift",
    "PooToolsSource/NetWork/PTNetworkModelBridge.swift",
    "Scripts/module_registry.json",
    "Tests/SPMConsumerFixtures/ProductImportMatrix.json",
    "Tests/SPMConsumerFixtures/Generated/ProductIndex.json",
    "report/current/module_parity.json",
    "report/spm/onepass/manifest.json",
)


def run(command: list[str]) -> tuple[int, str]:
    result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, check=False)
    return result.returncode, (result.stdout + result.stderr).strip()


def main() -> int:
    failures: list[str] = []
    blockers: list[str] = []

    for relative in ACTIVE_FILES:
        path = ROOT / relative
        if not path.is_file():
            failures.append(f"missing active asset: {relative}")
            continue
        text = path.read_text(encoding="utf-8", errors="replace")
        for name in RETIRED:
            if name in text:
                failures.append(f"retired name in active asset: {relative}: {name}")

    for root_name in ("PooTools", "PooToolsSource", "Fixtures", "Tests"):
        root = ROOT / root_name
        if not root.is_dir():
            continue
        for path in root.rglob("*.swift"):
            text = path.read_text(encoding="utf-8", errors="replace")
            if any(f"import {name}" in text for name in ("SmartCodable", "KakaJSON")):
                failures.append(f"retired import: {path.relative_to(ROOT)}")

    checks = (
        [sys.executable, "Scripts/CI/validate_pt6_privacy_contract.py"],
        [sys.executable, "Scripts/Docs/audit_docs.py", "--check"],
        [sys.executable, "Scripts/Example/validate_demo_coverage.py", "--check"],
        [sys.executable, "Scripts/CI/validate_pt6_api_diff_contract.py"],
        [sys.executable, "Scripts/CI/validate_pt6_consumer_release_contract.py"],
    )
    for command in checks:
        code, output = run(command)
        if code != 0:
            detail = output.splitlines()[-1] if output else "failed"
            if "Git index still contains retired Network case paths" in output:
                blockers.append(detail)
            else:
                failures.append(f"{' '.join(command)}: {detail}")

    docs_code, docs_output = run(
        [sys.executable, "Scripts/CI/validate_pt6_docs_path_case.py", "--strict-index"]
    )
    if docs_code != 0:
        first = docs_output.splitlines()[0] if docs_output else "docs case/index gate failed"
        if "legacy Docs/ paths remain in the Git index" in docs_output:
            blockers.append(first)
        else:
            failures.append(first)

    if failures:
        for failure in failures:
            print(f"FAIL [PT6_V6_FINAL_SCAN] {failure}", file=sys.stderr)
        return 1
    if blockers:
        for blocker in blockers:
            print(f"BLOCKED_ENV [PT6_V6_FINAL_SCAN] {blocker}", file=sys.stderr)
        print("PASS [PT6_V6_FINAL_SCAN] active-source-and-release-assets=clean docs-index=blocked-env")
        return 2
    print("PASS [PT6_V6_FINAL_SCAN] active-source-and-release-assets=clean docs-index=clean")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
