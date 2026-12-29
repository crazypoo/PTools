#!/usr/bin/env python3
"""Fail-closed SwiftPM dependency and Demo ownership gate for PT601-V3.

This gate inspects the live manifest graph and the checked-in resolution file.
It records direct/transitive ownership without claiming a consumer build or a
device run. PhoneNumberKit and IQKeyboardManager remain root-level optional
dependencies; neither is allowed to become a forced PTools target edge.
"""

from __future__ import annotations

import argparse
import json
import re
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any

sys.path.insert(0, str(Path(__file__).resolve().parent))

from pt6_swiftpm import swift_package_command


ROOT = Path(__file__).resolve().parents[2]
EVIDENCE = ROOT / "Data/pt601-v3-dependency-contract.json"
OPTIONAL_ROOTS = {"phonenumberkit", "iqkeyboardmanager"}
EXPECTED_DEMO_REMOTE_IMPORTS = {
    "Alamofire",
    "CryptoSwift",
    "IQKeyboardToolbarManager",
    "SnapKit",
}


def fail(message: str, code: str = "PT601_V3_DEPENDENCY_CONTRACT") -> "NoReturn":
    print(f"FAIL [{code}] {message}", file=sys.stderr)
    raise SystemExit(1)


def blocked(message: str) -> "NoReturn":
    print(f"BLOCKED_ENV [PT601_V3_SPM_SETUP] {message}", file=sys.stderr)
    raise SystemExit(78)


def dependency_name(dependency: dict[str, Any]) -> str | None:
    if isinstance(dependency.get("byName"), list):
        return str(dependency["byName"][0])
    if isinstance(dependency.get("product"), list):
        return str(dependency["product"][0])
    return None


def load_manifest() -> dict[str, Any]:
    if shutil.which("swift") is None:
        blocked("swift executable is unavailable")
    command = swift_package_command(ROOT, "dump-package")
    try:
        result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, check=False)
    except OSError as error:
        blocked(f"swift package invocation is unavailable: {error}")
    if result.returncode != 0:
        detail = (result.stderr or result.stdout).strip().splitlines()[-1:]
        fail(f"SPM_SETUP dump-package failed: {' '.join(detail)}", "PT601_V3_SPM_SETUP")
    try:
        value = json.loads(result.stdout)
    except json.JSONDecodeError as error:
        fail(f"SPM_SETUP dump-package returned invalid JSON: {error}", "PT601_V3_SPM_SETUP")
    if not isinstance(value, dict):
        fail("dump-package root is not an object", "PT601_V3_SPM_SETUP")
    return value


def target_graph(manifest: dict[str, Any]) -> dict[str, list[str]]:
    graph: dict[str, list[str]] = {}
    for target in manifest.get("targets", []):
        name = str(target.get("name", ""))
        if not name:
            continue
        names = {
            value
            for dependency in target.get("dependencies", [])
            if (value := dependency_name(dependency))
        }
        graph[name] = sorted(names)
    return graph


def target_cycles(graph: dict[str, list[str]]) -> list[list[str]]:
    cycles: list[list[str]] = []
    active: list[str] = []
    visited: set[str] = set()

    def visit(node: str) -> None:
        if node in active:
            cycles.append(active[active.index(node) :] + [node])
            return
        if node in visited:
            return
        active.append(node)
        for dependency in graph.get(node, []):
            if dependency in graph:
                visit(dependency)
        active.pop()
        visited.add(node)

    for node in graph:
        visit(node)
    return cycles


def closure(graph: dict[str, list[str]], root: str) -> list[str]:
    result: set[str] = set()

    def visit(node: str) -> None:
        for dependency in graph.get(node, []):
            if dependency in graph and dependency not in result:
                result.add(dependency)
                visit(dependency)

    visit(root)
    return sorted(result)


def package_identities(manifest: dict[str, Any]) -> set[str]:
    identities: set[str] = set()
    for dependency in manifest.get("dependencies", []):
        source_control = dependency.get("sourceControl", [])
        for entry in source_control:
            if isinstance(entry, dict) and entry.get("identity"):
                identities.add(str(entry["identity"]).lower())
    return identities


def demo_remote_imports() -> set[str]:
    modules: set[str] = set()
    for path in sorted((ROOT / "PooTools").rglob("*.swift")):
        for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
            match = re.match(r"\s*import\s+([A-Za-z_][A-Za-z0-9_]*)", line)
            if match and match.group(1) in EXPECTED_DEMO_REMOTE_IMPORTS:
                modules.add(match.group(1))
    return modules


def demo_target_products() -> set[str]:
    text = (ROOT / "PooTools.xcodeproj/project.pbxproj").read_text(encoding="utf-8")
    target = re.search(
        r"name = PooTools_Example;.*?packageProductDependencies = \(\n(.*?)\n\s*\);",
        text,
        re.DOTALL,
    )
    if not target:
        fail("Demo target packageProductDependencies block is missing")
    target_ids = set(re.findall(r"\b([A-F0-9]{24})\s*/\*", target.group(1)))
    products = {
        match.group(1): match.group(2).strip()
        for match in re.finditer(
            r"\b([A-F0-9]{24}) /\* [^*]+ \*/ = \{\n"
            r"\s*isa = XCSwiftPackageProductDependency;\n"
            r"\s*package = [A-F0-9]{24} /\* [^*]+ \*/;\n"
            r"\s*productName = ([^;]+);",
            text,
        )
    }
    return {products[item] for item in target_ids if item in products}


