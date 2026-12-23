#!/usr/bin/env python3
"""Validate the PT6-141...PT6-170 documentation and migration contract.

This gate checks committed source-of-truth artifacts and explicitly does not
pretend that the full historical docs audit or an iOS host build has passed.
Those are reported in the PT6 audit document as separate release evidence.
"""

from __future__ import annotations

import json
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


REQUIRED_FILES = [
    "VERSION",
    "README.md",
    "CHANGELOG.md",
    "ROADMAP.md",
    "Package.swift",
    "Package.resolved",
    "LICENSE",
    "Scripts/module_registry.json",
    "Scripts/dependency_freeze.json",
    "Scripts/public_api_freeze.json",
    "Scripts/CI/yd1688_spm_products.json",
    "Scripts/CI/generate_pt6_v3_status.py",
    "Scripts/CI/validate_pt6_v3_contract.py",
    "Scripts/Example/validate_demo_coverage.py",
    "Data/demo-registry.yml",
    "PooTools/PTDemoCatalog.swift",
    "Docs/dependencies/THIRD_PARTY_NOTICES.md",
    "Docs/guides/MODULES.md",
    "Docs/guides/EXAMPLE.md",
    "Docs/Migration/MIGRATION_6.md",
    "Docs/PT6/PT6_PRIVACY_SECURITY_EVIDENCE.md",
    "Docs/PT6/PT6_SPM_PRODUCT_IMPORT_MATRIX_6.md",
    "Docs/PT6/PT6_EXAMPLE_HOST_BOUNDARY.md",
    "Docs/PT6/PT6_DOCUMENTATION_MIGRATION_AUDIT.md",
    "Docs/PT6/PT6_001_200_IMPLEMENTATION_STATUS.md",
    "Docs/PT6/PT6_V3_001_060_IMPLEMENTATION_STATUS.md",
    "Data/pt6-v3-status.json",
    "report/current/public_api.json",
    "report/current/public_api.md",
    "report/spm/onepass/manifest.json",
    "report/spm/onepass/product_import_map.json",
    "Tests/SPMConsumerFixtures/ProductImportMatrix.json",
    "report/example/DEMO_COVERAGE.json",
    "docs/index/README.zh-Hans.md",
    "docs/index/README.en.md",
    "docs/index/README.es.md",
    "docs/index/MODULES.zh-Hans.md",
    "docs/index/MODULES.en.md",
    "docs/index/MODULES.es.md",
]


def read(relative: str) -> str:
    return (ROOT / relative).read_text(encoding="utf-8", errors="replace")


def load_json(relative: str):
    return json.loads(read(relative))


