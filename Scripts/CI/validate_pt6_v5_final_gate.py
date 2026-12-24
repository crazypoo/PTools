#!/usr/bin/env python3
"""Validate the PT6-V5 static closure without pretending to run host/device tests."""

from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def load(relative: str) -> object:
    path = ROOT / relative
    if not path.is_file():
        raise ValueError(f"missing artifact: {relative}")
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as error:
        raise ValueError(f"invalid JSON: {relative}: {error}") from error


def main() -> int:
    failures: list[str] = []
    required = [
        "VERSION",
        "Package.swift",
        "report/pt6-v5/task-evidence.json",
        "Data/pt6-v5-status.json",
        "report/spm/onepass/manifest.json",
        "report/spm/onepass/manifest.provenance.json",
        "report/spm/inventory/source_ownership.json",
        "report/spm/audits/resources.csv",
        "Scripts/dependency_freeze.json",
        "Scripts/CI/yd1688_spm_products.json",
        "Tests/SPMConsumerFixtures/NegativeContracts.json",
        "Tests/SPMConsumerFixtures/Generated/ProductIndex.json",
        "docs/PT6/PT6_V5_HOST_APP_MIGRATION.md",
        "docs/PT6/PT6_V5_JAX_DEVICE_VALIDATION_CHECKLIST.md",
        "docs/PT6/PT6_V5_RELEASE_CLOSURE.md",
    ]
    for relative in required:
        if not (ROOT / relative).is_file():
            failures.append(f"missing required artifact: {relative}")

    version = (ROOT / "VERSION").read_text(encoding="utf-8").strip() if (ROOT / "VERSION").is_file() else ""
    if version != "6.0.0":
        failures.append(f"VERSION must be 6.0.0, got {version!r}")

    try:
        evidence = load("report/pt6-v5/task-evidence.json")
        status = load("Data/pt6-v5-status.json")
        manifest = load("report/spm/onepass/manifest.json")
        provenance = load("report/spm/onepass/manifest.provenance.json")
        ownership = load("report/spm/inventory/source_ownership.json")
        freeze = load("Scripts/dependency_freeze.json")
        aliases = load("Scripts/CI/yd1688_spm_products.json")
        negative = load("Tests/SPMConsumerFixtures/NegativeContracts.json")
        product_index = load("Tests/SPMConsumerFixtures/Generated/ProductIndex.json")
    except ValueError as error:
        failures.append(str(error))
        evidence = status = manifest = provenance = ownership = freeze = aliases = negative = product_index = {}

    tasks = evidence.get("tasks", []) if isinstance(evidence, dict) else []
    task_ids = [item.get("taskID") for item in tasks if isinstance(item, dict)]
    expected_ids = [f"PT6-V5-{number:03d}" for number in range(1, 145)]
    if task_ids != expected_ids:
        failures.append("task evidence must contain PT6-V5-001..144 exactly once and in order")
    unfinished = [item.get("taskID") for item in tasks if item.get("implementation") in {"TODO", "IN_PROGRESS"}]
    if unfinished:
        failures.append("unfinished tasks remain: " + ", ".join(unfinished))
    allowed_static_failures = {"PT6-V5-002", "PT6-V5-004"}
    unexpected_failures = [
        item.get("taskID")
        for item in tasks
        if item.get("static") == "FAIL" and item.get("taskID") not in allowed_static_failures
    ]
    if unexpected_failures:
        failures.append("unexpected static failures: " + ", ".join(unexpected_failures))
    for item in tasks:
        if item.get("taskID", "").startswith("PT6-V5-14"):
            if item.get("implementation") not in {"CODE_DONE", "NO_CHANGE_VERIFIED"}:
                failures.append(f"J-stage task is not closed: {item.get('taskID')}")
            if item.get("static") != "PASS":
                failures.append(f"J-stage static gate is not PASS: {item.get('taskID')}")

    status_tasks = status.get("tasks", []) if isinstance(status, dict) else []
    if len(status_tasks) != 144:
        failures.append(f"generated status ledger must contain 144 rows, got {len(status_tasks)}")
    if status.get("plan") != "PT6-V5-001..144":
        failures.append("generated status ledger plan mismatch")

    products = manifest.get("products", []) if isinstance(manifest, dict) else []
    product_names = {item.get("name") for item in products if isinstance(item, dict)}
    alias_entries = aliases.get("entries", []) if isinstance(aliases, dict) else []
    for entry in alias_entries:
        product = entry.get("spm_product")
        if product not in product_names:
            failures.append(f"alias product missing from frozen manifest: {product}")

    owners = ownership.get("owners", {}) if isinstance(ownership, dict) else {}
    if ownership.get("source_count") != len(owners):
        failures.append("source ownership count does not match owner rows")
    if any(not value for value in owners.values()):
        failures.append("source ownership contains an empty owner list")

    decisions = freeze.get("decisions", []) if isinstance(freeze, dict) else []
    allowed_decisions = set(freeze.get("allowedDecisions", [])) if isinstance(freeze, dict) else set()
    seen_dependencies: set[str] = set()
    for decision in decisions:
        dependency = decision.get("dependency")
        if dependency in seen_dependencies:
            failures.append(f"duplicate dependency freeze decision: {dependency}")
        seen_dependencies.add(dependency)
        if decision.get("decision") not in allowed_decisions:
            failures.append(f"invalid dependency freeze decision: {dependency}")
        if not decision.get("reason") or not decision.get("consumerEvidence"):
            failures.append(f"dependency freeze lacks evidence: {dependency}")

    canonical = negative.get("canonicalProducts", {}) if isinstance(negative, dict) else {}
    if canonical.get("network") != "PooToolsNetwork" or canonical.get("security") != "PooToolsSecurity":
        failures.append("negative consumer canonical product contract is incomplete")
    if provenance.get("generator") != "swift package dump-package":
        failures.append("frozen manifest provenance is not dump-package")
    if not (ROOT / "report/spm/audits/resources.csv").read_text(encoding="utf-8").strip():
        failures.append("resource audit is empty")

    if failures:
        for failure in failures:
            print(f"FAIL: {failure}")
        return 1

    git_status = subprocess.run(
        ["git", "-C", str(ROOT), "status", "--short"], capture_output=True, text=True, check=False
    ).stdout.strip()
    blocked = [item.get("taskID") for item in tasks if item.get("implementation") == "BLOCKED"]
    pending_device = [item.get("taskID") for item in tasks if item.get("device") == "PENDING_JAX"]
    print(f"PASS: PT6-V5 static closure (tasks=144, products={len(product_names)}, aliases={len(alias_entries)})")
    print(f"NOTE: known blocked tasks={','.join(blocked) or 'none'}")
    print(f"NOTE: Jax device/Archive pending tasks={len(pending_device)}")
    print(f"NOTE: working_tree={'DIRTY' if git_status else 'CLEAN'}; no tag/release authorization is inferred")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
