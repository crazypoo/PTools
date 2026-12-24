#!/usr/bin/env python3
"""Validate the active PTools 6.0.0 P0 release boundary."""

from __future__ import annotations

import json
import re
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
OVERLAP = {"Alamofire", "CryptoSwift", "IQKeyboardToolbarManager", "SmartCodable", "SnapKit"}
RETIRED_LIVE_NAMES = {
    "PooToolsNetWork", "PooToolsDataEncrypt", "PTDataEncryption", "PooTools.podspec",
    "POOTOOLS_COCOAPODS",
}


def run(command: list[str]) -> tuple[int, str]:
    result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True)
    return result.returncode, (result.stdout + result.stderr).strip()


def pod_names() -> set[str]:
    names: set[str] = set()
    in_pods = False
    for line in (ROOT / "Podfile.lock").read_text(encoding="utf-8", errors="replace").splitlines():
        if line == "PODS:":
            in_pods = True
            continue
        if in_pods and line and not line.startswith(" "):
            break
        if in_pods:
            match = re.match(r"^  - ([A-Za-z0-9_]+)(?:\s|$)", line)
            if match:
                names.add(match.group(1))
    return names


def main() -> int:
    failures: list[str] = []
    version = (ROOT / "VERSION").read_text(encoding="utf-8").strip()
    package = (ROOT / "Package.swift").read_text(encoding="utf-8", errors="replace")
    project = (ROOT / "PooTools.xcodeproj/project.pbxproj").read_text(encoding="utf-8", errors="replace")
    podfile = (ROOT / "Podfile").read_text(encoding="utf-8", errors="replace")

    if version != "6.0.0":
        failures.append(f"VERSION is {version}, expected 6.0.0")
    if ".iOS(.v17)" not in package:
        failures.append("Package.swift does not declare iOS 17 as the minimum platform")
    if "PooToolsNetwork" not in package:
        failures.append("canonical PooToolsNetwork product is missing")
    if "PooToolsNetWork" in package or "PooToolsNetWork" in project:
        failures.append("retired PooToolsNetWork spelling remains in active Package/Xcode project")
    if "PooTools.podspec" in package or (ROOT / "PooTools.podspec").exists():
        failures.append("PooTools podspec remains in the active distribution")
    if "POOTOOLS_COCOAPODS" in package or "POOTOOLS_COCOAPODS" in project:
        failures.append("POOTOOLS_COCOAPODS remains in the active distribution")
    for name in ("PooToolsDataEncrypt", "PTDataEncryption"):
        if re.search(rf"\b{re.escape(name)}\b", package):
            failures.append(f"retired security product/symbol remains in Package.swift: {name}")

    overlap = sorted(pod_names() & OVERLAP)
    if overlap:
        failures.append(f"SPM/Pod overlap is non-zero: {overlap}")
    for dependency in sorted(OVERLAP):
        if re.search(rf"^\s*pod\s+['\"]{re.escape(dependency)}['\"]", podfile, re.MULTILINE):
            failures.append(f"Podfile still declares SPM-owned dependency: {dependency}")

    required_files = (
        "docs/PT6/PT6_P0_SECURITY_CONTRACT.md",
        "Tests/PToolsSecurityTests/PTSecurityTests.swift",
        "Scripts/CI/validate_pt6_demo_direct_dependencies.py",
        "Scripts/CI/validate_pt6_consumer_negative_contract.py",
        "Tests/SPMConsumerFixtures/NegativeContracts.json",
    )
    for relative in required_files:
        if not (ROOT / relative).is_file():
            failures.append(f"missing P0 artifact: {relative}")

    for command in (
        [sys.executable, str(ROOT / "Scripts/CI/validate_pt6_docs_path_case.py")],
        [sys.executable, str(ROOT / "Scripts/CI/validate_pt6_demo_direct_dependencies.py")],
        [sys.executable, str(ROOT / "Scripts/CI/validate_pt6_consumer_negative_contract.py")],
    ):
        code, output = run(command)
        if code != 0:
            failures.append(output or "P0 companion validator failed")

    privacy = ROOT / "PooToolsSource/Resource/PrivacyInfo.xcprivacy"
    device_privacy = ROOT / "PooToolsSource/PToolsDevice/PrivacyInfo.xcprivacy"
    if not privacy.is_file() or not device_privacy.is_file():
        failures.append("required privacy manifests are missing")
    if "85F4.1" not in device_privacy.read_text(encoding="utf-8", errors="replace") if device_privacy.is_file() else True:
        failures.append("PToolsDevice privacy manifest does not contain 85F4.1")

    if failures:
        for failure in failures:
            print(f"FAIL [PT6_P0_CONTRACT] {failure}", file=sys.stderr)
        return 1

    try:
        manifest = json.loads((ROOT / "report/spm/onepass/manifest.json").read_text(encoding="utf-8"))
        products = len(manifest.get("products", []))
        targets = len(manifest.get("targets", []))
    except (OSError, ValueError):
        products = targets = 0
    print(f"PASS [PT6_P0_CONTRACT] version=6.0.0 products={products} targets={targets} pod_spm_overlap=0")
    print("NOTE: simulator/consumer builds and real-device validation remain separate evidence")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
