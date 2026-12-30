#!/usr/bin/env python3
"""Validate the active PT6 V6 boundary without running an iOS/device build."""

from __future__ import annotations

import json
import re
import subprocess
import argparse
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
RETIRED_NAMES = (
    "SmartCodable",
    "KakaJSON",
    "PToolsModelLegacySmartCodable",
    "PToolsModelLegacyKakaJSON",
    "PToolsNetworkLegacyAdapters",
    "PTModelLegacySmartCodableFixture",
    "PTModelLegacyKakaJSONFixture",
    "PTModelMixedLegacyFixture",
    "PooToolsNetWork",
)


def run(command: list[str]) -> tuple[int, str]:
    result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, check=False)
    return result.returncode, (result.stdout + result.stderr).strip()


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Validate the PT6 V6 contract against an explicitly selected release version."
    )
    parser.add_argument(
        "--expected-version",
        default="6.0.1",
        help="release version to assert; the historical default remains 6.0.1",
    )
    args = parser.parse_args()

    failures: list[str] = []
    current_version = (ROOT / "VERSION").read_text(encoding="utf-8").strip()
    if current_version != args.expected_version:
        failures.append(
            f"VERSION must be the explicitly selected release {args.expected_version}, "
            f"got {current_version}"
        )

    package = (ROOT / "Package.swift").read_text(encoding="utf-8", errors="replace")
    project = (ROOT / "PooTools.xcodeproj/project.pbxproj").read_text(encoding="utf-8", errors="replace")
    active_files = [
        ROOT / "Package.swift",
        ROOT / "Package.resolved",
        ROOT / "PooTools.xcodeproj/project.pbxproj",
        ROOT / "PooTools/PTTestNewModel.swift",
        ROOT / "PooToolsSource/NetWork/PTNetworkModelBridge.swift",
        ROOT / "Scripts/module_registry.json",
        ROOT / "Tests/SPMConsumerFixtures/ProductImportMatrix.json",
        ROOT / "Tests/SPMConsumerFixtures/Generated/ProductIndex.json",
    ]
    for path in active_files:
        if not path.is_file():
            failures.append(f"missing V6 active asset: {path.relative_to(ROOT)}")
            continue
        text = path.read_text(encoding="utf-8", errors="replace")
        for name in RETIRED_NAMES:
            if name in text:
                failures.append(f"retired name remains in active asset {path.relative_to(ROOT)}: {name}")

    if "PooToolsNetwork" not in package:
        failures.append("canonical PooToolsNetwork product is missing")
    if "PToolsModelCore" not in package or "PToolsNetworkModelCore" not in package:
        failures.append("canonical PTModel/NetworkModelCore products are missing")
    if "PTNetworkLegacyAdapters.swift" in package:
        failures.append("legacy Network adapter source remains registered")
    if "SmartCodable" in project:
        failures.append("Demo Xcode project still links SmartCodable")

    forbidden_imports: list[str] = []
    for root in (ROOT / "PooTools", ROOT / "PooToolsSource", ROOT / "Fixtures", ROOT / "Tests"):
        if not root.is_dir():
            continue
        for path in root.rglob("*.swift"):
            text = path.read_text(encoding="utf-8", errors="replace")
            if re.search(r"^\s*import\s+(SmartCodable|KakaJSON|PToolsModelLegacy|PToolsNetworkLegacy)", text, re.MULTILINE):
                forbidden_imports.append(str(path.relative_to(ROOT)))
    if forbidden_imports:
        failures.append("retired codec imports remain: " + ", ".join(sorted(forbidden_imports)))

    matrix = ROOT / "Tests/SPMConsumerFixtures/ProductImportMatrix.json"
    if matrix.is_file():
        payload = json.loads(matrix.read_text(encoding="utf-8"))
        products = {item.get("product") for item in payload.get("products", [])}
        if "PooToolsNetwork" not in products:
            failures.append("consumer matrix lacks canonical PooToolsNetwork")
        if products & set(RETIRED_NAMES):
            failures.append("consumer matrix contains retired products")
    else:
        failures.append("consumer ProductImportMatrix is missing")

    capability = ROOT / "docs/PT6/PT6_V6_PTMODEL_CAPABILITY_MATRIX.md"
    if not capability.is_file() or "NO_CHANGE_VERIFIED" not in capability.read_text(encoding="utf-8"):
        failures.append("PTModel V6 capability matrix is missing or incomplete")

    privacy_code, privacy_output = run([sys.executable, "Scripts/CI/validate_pt6_privacy_contract.py"])
    if privacy_code != 0:
        failures.append("privacy contract failed: " + privacy_output.splitlines()[-1] if privacy_output else "privacy contract failed")

    docs_code, docs_output = run([sys.executable, "Scripts/CI/validate_pt6_docs_path_case.py", "--strict-index"])
    if docs_code != 0:
        failures.append("docs case/index gate: " + docs_output.splitlines()[0] if docs_output else "docs case/index gate failed")

    if failures:
        for failure in failures:
            print(f"FAIL [PT6_V6_CONTRACT] {failure}", file=sys.stderr)
        return 1

    print(
        f"PASS [PT6_V6_CONTRACT] version={current_version} expected={args.expected_version} "
        "native-ptmodel=closed legacy-codecs=removed canonical-network=closed"
    )
    print("NOTE: Xcode consumer builds and real-device evidence remain with Jax")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
