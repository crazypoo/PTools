#!/usr/bin/env python3
"""Fail-closed source/ledger guard for PT603-V1.

This validator intentionally does not run Xcode, Archive, Instruments, or a
device. Those results remain PENDING_JAX. It only proves that the candidate
has the requested ledger, scope, deterministic fixture, and phase boundary.
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
from pathlib import Path
from typing import Any


BASELINE_COMMIT = "fd851d48b5be252cc1c2a5b67bf33c4ac257a1d6"
BASELINE_TREE = "03b6b83b36e49626f9cbdfde87e79b09ed37cfba"
BASELINE_TAG = "6.0.2"
EXPECTED_VERSION = "6.0.3"
LEDGER_PATH = Path("Data/pt603-v1-task-ledger.json")
SCOPE_PATH = Path("Data/pt603-v1-scope.json")
TASK_PREFIX = "PT603-V1-"
PHASE_RANGES = {
    "A": range(1, 9),
    "B": range(9, 21),
    "C": range(21, 33),
    "D": range(33, 43),
    "E": range(43, 53),
    "F": range(53, 61),
}
COMPLETE = {"DONE", "NO_CHANGE_VERIFIED"}
ALLOWED_CHANGED_PREFIXES = (
    "PooToolsSource/Base/PTCollection",
    "PooToolsSource/Base/PTBaseCollectionReusableView.swift",
    "PooToolsSource/Layout/PTCollectionLayout.swift",
    "PooToolsSource/Category/UICollectionView+PTEX.swift",
    "PooToolsSource/Category/PTList+EX.swift",
    "Tests/PToolsListTests/",
    "Tests/PToolsScrollBannerTests/",
    "Tests/PToolsBannerTests/",
    "Tests/PToolsMediaTests/",
    "Tests/PToolsPhotoPickerTests/",
    "Tests/PToolsUIFoundationTests/",
    "Tests/SPMConsumerFixtures/ScrollBannerPublicAPISmoke.swift",
    "PooTools/PTCollectionLayoutSwitchLabViewController.swift",
    "Data/pt603-",
    "Scripts/CI/pt603_",
    "Scripts/CI/validate_pt603_",
    ".github/workflows/pt603-",
    ".github/workflows/release-validation.yml",
    ".github/workflows/ptools-governance.yml",
    ".github/workflows/pt602-v5-safety.yml",
    "Package.swift",
    "VERSION",
    "README.md",
    "ROADMAP.md",
    "CHANGELOG.md",
    "RELEASE.md",
)
PROTECTED_PREFIXES = (
    "PooToolsSource/Debug",
    "PooToolsSource/DebugCrash",
    "PooToolsSource/DebugFile",
    "PooToolsSource/DebugLibs",
    "PooToolsSource/DebugNetwork",
    "PooToolsSource/DebugPerformance",
    "PooToolsSource/DebugUserDefault",
)


def fail(message: str) -> int:
    print(f"PT603 FAIL: {message}", file=sys.stderr)
    return 1


def git(root: Path, *args: str) -> str:
    result = subprocess.run(
        ["git", *args],
        cwd=root,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )
    if result.returncode:
        raise RuntimeError(result.stderr.strip() or "git command failed")
    return result.stdout.strip()


def candidate_text(root: Path, candidate: str | None, path: str, working_tree: bool) -> str:
    if working_tree or not candidate:
        return (root / path).read_text(encoding="utf-8")
    result = subprocess.run(
        ["git", "show", f"{candidate}:{path}"],
        cwd=root,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )
    if result.returncode:
        raise RuntimeError(f"candidate is missing {path}")
    return result.stdout


def changed_paths(root: Path, candidate: str | None, working_tree: bool) -> set[str]:
    paths: set[str] = set()
    if working_tree or not candidate:
        for args in (("diff", "--name-only"), ("diff", "--cached", "--name-only")):
            paths.update(filter(None, git(root, *args).splitlines()))
        status = git(root, "status", "--short", "--untracked-files=all")
        for line in status.splitlines():
            if line and line[:2] == "??":
                paths.add(line[3:])
        return paths
    paths.update(filter(None, git(root, "diff", "--name-only", f"{BASELINE_COMMIT}..{candidate}").splitlines()))
    return paths


def validate_scope(paths: set[str]) -> str | None:
    for path in sorted(paths):
        if path.startswith(PROTECTED_PREFIXES):
            return f"protected historical Debug path changed: {path}"
        if not any(path == prefix or path.startswith(prefix) for prefix in ALLOWED_CHANGED_PREFIXES):
            return f"path is outside PT603 Collection scope: {path}"
    return None


def validate_ledger(root: Path, ledger: dict[str, Any], required_phase: str | None, require_complete: bool) -> str | None:
    if ledger.get("version") != EXPECTED_VERSION:
        return f"ledger version is {ledger.get('version')!r}, expected {EXPECTED_VERSION}"
    baseline = ledger.get("baseline", {})
    if baseline != {"commit": BASELINE_COMMIT, "tree": BASELINE_TREE, "tag": BASELINE_TAG}:
        return "ledger baseline does not match the immutable 6.0.2 baseline"

    tasks = ledger.get("tasks")
    if not isinstance(tasks, list) or len(tasks) != 60:
        return "ledger must contain exactly 60 tasks"
    ids = [task.get("id") for task in tasks]
    expected_ids = [f"{TASK_PREFIX}{index:03d}" for index in range(1, 61)]
    if ids != expected_ids:
        return "ledger task IDs must be ordered PT603-V1-001..060 with no gaps"
    if sum(task.get("priority") == "P0" for task in tasks) != 45:
        return "ledger must contain exactly 45 P0 tasks"
    if sum(task.get("priority") == "P1" for task in tasks) != 15:
        return "ledger must contain exactly 15 P1 tasks"

    for index, task in enumerate(tasks, start=1):
        phase = task.get("phase")
        expected_phase = next(key for key, values in PHASE_RANGES.items() if index in values)
        if phase != expected_phase:
            return f"{task['id']} has phase {phase!r}, expected {expected_phase!r}"
        if task.get("status") not in set(ledger.get("statusPolicy", [])):
            return f"{task['id']} has an unknown status"
        if task.get("status") in COMPLETE:
            sources = task.get("sourceFiles")
            if not sources or any(not (root / source).exists() for source in sources):
                return f"{task['id']} is complete without existing source evidence"

    required_numbers = set()
    if require_complete:
        required_numbers = set(range(1, 61))
    elif required_phase:
        if required_phase not in PHASE_RANGES:
            return f"unknown phase {required_phase}"
        required_numbers = set(PHASE_RANGES[required_phase])
    for index in sorted(required_numbers):
        task = tasks[index - 1]
        if task.get("status") not in COMPLETE:
            return f"{task['id']} is not complete: {task.get('status')}"
    return None


def validate_release_artifacts(artifacts: dict[str, dict[str, Any]]) -> str | None:
    template = artifacts["Data/pt603-v1-device-ab-template.json"]
    contract = artifacts["Data/pt603-v1-release-contract.json"]
    acceptance = artifacts["Data/pt603-v1-acceptance-matrix.json"]
    expected_baseline = {"commit": BASELINE_COMMIT, "tree": BASELINE_TREE, "tag": BASELINE_TAG}

    for name, artifact in artifacts.items():
        if artifact.get("schemaVersion") != 1:
            return f"{name} must use schemaVersion 1"
        if artifact.get("version") != EXPECTED_VERSION:
            return f"{name} has version {artifact.get('version')!r}, expected {EXPECTED_VERSION}"

    if template.get("status") != "PENDING_JAX":
        return "device A/B template must remain PENDING_JAX until real measurements are entered"
    if template.get("baseline") != expected_baseline:
        return "device A/B template baseline does not match the immutable 6.0.2 baseline"
    rules = template.get("measurementRules", {})
    if rules.get("sameDeviceRequired") is not True or rules.get("samplesPerScenario") != 10:
        return "device A/B template must require same-device ten-sample measurements"
    if template.get("noSyntheticMeasurements") is not True:
        return "device A/B template must reject synthetic performance measurements"

    if contract.get("status") != "STATIC_PASS":
        return "release contract must be STATIC_PASS"
    if contract.get("externalValidation") != "PENDING_JAX":
        return "release contract externalValidation must remain PENDING_JAX"
    if contract.get("baseline") != expected_baseline:
        return "release contract baseline does not match the immutable 6.0.2 baseline"
    privacy = contract.get("privacy", {})
    if privacy.get("newCollectionDataCollection") is not False:
        return "release contract must declare no new collection data collection"
    if privacy.get("diagnosticsPayloadFree") is not True:
        return "release contract must declare diagnostics payload-free"

    if acceptance.get("status") != "STATIC_MATRIX":
        return "acceptance matrix must remain STATIC_MATRIX until consumer runs are recorded"
    if acceptance.get("externalValidation") != "PENDING_JAX":
        return "acceptance matrix externalValidation must remain PENDING_JAX"
    if acceptance.get("directProductionConsumers", {}).get("count") != 27:
        return "acceptance matrix must cover 27 direct production consumers"
    if acceptance.get("demoConsumers", {}).get("count") != 7:
        return "acceptance matrix must cover 7 Demo consumers"
    return None


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--phase", choices=tuple(PHASE_RANGES))
    parser.add_argument("--require-complete", action="store_true")
    parser.add_argument("--candidate")
    parser.add_argument("--working-tree", action="store_true")
    parser.add_argument("--portable-source", action="store_true")
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[2]
    try:
        if args.working_tree or not args.candidate:
            ledger = json.loads((root / LEDGER_PATH).read_text(encoding="utf-8"))
            scope = json.loads((root / SCOPE_PATH).read_text(encoding="utf-8"))
            version = (root / "VERSION").read_text(encoding="utf-8").strip()
        else:
            ledger = json.loads(candidate_text(root, args.candidate, str(LEDGER_PATH), False))
            scope = json.loads(candidate_text(root, args.candidate, str(SCOPE_PATH), False))
            version = candidate_text(root, args.candidate, "VERSION", False).strip()
    except (OSError, json.JSONDecodeError, RuntimeError) as error:
        return fail(str(error))

    if version != EXPECTED_VERSION:
        return fail(f"candidate VERSION is {version!r}, expected {EXPECTED_VERSION}")
    if scope.get("baseline") != {"commit": BASELINE_COMMIT, "tree": BASELINE_TREE, "tag": BASELINE_TAG}:
        return fail("scope baseline does not match the immutable 6.0.2 baseline")
    if len(scope.get("directProductionConsumers", [])) != 27:
        return fail("scope ledger must contain the 27 direct production consumers")
    if len(scope.get("demoConsumers", [])) != 7:
        return fail("scope ledger must contain the 7 Demo consumers")

    try:
        tag_commit = git(root, "rev-parse", f"{BASELINE_TAG}^{{commit}}")
    except RuntimeError as error:
        return fail(str(error))
    if tag_commit != BASELINE_COMMIT:
        return fail("6.0.2 tag no longer points at the recorded baseline commit")

    error = validate_ledger(root, ledger, args.phase, args.require_complete)
    if error:
        return fail(error)

    release_artifact_paths = [
        "Data/pt603-v1-device-ab-template.json",
        "Data/pt603-v1-release-contract.json",
        "Data/pt603-v1-acceptance-matrix.json",
    ]
    try:
        artifacts = {
            path: json.loads(candidate_text(root, args.candidate, path, args.working_tree))
            for path in release_artifact_paths
        }
    except (OSError, json.JSONDecodeError, RuntimeError) as error:
        return fail(f"release artifact error: {error}")
    error = validate_release_artifacts(artifacts)
    if error:
        return fail(error)
    if args.working_tree or not args.candidate:
        paths = changed_paths(root, None, True)
    else:
        paths = changed_paths(root, args.candidate, False)
    error = validate_scope(paths)
    if error:
        return fail(error)

    required_files = [
        "PooToolsSource/Base/PTCollectionPerformanceDiagnostics.swift",
        "Tests/PToolsListTests/PTCollectionPerformanceFixture.swift",
        "Scripts/CI/pt603_collection_benchmark.py",
        "Data/pt603-v1-device-ab-template.json",
        "Data/pt603-v1-release-contract.json",
        "Data/pt603-v1-acceptance-matrix.json",
    ]
    for relative in required_files:
        if not (root / relative).exists():
            return fail(f"required PT603 artifact is missing: {relative}")
    print(f"PT603 PASS: version={version} tasks={len(ledger['tasks'])} changedPaths={len(paths)}")
    if args.phase:
        print(f"PT603 PASS: phase {args.phase} boundary is complete")
    if args.require_complete:
        print("PT603 PASS: all 60 task ledger entries are complete")
    print("PT603 EXTERNAL: PENDING_JAX (Xcode, Archive, host, device, visual and performance evidence)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