def main() -> int:
    failures: list[str] = []
    for relative in REQUIRED_FILES:
        if not (ROOT / relative).is_file():
            failures.append(f"missing required PT6 artifact: {relative}")

    if failures:
        print("\n".join(f"FAIL: {item}" for item in failures), file=sys.stderr)
        return 1

    version = read("VERSION").strip()
    readme = read("README.md")
    changelog = read("CHANGELOG.md")
    roadmap = read("ROADMAP.md")
    migration = read("Docs/Migration/MIGRATION_6.md")
    matrix = read("Docs/PT6/PT6_SPM_PRODUCT_IMPORT_MATRIX_6.md")
    host = read("Docs/PT6/PT6_EXAMPLE_HOST_BOUNDARY.md")
    privacy = read("Docs/PT6/PT6_PRIVACY_SECURITY_EVIDENCE.md")

    if version not in readme or version not in roadmap or version not in changelog:
        failures.append(f"VERSION {version} is not referenced by README/ROADMAP/CHANGELOG")
    for needle, label in [
        ("6.0", "6.0 migration marker"),
        ("Swift Package Manager", "SwiftPM install guidance"),
        ("5.69", "5.69 compatibility guidance"),
    ]:
        if needle not in readme:
            failures.append(f"README missing {label}")
    for needle, label in [
        ("SwiftPM-only", "SwiftPM-only mainline rule"),
        ("行为变化", "migration behavior table"),
        ("5.69", "5.69 maintenance line"),
    ]:
        if needle not in migration:
            failures.append(f"MIGRATION_6 missing {label}")
    for needle, label in [
        ("173", "product snapshot"),
        ("211", "target snapshot"),
        ("44 / 44", "YD1688 mapping snapshot"),
        ("not_run", "consumer not-run semantics"),
    ]:
        if needle not in matrix:
            failures.append(f"SPM matrix missing {label}")
    for needle, label in [
        ("Data/demo-registry.yml", "demo source of truth"),
        ("local fake data", "local fake data policy"),
        ("extension", "extension host boundary"),
    ]:
        if needle not in host:
            failures.append(f"Example host document missing {label}")
    for needle, label in [
        ("PToolsDevice", "standalone privacy owner"),
        ("85F4.1", "DiskSpace reason"),
        ("NSAllowsArbitraryLoads", "ATS host boundary"),
        ("PTNetworkRedactor", "debug redaction evidence"),
    ]:
        if needle not in privacy:
            failures.append(f"privacy evidence missing {label}")

    try:
        module_registry = load_json("Scripts/module_registry.json")
        dependency_freeze = load_json("Scripts/dependency_freeze.json")
        public_api_freeze = load_json("Scripts/public_api_freeze.json")
        yd1688 = load_json("Scripts/CI/yd1688_spm_products.json")
        manifest = load_json("report/spm/onepass/manifest.json")
        product_imports = load_json("report/spm/onepass/product_import_map.json")
        fixture = load_json("Tests/SPMConsumerFixtures/ProductImportMatrix.json")
        demo = load_json("report/example/DEMO_COVERAGE.json")
        v3_status = load_json("Data/pt6-v3-status.json")
    except (OSError, json.JSONDecodeError) as error:
        failures.append(f"JSON source-of-truth parse error: {error}")
    else:
        if not module_registry.get("modules"):
            failures.append("module registry has no modules")
        if not dependency_freeze.get("decisions"):
            failures.append("dependency freeze has no decisions")
        if public_api_freeze.get("baseline") != "report/current/public_api.json":
            failures.append("public API freeze does not point to current report")
        if len(manifest.get("products", [])) != 173 or len(manifest.get("targets", [])) != 211:
            failures.append("one-pass SwiftPM manifest snapshot is not 173 products / 211 targets")
        if len(product_imports) != 173 or len(fixture.get("products", [])) != 173:
            failures.append("product/import fixture snapshot is not 173 entries")
        if len(yd1688.get("entries", [])) != 44:
            failures.append("YD1688 mapping snapshot is not 44 entries")
        if demo.get("failures") or demo.get("missing"):
            failures.append("Demo coverage report contains failures or missing modules")
        tasks = v3_status.get("tasks", [])
        if v3_status.get("plan") != "PT6-V3-001..060" or v3_status.get("version") != "6.0.0":
            failures.append("PT6 V3 status ledger has the wrong plan or version")
        if len(tasks) != 60 or {item.get("id") for item in tasks} != {f"PT6-V3-{index:03d}" for index in range(1, 61)}:
            failures.append("PT6 V3 status ledger must contain exactly PT6-V3-001..060")
        if sum(item.get("implementationStatus") == "CODE_DONE" for item in tasks) != 60:
            failures.append("PT6 V3 status ledger does not report 60 code_done tasks")

    package = read("Package.swift")
    default_product = re.search(
        r'(?m)^\s*\.library\(name:\s*"ptools",\s*targets:\s*\["ptools"\]\)',
        package,
    )
    if not default_product:
        failures.append("default ptools product ownership is not explicit")

    info = read("PooTools/PooTools-Info.plist")
    if "<key>NSAllowsArbitraryLoads</key>\n\t\t<false/>" not in info:
        failures.append("Example ATS policy is not explicitly false")
    if "NSExceptionDomains" in info:
        failures.append("empty or implicit ATS exception domains remain")

    privacy_manifest = ROOT / "PooToolsSource/Resource/PrivacyInfo.xcprivacy"
    try:
        ET.parse(privacy_manifest)
    except (OSError, ET.ParseError) as error:
        failures.append(f"umbrella privacy manifest is not valid XML: {error}")

    if failures:
        print("\n".join(f"FAIL: {item}" for item in failures), file=sys.stderr)
        return 1
    print("PASS: PT6 documentation, migration and host-boundary static contract")
    print("NOTE: full historical docs audit and iOS consumer/archive evidence remain separate release gates")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