def build_evidence(manifest: dict[str, Any]) -> dict[str, Any]:
    graph = target_graph(manifest)
    cycles = target_cycles(graph)
    if cycles:
        fail(f"target dependency cycles detected: {cycles}")

    identities = package_identities(manifest)
    for identity in ("snapkit", "phonenumberkit", "iqkeyboardmanager"):
        if identity not in identities:
            fail(f"root package dependency {identity} is missing")

    forced_optional_edges = sorted(
        f"{target}->{dependency}"
        for target, dependencies in graph.items()
        for dependency in dependencies
        if dependency.lower() in OPTIONAL_ROOTS
    )
    if forced_optional_edges:
        fail(f"optional dependencies became forced target edges: {forced_optional_edges}")

    if "SnapKit" not in graph.get("ptools", []):
        fail("ptools lost its direct SnapKit edge")
    if graph.get("PToolsConstraintLayout"):
        fail("PToolsConstraintLayout gained an unnecessary dependency edge")

    products = {
        str(product.get("name")): product.get("targets", [])
        for product in manifest.get("products", [])
    }
    if products.get("PooToolsVideoCache") != ["ptools"]:
        fail("PooToolsVideoCache alias ownership is not routed to ptools")

    imports = sorted(demo_remote_imports())
    target_products = sorted(demo_target_products())
    remote_products = sorted(set(target_products) & EXPECTED_DEMO_REMOTE_IMPORTS)
    if set(imports) != EXPECTED_DEMO_REMOTE_IMPORTS:
        fail(f"Demo remote imports drifted: {imports}")
    if not set(imports).issubset(set(target_products)):
        fail("Demo imports a remote product that is not a direct Xcode product")
    forbidden_demo_products = sorted(set(target_products) & {"PhoneNumberKit", "IQKeyboardManager"})
    if forbidden_demo_products:
        fail(f"optional PhoneNumberKit/IQKeyboardManager products are forced into Demo: {forbidden_demo_products}")

    resolved = json.loads((ROOT / "Package.resolved").read_text(encoding="utf-8"))
    resolved_identities = {
        str(pin.get("identity", "")).lower()
        for pin in resolved.get("pins", [])
        if isinstance(pin, dict)
    }
    if not {"snapkit", "phonenumberkit", "iqkeyboardmanager"}.issubset(resolved_identities):
        fail("Package.resolved is missing a required root resolution")

    direct_counts = {
        "ptools": sum("ptools" in dependencies for dependencies in graph.values()),
        "SnapKit": sum("SnapKit" in dependencies for dependencies in graph.values()),
    }
    inspected_targets = ["ptools", "PooToolsImageEditor", "PooToolsPhotoPicker", "PToolsConstraintLayout"]
    return {
        "schemaVersion": 1,
        "plan": "PT601-V3-027..030",
        "manifestSource": "Package.swift via swift package dump-package",
        "resolutionSource": "Package.resolved",
        "demoSource": "PooTools.xcodeproj + PooTools/**/*.swift",
        "targetCount": len(graph),
        "directEdgeCounts": direct_counts,
        "targetCycles": cycles,
        "optionalRootDependencies": {
            "PhoneNumberKit": {"rootDeclared": True, "forcedTargetEdges": 0, "policy": "HOST_OPTIONAL"},
            "IQKeyboardManager": {"rootDeclared": True, "forcedTargetEdges": 0, "policy": "HOST_OPTIONAL"},
        },
        "snapKitPolicy": {
            "rootDeclared": True,
            "ptoolsDirectEdge": True,
            "constraintLayoutDirectDependencies": graph.get("PToolsConstraintLayout", []),
        },
        "aliasOwnership": {"PooToolsVideoCache": products["PooToolsVideoCache"]},
        "targetClosureCounts": {name: len(closure(graph, name)) for name in inspected_targets},
        "demoRemoteImports": imports,
        "demoRemoteProducts": remote_products,
        "resolvedRootIdentities": sorted(resolved_identities & {"snapkit", "phonenumberkit", "iqkeyboardmanager"}),
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--write", action="store_true", help="write the deterministic evidence file")
    args = parser.parse_args()

    evidence = build_evidence(load_manifest())
    if args.write:
        EVIDENCE.write_text(json.dumps(evidence, ensure_ascii=False, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    elif not EVIDENCE.is_file():
        fail(f"missing {EVIDENCE.relative_to(ROOT)}; run with --write once after reviewing the graph")
    else:
        expected = json.loads(EVIDENCE.read_text(encoding="utf-8"))
        if expected != evidence:
            fail("dependency evidence drifted; regenerate only after reviewing the manifest graph")

    print(
        f"PASS [PT601_V3_DEPENDENCY_CONTRACT] targets={evidence['targetCount']} "
        f"ptools_edges={evidence['directEdgeCounts']['ptools']} "
        f"snapkit_edges={evidence['directEdgeCounts']['SnapKit']} cycles=0 "
        f"demo_remote={len(evidence['demoRemoteImports'])} optional_target_edges=0"
    )
    print("NOTE: consumer build, link, Archive and device evidence remain PENDING_JAX")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
