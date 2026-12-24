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
    "Scripts/CI/generate_pt6_p0_status.py",
    "Scripts/CI/run_pt6_p0_gates.py",
    "Scripts/CI/generate_pt6_api_diff_evidence.py",
    "Scripts/CI/validate_pt6_p0_contract.py",
    "Scripts/CI/validate_pt6_demo_direct_dependencies.py",
    "Scripts/CI/validate_pt6_v3_contract.py",
    "Scripts/CI/validate_pt6_docs_path_case.py",
    "Scripts/Example/validate_demo_coverage.py",
    "Data/demo-registry.yml",
    "PooTools/PTDemoCatalog.swift",
    "docs/dependencies/THIRD_PARTY_NOTICES.md",
    "docs/guides/MODULES.md",
    "docs/guides/EXAMPLE.md",
    "docs/migration/MIGRATION_6.md",
    "docs/PT6/PT6_PRIVACY_SECURITY_EVIDENCE.md",
    "docs/PT6/PT6_SPM_PRODUCT_IMPORT_MATRIX_6.md",
    "docs/PT6/PT6_EXAMPLE_HOST_BOUNDARY.md",
    "docs/PT6/PT6_DOCUMENTATION_MIGRATION_AUDIT.md",
    "docs/PT6/PT6_001_200_IMPLEMENTATION_STATUS.md",
    "docs/PT6/PT6_V3_001_060_IMPLEMENTATION_STATUS.md",
    "docs/PT6/PT6_P0_SECURITY_CONTRACT.md",
    "docs/PT6/PT6_P0_001_040_IMPLEMENTATION_STATUS.md",
    "Data/pt6-v3-status.json",
    "Data/pt6-p0-status.json",
    "Data/pt6-p0-baseline.json",
    "report/current/public_api.json",
    "report/current/public_api.md",
    "report/spm/onepass/manifest.json",
    "report/spm/onepass/product_import_map.json",
    "Tests/SPMConsumerFixtures/ProductImportMatrix.json",
    "Tests/Fixtures/PT6DocsPathCase/expected.json",
    "report/docs/PT6_DOCS_PATH_MIGRATION.json",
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
    migration = read("docs/migration/MIGRATION_6.md")
    matrix = read("docs/PT6/PT6_SPM_PRODUCT_IMPORT_MATRIX_6.md")
    host = read("docs/PT6/PT6_EXAMPLE_HOST_BOUNDARY.md")
    privacy = read("docs/PT6/PT6_PRIVACY_SECURITY_EVIDENCE.md")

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
        ("report/spm/onepass/manifest.json", "dynamic manifest snapshot"),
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
        p0_status = load_json("Data/pt6-p0-status.json")
        docs_migration = load_json("report/docs/PT6_DOCS_PATH_MIGRATION.json")
    except (OSError, json.JSONDecodeError) as error:
        failures.append(f"JSON source-of-truth parse error: {error}")
    else:
        if not module_registry.get("modules"):
            failures.append("module registry has no modules")
        if not dependency_freeze.get("decisions"):
            failures.append("dependency freeze has no decisions")
        if public_api_freeze.get("baseline") != "report/current/public_api.json":
            failures.append("public API freeze does not point to current report")
        product_count = len(manifest.get("products", []))
        target_count = len(manifest.get("targets", []))
        if product_count == 0 or target_count == 0:
            failures.append("one-pass SwiftPM manifest snapshot is empty")
        if len(product_imports) != product_count or len(fixture.get("products", [])) != product_count:
            failures.append("product/import fixture snapshot does not match the current manifest")
        if "len(report/spm/onepass/manifest.json.products)" not in matrix or "len(report/spm/onepass/manifest.json.targets)" not in matrix:
            failures.append("SPM matrix does not declare dynamic manifest product/target derivation")
        if len(yd1688.get("entries", [])) == 0:
            failures.append("YD1688 mapping snapshot is empty")
        if demo.get("failures") or demo.get("missing"):
            failures.append("Demo coverage report contains failures or missing modules")
        tasks = v3_status.get("tasks", [])
        if v3_status.get("plan") != "PT6-V3-001..060" or v3_status.get("version") != "6.0.0":
            failures.append("PT6 V3 status ledger has the wrong plan or version")
        task_ids = {item.get("id") for item in tasks}
        expected_task_ids = {f"PT6-V3-{index:03d}" for index in range(1, 61)}
        if task_ids != expected_task_ids:
            failures.append("PT6 V3 status ledger does not contain the declared task range")
        if len(tasks) != len(expected_task_ids):
            failures.append("PT6 V3 status ledger task count does not match the declared task range")
        if v3_status.get("implementation", {}).get("total") != len(tasks):
            failures.append("PT6 V3 status ledger total is not derived from its task list")
        if v3_status.get("implementation", {}).get("codeDone") != sum(
            item.get("implementationStatus") == "CODE_DONE" for item in tasks
        ):
            failures.append("PT6 V3 status ledger codeDone count does not match task statuses")
        p0_tasks = p0_status.get("tasks", [])
        if p0_status.get("plan") != "PT6-P0-001..040" or len(p0_tasks) != 40:
            failures.append("PT6 P0 status ledger does not contain the declared 40-task range")
        if docs_migration.get("conflictCount", 1) != 0:
            failures.append("documentation path migration contains content conflicts")

    docs_case_guard = ROOT / "Scripts/CI/validate_pt6_docs_path_case.py"
    if docs_case_guard.is_file():
        import subprocess

        result = subprocess.run(
            [sys.executable, str(docs_case_guard)],
            cwd=ROOT,
            text=True,
            capture_output=True,
        )
        if result.returncode != 0:
            failures.append("documentation path/case guard failed: " + result.stdout.strip())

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

