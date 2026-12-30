#!/usr/bin/env python3
# English: Validate PT6 consumer, artifact, alias, and release-gate contracts without running Xcode.
# Español: Valida los contratos consumer, artifact, alias y release de PT6 sin ejecutar Xcode.
# 中文：不运行 Xcode，只验证 PT6 consumer、artifact、alias 与发布门禁合同。

from __future__ import annotations

import json
import csv
import re
import subprocess
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def safe_name(value: str) -> str:
    return re.sub(r"[^A-Za-z0-9_]", "_", value)


def load_json(relative_path: str) -> object:
    path = ROOT / relative_path
    if not path.is_file():
        raise ValueError(f"missing JSON: {relative_path}")
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as error:
        raise ValueError(f"invalid JSON: {relative_path}: {error}") from error


def main() -> int:
    failures: list[str] = []

    required_files = [
        "report/spm/onepass/manifest.json",
        "report/spm/onepass/manifest.provenance.json",
        "report/spm/onepass/environment.txt",
        "report/spm/onepass/product_import_map.json",
        "report/spm/onepass/summary.md",
        "report/spm/spm_product_matrix.csv",
        "Tests/SPMConsumerFixtures/ProductImportMatrix.json",
        "Tests/SPMConsumerFixtures/Generated/ProductIndex.json",
        "Tests/SPMConsumerHost/SPMConsumerHost.xcodeproj/project.pbxproj",
        "Scripts/CI/build_spm_consumer_matrix.sh",
        "Scripts/CI/validate_spm_release_gate.py",
        "Scripts/CI/validate_pt6_consumer_negative_contract.py",
        "Scripts/CI/validate_pt6_v6_contract.py",
        "Scripts/CI/validate_pt6_demo_direct_dependencies.py",
        ".github/workflows/spm-full-module-matrix.yml",
        "Scripts/public_api_freeze.json",
        "report/current/public_api.json",
        "Scripts/public_api_classification.json",
        "Scripts/deprecated_6_removal_manifest.json",
    ]
    for relative_path in required_files:
        if not (ROOT / relative_path).is_file():
            failures.append(f"missing contract file: {relative_path}")

    try:
        manifest = load_json("report/spm/onepass/manifest.json")
        provenance = load_json("report/spm/onepass/manifest.provenance.json")
        fixture = load_json("Tests/SPMConsumerFixtures/ProductImportMatrix.json")
        index = load_json("Tests/SPMConsumerFixtures/Generated/ProductIndex.json")
        import_map = load_json("report/spm/onepass/product_import_map.json")
        aliases = load_json("Scripts/CI/yd1688_spm_products.json")
    except ValueError as error:
        failures.append(str(error))
        manifest = {}
        fixture = {}
        index = []
        import_map = []
        aliases = {}
        provenance = {}

    products = manifest.get("products", []) if isinstance(manifest, dict) else []
    if provenance.get("generator") != "swift package dump-package":
        failures.append("manifest provenance is not from a live dump-package invocation")
    if provenance.get("productCount") != len(products) or provenance.get("targetCount") != len(manifest.get("targets", [])):
        failures.append("manifest provenance counts do not match the manifest payload")
    library_products = [item for item in products if "library" in item.get("type", {})]
    library_names = {item.get("name") for item in library_products}
    fixture_products = fixture.get("products", []) if isinstance(fixture, dict) else []
    fixture_library_names = {item.get("product") for item in fixture_products if item.get("kind") == "library"}
    index_library_names = {item.get("product") for item in index if item.get("kind") == "library"} if isinstance(index, list) else set()

    if not library_names:
        failures.append("manifest contains no library products")
    if library_names != fixture_library_names:
        failures.append("fixture library products do not match the one-pass manifest")
    if library_names != index_library_names:
        failures.append("generated ProductIndex library products do not match the one-pass manifest")

    import_map_entries = import_map if isinstance(import_map, list) else []
    import_map_library_names = {
        item.get("product")
        for item in import_map_entries
        if item.get("kind") == "library"
    }
    if library_names != import_map_library_names:
        failures.append("one-pass product_import_map library products do not match the manifest")

    matrix_path = ROOT / "report/spm/spm_product_matrix.csv"
    try:
        with matrix_path.open(newline="") as handle:
            matrix_rows = list(csv.DictReader(handle))
    except OSError as error:
        failures.append(f"consumer product matrix unreadable: {error}")
        matrix_rows = []
    matrix_names = {row.get("product") for row in matrix_rows if row.get("product")}
    manifest_product_names = {item.get("name") for item in products if item.get("name")}
    if matrix_names != manifest_product_names:
        failures.append("consumer product matrix products do not match all manifest products")
    matrix_library_names: set[str] = set()
    for row in matrix_rows:
        try:
            kind_payload = json.loads(row.get("type", "{}"))
        except json.JSONDecodeError:
            failures.append(f"consumer product matrix has invalid type JSON: {row.get('product')}")
            continue
        if isinstance(kind_payload, dict) and "library" in kind_payload:
            matrix_library_names.add(row.get("product", ""))
    if matrix_library_names != library_names:
        failures.append("consumer product matrix library/non-library kinds do not match the manifest")

    scheme_root = ROOT / "Tests/SPMConsumerHost/SPMConsumerHost.xcodeproj/xcshareddata/xcschemes"
    generated_root = ROOT / "Tests/SPMConsumerFixtures/Generated"
    for product in sorted(library_names):
        generated_dir = generated_root / safe_name(product)
        if not (generated_dir / "ImportSmoke.swift").is_file():
            failures.append(f"consumer fixture missing ImportSmoke.swift: {product}")
        if not (generated_dir / "APISmoke.swift").is_file():
            failures.append(f"consumer fixture missing APISmoke.swift: {product}")
        scheme = scheme_root / f"SPMConsumer_{safe_name(product)}.xcscheme"
        if not scheme.is_file():
            failures.append(f"consumer scheme missing: {product}")

    project_path = ROOT / "Tests/SPMConsumerHost/SPMConsumerHost.xcodeproj/project.pbxproj"
    try:
        project_text = project_path.read_text(encoding="utf-8")
    except OSError as error:
        failures.append(f"consumer host project unreadable: {error}")
        project_text = ""

    native_section = ""
    if "/* Begin PBXNativeTarget section */" in project_text:
        native_section = project_text.split("/* Begin PBXNativeTarget section */", 1)[1].split(
            "/* End PBXNativeTarget section */", 1
        )[0]
    project_target_names = set(
        re.findall(
            r"^\s*[0-9A-F]+ /\* (SPMConsumer_[^*]+) \*/ = \{\s*\n\s*isa = PBXNativeTarget;",
            native_section,
            re.MULTILINE,
        )
    )
    expected_target_names = {f"SPMConsumer_{safe_name(product)}" for product in library_names}
    if project_target_names != expected_target_names:
        failures.append(
            "consumer PBX target set does not match library products: "
            f"missing={sorted(expected_target_names - project_target_names)} "
            f"extra={sorted(project_target_names - expected_target_names)}"
        )

    scheme_names = {
        path.stem.removeprefix("SPMConsumer_")
        for path in scheme_root.glob("SPMConsumer_*.xcscheme")
    }
    expected_scheme_names = {safe_name(product) for product in library_names}
    if scheme_names != expected_scheme_names:
        failures.append(
            "consumer scheme set does not match library products: "
            f"missing={sorted(expected_scheme_names - scheme_names)} "
            f"extra={sorted(scheme_names - expected_scheme_names)}"
        )

    def target_block(target_name: str) -> str | None:
        pattern = re.compile(
            rf"(?ms)^\s*[0-9A-F]+ /\* {re.escape(target_name)} \*/ = \{{(.*?)(?=^\s*[0-9A-F]+ /\* [^*]+ \*/ = \{{|\Z)"
        )
        match = pattern.search(native_section)
        return match.group(1) if match else None

    for product in sorted(library_names):
        target_name = f"SPMConsumer_{safe_name(product)}"
        block = target_block(target_name)
        if block is None:
            continue
        dependency_match = re.search(
            r"packageProductDependencies = \(\s*(.*?)\s*\);",
            block,
            re.DOTALL,
        )
        dependencies = (
            re.findall(r"/\* ([^*]+) \*/", dependency_match.group(1))
            if dependency_match
            else []
        )
        if dependencies != [product]:
            failures.append(
                f"consumer target linkage must directly contain only {product}: "
                f"{target_name} -> {dependencies}"
            )

    scroll_banner = ROOT / "Tests/SPMConsumerFixtures/ScrollBannerPublicAPISmoke.swift"
    if "PooToolsScrollBanner" not in library_names:
        failures.append("PooToolsScrollBanner is not present in the current SwiftPM manifest")
    if not scroll_banner.is_file():
        failures.append("dedicated PooToolsScrollBanner smoke source is missing")
    if not (scheme_root / "SPMConsumer_PooToolsScrollBanner.xcscheme").is_file():
        failures.append("dedicated PooToolsScrollBanner consumer scheme is missing")

    workflow = (ROOT / ".github/workflows/spm-full-module-matrix.yml").read_text(encoding="utf-8") if (ROOT / ".github/workflows/spm-full-module-matrix.yml").is_file() else ""
    if "path: report" not in workflow:
        failures.append("workflow must upload and download the artifact into report/")
    if "if-no-files-found: error" not in workflow:
        failures.append("workflow artifact upload must fail when report is absent")
    if "PT6_EXPECTED_XCODE_VERSION:" not in workflow or "PT6_EXPECTED_IOS_SIMULATOR_SDK:" not in workflow:
        failures.append("workflow must declare the PT6 Xcode/SDK pin contract")
    if "--build-all --configurations Debug,Release" not in workflow:
        failures.append("workflow must request both Debug and Release consumer builds")
    if "validate_pt6_xcode_toolchain.sh" not in workflow:
        failures.append("workflow must execute the pinned-toolchain validator")
    if "classify_pt6_matrix_gate.py" not in workflow or "needs.inventory.result" not in workflow:
        failures.append("workflow must attribute skipped/cancelled upstream jobs before artifact validation")
    if "validate_pt6_consumer_release_contract.py" not in workflow:
        failures.append("workflow must execute the static consumer contract validator")
    if "validate_pt6_v6_contract.py" not in workflow:
        failures.append("workflow must execute the current PT6 V6 contract")
    if "validate_pt6_v3_contract.py" in workflow or "validate_pt6_p0_contract.py" in workflow or "validate_pt6_p1_contract.py" in workflow:
        failures.append("workflow still executes a superseded PT6 P0/P1/V3 contract")
    if "test_spm_report_roundtrip.sh" not in workflow:
        failures.append("workflow must execute the artifact round-trip validator")
    if "--allow-not-run" in workflow:
        failures.append("release workflow must not use the deprecated --allow-not-run escape hatch")

    build_script = (ROOT / "Scripts/CI/build_spm_consumer_matrix.sh").read_text(encoding="utf-8") if (ROOT / "Scripts/CI/build_spm_consumer_matrix.sh").is_file() else ""
    for needle, label in [
        ("-resultBundlePath", "xcresult output"),
        ('status="blocked"', "blocked error classification"),
        ('status="failed"', "failed error classification"),
        ("report/spm/spm_product_matrix.csv", "matrix report"),
        ("--require-build", "strict build mode"),
    ]:
        if needle not in build_script:
            failures.append(f"consumer builder missing {label}")
    if "legacy spelling" in build_script or "PooToolsNetWork" in build_script:
        failures.append("consumer builder still contains the retired Network spelling path")
    tracked_paths = subprocess.run(
        ["git", "-C", str(ROOT), "ls-files"], capture_output=True, text=True, check=False
    ).stdout.splitlines()
    legacy_index_paths = [
        path for path in tracked_paths
        if "Generated/PooToolsNetWork/" in path or path.endswith("SPMConsumer_PooToolsNetWork.xcscheme")
    ]
    if legacy_index_paths:
        failures.append("consumer fixture Git index still contains retired Network case paths: " + ", ".join(legacy_index_paths))

    package = (ROOT / "Package.swift").read_text(encoding="utf-8") if (ROOT / "Package.swift").is_file() else ""
    if not re.search(r"\.library\(name:\s*\"ptools\"\s*,\s*targets:\s*\[\"ptools\"\]\)", package):
        failures.append("default ptools product must target canonical ptools, not a Debug target")

    alias_entries = aliases.get("entries", []) if isinstance(aliases, dict) else []
    if not alias_entries:
        failures.append("YD1688 mapping snapshot must not be empty")
    package_products = {item.get("name") for item in products}
    for entry in alias_entries:
        product = entry.get("spm_product")
        if product not in package_products:
            failures.append(f"YD1688 alias product is absent from Package.swift: {product}")

    if failures:
        for failure in failures:
            print(f"FAIL: {failure}")
        return 1

    negative_contract = ROOT / "Scripts/CI/validate_pt6_consumer_negative_contract.py"
    if negative_contract.is_file():
        result = subprocess.run(
            ["python3", str(negative_contract)],
            cwd=ROOT,
            text=True,
            capture_output=True,
        )
        if result.returncode != 0:
            print(f"FAIL: retired consumer contract: {result.stdout.strip()}")
            return 1

    direct_dependencies = ROOT / "Scripts/CI/validate_pt6_demo_direct_dependencies.py"
    result = subprocess.run(
        ["python3", str(direct_dependencies)],
        cwd=ROOT,
        text=True,
        capture_output=True,
    )
    if result.returncode != 0:
        print(f"FAIL: Demo direct dependency contract: {result.stdout.strip()}")
        return 1

    print(f"PASS: PT6 consumer release contract ({len(library_names)} library products, {len(alias_entries)} YD1688 mappings)")
    print("NOTE: this is a static contract; consumer builds, archives, host flows and device evidence remain pending")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
