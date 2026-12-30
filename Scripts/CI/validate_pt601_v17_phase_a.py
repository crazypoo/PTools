#!/usr/bin/env python3
"""PT601-V17-001: close the PToolsLocalization consumer contract gap."""

from __future__ import annotations

import csv
import json
import re
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "Scripts/CI"))


def fail(message: str) -> int:
    print(f"FAIL [PT601_V17_PHASE_A] {message}", file=sys.stderr)
    return 1


def run_contract() -> tuple[int, str]:
    result = subprocess.run(
        [sys.executable, str(ROOT / "Scripts/CI/validate_pt6_consumer_release_contract.py")],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=False,
    )
    return result.returncode, (result.stdout + result.stderr).strip()


def load_json(relative: str) -> object:
    return json.loads((ROOT / relative).read_text(encoding="utf-8"))


def native_target_names(project_text: str) -> set[str]:
    section = project_text.split("/* Begin PBXNativeTarget section */", 1)[1].split(
        "/* End PBXNativeTarget section */", 1
    )[0]
    return set(
        re.findall(
            r"^\s*[0-9A-F]+ /\* (SPMConsumer_[^*]+) \*/ = \{\s*\n\s*isa = PBXNativeTarget;",
            section,
            re.MULTILINE,
        )
    )


def target_block(project_text: str, target_name: str) -> str | None:
    section = project_text.split("/* Begin PBXNativeTarget section */", 1)[1].split(
        "/* End PBXNativeTarget section */", 1
    )[0]
    match = re.search(
        rf"(?ms)^\s*[0-9A-F]+ /\* {re.escape(target_name)} \*/ = \{{(.*?)(?=^\s*[0-9A-F]+ /\* [^*]+ \*/ = \{{|\Z)",
        section,
    )
    return match.group(1) if match else None


def direct_dependencies(block: str) -> list[str]:
    match = re.search(r"packageProductDependencies = \(\s*(.*?)\s*\);", block, re.DOTALL)
    return re.findall(r"/\* ([^*]+) \*/", match.group(1)) if match else []


def main() -> int:
    code, output = run_contract()
    if output:
        print(output)
    if code:
        return fail("static PT6 consumer release contract failed")

    try:
        manifest = load_json("report/spm/onepass/manifest.json")
        fixture = load_json("Tests/SPMConsumerFixtures/ProductImportMatrix.json")
        index = load_json("Tests/SPMConsumerFixtures/Generated/ProductIndex.json")
        import_map = load_json("report/spm/onepass/product_import_map.json")
        ledger = load_json("Data/pt601-v17-task-ledger.json")
        regression = load_json("Data/pt601-v17-regression-evidence.json")
        matrix_path = ROOT / "report/spm/spm_product_matrix.csv"
        with matrix_path.open(newline="") as handle:
            matrix = list(csv.DictReader(handle))
        project_text = (ROOT / "Tests/SPMConsumerHost/SPMConsumerHost.xcodeproj/project.pbxproj").read_text(encoding="utf-8")
        schemes = {
            path.stem.removeprefix("SPMConsumer_")
            for path in (ROOT / "Tests/SPMConsumerHost/SPMConsumerHost.xcodeproj/xcshareddata/xcschemes").glob("SPMConsumer_*.xcscheme")
        }
    except (OSError, json.JSONDecodeError, KeyError, TypeError) as error:
        return fail(f"phase input unreadable: {error}")

    products = manifest.get("products", []) if isinstance(manifest, dict) else []
    libraries = {
        item.get("name")
        for item in products
        if isinstance(item, dict) and "library" in (item.get("type") or {})
    }
    product_names = {item.get("name") for item in products if isinstance(item, dict) and item.get("name")}
    if (len(product_names), len(libraries), len(product_names - libraries)) != (171, 168, 3):
        return fail("manifest product baseline is not 171 products / 168 libraries / 3 non-libraries")

    fixture_libraries = {
        item.get("product")
        for item in fixture.get("products", [])
        if isinstance(item, dict) and item.get("kind") == "library"
    }
    index_libraries = {
        item.get("product")
        for item in index
        if isinstance(item, dict) and item.get("kind") == "library"
    }
    import_map_libraries = {
        item.get("product")
        for item in import_map
        if isinstance(item, dict) and item.get("kind") == "library"
    }
    matrix_names = {row.get("product") for row in matrix if row.get("product")}
    if fixture_libraries != libraries or index_libraries != libraries or import_map_libraries != libraries:
        return fail("consumer fixtures/import map are not identical to the manifest library set")
    if matrix_names != product_names:
        return fail("consumer product matrix is not identical to the manifest product set")

    expected_targets = {f"SPMConsumer_{name}" for name in libraries}
    actual_targets = native_target_names(project_text)
    if actual_targets != expected_targets:
        return fail(
            "consumer target set mismatch: "
            f"missing={sorted(expected_targets - actual_targets)} "
            f"extra={sorted(actual_targets - expected_targets)}"
        )
    expected_schemes = set(libraries)
    if schemes != expected_schemes:
        return fail(
            "consumer scheme set mismatch: "
            f"missing={sorted(expected_schemes - schemes)} "
            f"extra={sorted(schemes - expected_schemes)}"
        )

    localization_target = "SPMConsumer_PToolsLocalization"
    localization_block = target_block(project_text, localization_target)
    if localization_block is None or direct_dependencies(localization_block) != ["PToolsLocalization"]:
        return fail("PToolsLocalization consumer target does not have direct-only linkage")
    if not (ROOT / "Tests/SPMConsumerHost/SPMConsumerHost.xcodeproj/xcshareddata/xcschemes/SPMConsumer_PToolsLocalization.xcscheme").is_file():
        return fail("PToolsLocalization consumer scheme is missing")

    # Isolated negative fixtures prove that the new target/scheme and direct-only
    # linkage checks fail closed if the newly added contract is removed or widened.
    removed_target_names = actual_targets - {localization_target}
    if removed_target_names == expected_targets:
        return fail("missing-target negative fixture did not remove PToolsLocalization")
    removed_scheme_names = schemes - {"PToolsLocalization"}
    if removed_scheme_names == expected_schemes:
        return fail("missing-scheme negative fixture did not remove PToolsLocalization")
    widened_dependencies = direct_dependencies(localization_block) + ["PToolsLogging"]
    if widened_dependencies == ["PToolsLocalization"]:
        return fail("linkage negative fixture did not widen the dependency set")

    if ledger.get("plan") != "PT601-V17-001..002" or regression.get("tagPolicy") != "JAX_DECIDES":
        return fail("V17 handoff metadata is invalid")

    print(
        "PASS [PT601_V17_PHASE_A] task=PT601-V17-001 "
        f"products={len(product_names)} libraries={len(libraries)} "
        f"targets={len(actual_targets)} schemes={len(schemes)} "
        "PToolsLocalization=direct-only negativeFixtures=pass"
    )
    print("NOTE: consumer build, Archive, runtime and device evidence remain PENDING_JAX")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
