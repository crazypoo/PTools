#!/usr/bin/env python3
"""Fail-closed source gate for PT603 V2 (001..022).

The gate binds an explicit candidate (or an explicitly requested working tree)
to the immutable 6.0.2 baseline, validates the V2 ledger/scope/fixtures, and
optionally parses changed Swift sources. It never claims an Xcode build,
Archive, host, device, visual or Instruments result.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any


ROOT = Path(__file__).resolve().parents[2]
EXPECTED_VERSION = "6.0.3"
BASELINE = {"commit": "fd851d48b5be252cc1c2a5b67bf33c4ac257a1d6", "tree": "03b6b83b36e49626f9cbdfde87e79b09ed37cfba", "tag": "6.0.2"}
LEDGER = "Data/pt603-v2-task-ledger.json"
SCOPE = "Data/pt603-v2-scope.json"
AB_MANIFEST = "Data/pt603-v2-ab-manifest.json"
CONTRACT = "Data/pt603-v2-release-contract.json"
ACCEPTANCE = "Data/pt603-v2-acceptance-matrix.json"
V1_LEDGER = "Data/pt603-v1-task-ledger.json"
PHASE_RANGES = {"A": range(1, 8), "B": range(8, 13), "C": range(13, 17), "D": range(17, 20), "E": range(20, 23)}
COMPLETE = {"DONE", "NO_CHANGE_VERIFIED"}
PROTECTED_PREFIXES = (
    "PooToolsSource/Debug/", "PooToolsSource/DebugCrash/", "PooToolsSource/DebugFile/",
    "PooToolsSource/DebugLibs/", "PooToolsSource/DebugNetwork/",
    "PooToolsSource/DebugPerformance/", "PooToolsSource/DebugUserDefault/",
)
ALLOWED_PREFIXES = (
    "PooToolsSource/Base/PTCollection",
    "PooToolsSource/Category/UICollectionView+PTEX.swift",
    "Tests/PToolsListTests/",
    "Tests/Fixtures/PT603CollectionAB/",
    "Tests/CI/test_validate_pt603_v2_release_gate.py",
    "Scripts/CI/pt603_v2_",
    "Scripts/CI/validate_pt603_v2_",
    "Data/pt603-v2-",
)
ALLOWED_DOCS = {"README.md", "ROADMAP.md", "CHANGELOG.md", "RELEASE.md"}


class GateError(RuntimeError):
    pass


class BlockedEnvironment(GateError):
    pass


def git(*args: str) -> str:
    result = subprocess.run(["git", *args], cwd=ROOT, text=True,
                            stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                            check=False)
    if result.returncode:
        raise GateError(result.stderr.strip() or "git command failed")
    return result.stdout.strip()


def git_nul(*args: str) -> bytes:
    result = subprocess.run(["git", *args], cwd=ROOT, capture_output=True, check=False)
    if result.returncode:
        raise GateError(result.stderr.decode("utf-8", errors="replace").strip() or "git command failed")
    return result.stdout


def paths_from_name_status(payload: bytes) -> set[str]:
    tokens = [token.decode("utf-8", errors="surrogateescape") for token in payload.split(b"\0") if token]
    paths: set[str] = set()
    index = 0
    while index < len(tokens):
        status = tokens[index]
        index += 1
        if index >= len(tokens):
            break
        paths.add(tokens[index])
        index += 1
        if status.startswith(("R", "C")) and index < len(tokens):
            paths.add(tokens[index])
            index += 1
    return paths


def paths_from_porcelain(payload: bytes) -> set[str]:
    tokens = [token.decode("utf-8", errors="surrogateescape") for token in payload.split(b"\0") if token]
    paths: set[str] = set()
    index = 0
    while index < len(tokens):
        record = tokens[index]
        index += 1
        if len(record) < 3:
            continue
        status = record[:2]
        paths.add(record[3:])
        if status[:1] in {"R", "C"} and index < len(tokens):
            paths.add(tokens[index])
            index += 1
    return paths


def changed_paths(candidate: str | None, working_tree: bool) -> set[str]:
    if working_tree:
        paths: set[str] = set()
        for args in (("diff", "--name-status", "-z"), ("diff", "--cached", "--name-status", "-z")):
            paths.update(paths_from_name_status(git_nul(*args)))
        paths.update(paths_from_porcelain(git_nul("status", "--porcelain=v1", "--untracked-files=all", "-z")))
        return paths
    if not candidate:
        raise GateError("use --candidate <sha> or --working-tree")
    return paths_from_name_status(git_nul("diff", "--name-status", "-z", "--find-renames", f"{BASELINE['commit']}..{candidate}"))


def candidate_text(candidate: str | None, relative: str, working_tree: bool) -> str:
    if working_tree or not candidate:
        path = ROOT / relative
        if not path.is_file():
            raise GateError(f"working tree is missing {relative}")
        return path.read_text(encoding="utf-8")
    result = subprocess.run(["git", "show", f"{candidate}:{relative}"], cwd=ROOT, text=True,
                            stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
    if result.returncode:
        raise GateError(f"candidate is missing {relative}")
    return result.stdout


def candidate_has(candidate: str | None, relative: str, working_tree: bool) -> bool:
    if working_tree or not candidate:
        return (ROOT / relative).is_file()
    result = subprocess.run(["git", "cat-file", "-e", f"{candidate}:{relative}"], cwd=ROOT,
                            stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
    return result.returncode == 0


def load_json(candidate: str | None, relative: str, working_tree: bool) -> dict[str, Any]:
    try:
        value = json.loads(candidate_text(candidate, relative, working_tree))
    except json.JSONDecodeError as error:
        raise GateError(f"{relative} is not valid JSON: {error}") from error
    if not isinstance(value, dict):
        raise GateError(f"{relative} must contain an object")
    return value


def validate_baseline() -> None:
    if git("rev-parse", f"{BASELINE['tag']}^{{commit}}") != BASELINE["commit"]:
        raise GateError("6.0.2 tag no longer points at the immutable baseline commit")
    if git("rev-parse", f"{BASELINE['tag']}^{{tree}}") != BASELINE["tree"]:
        raise GateError("6.0.2 tag no longer points at the immutable baseline tree")


def validate_candidate_binding(candidate: str | None, working_tree: bool) -> tuple[str, str]:
    if working_tree:
        return "WORKING_TREE", "WORKING_TREE"
    if not candidate:
        raise GateError("candidate binding is missing")
    commit = git("rev-parse", f"{candidate}^{{commit}}")
    tree = git("rev-parse", f"{candidate}^{{tree}}")
    if not commit or not tree:
        raise GateError("candidate commit/tree could not be resolved")
    return commit, tree


def validate_scope(paths: set[str]) -> None:
    for path in sorted(paths):
        if path.startswith(PROTECTED_PREFIXES):
            raise GateError(f"protected Debug path changed: {path}")
        if path in ALLOWED_DOCS:
            continue
        if not any(path.startswith(prefix) for prefix in ALLOWED_PREFIXES):
            raise GateError(f"out-of-scope PT603 V2 change: {path}")


def validate_ledger(ledger: dict[str, Any], candidate: str | None, working_tree: bool) -> None:
    if ledger.get("schema") != "PT603-V2-Collection-Task-Ledger/1":
        raise GateError("V2 ledger schema is invalid")
    if ledger.get("version") != EXPECTED_VERSION:
        raise GateError("V2 ledger version is not 6.0.3")
    if ledger.get("baseline") != BASELINE:
        raise GateError("V2 ledger baseline is not immutable 6.0.2")
    tasks = ledger.get("tasks")
    expected = [f"PT603-V2-{index:03d}" for index in range(1, 23)]
    if not isinstance(tasks, list) or [task.get("id") for task in tasks] != expected:
        raise GateError("V2 ledger must contain PT603-V2-001..022 with no gaps")
    for index, task in enumerate(tasks, start=1):
        expected_phase = next(name for name, values in PHASE_RANGES.items() if index in values)
        if task.get("phase") != expected_phase:
            raise GateError(f"{task.get('id')} has an invalid phase")
        if task.get("status") not in COMPLETE or task.get("codeStatus") not in COMPLETE:
            raise GateError(f"{task.get('id')} is not code-complete")
        if task.get("staticStatus") != "PASS":
            raise GateError(f"{task.get('id')} is not STATIC PASS")
        for source in task.get("sourceFiles", []):
            if not candidate_has(candidate, source, working_tree):
                raise GateError(f"{task.get('id')} source evidence is missing: {source}")


def validate_v1_closure(candidate: str | None, working_tree: bool) -> None:
    ledger = load_json(candidate, V1_LEDGER, working_tree)
    tasks = ledger.get("tasks")
    if not isinstance(tasks, list) or len(tasks) != 60:
        raise GateError("V1 closure ledger must still contain all 60 tasks")
    if any(task.get("status") not in COMPLETE for task in tasks):
        raise GateError("V1 closure ledger contains an incomplete task")


def validate_artifacts(scope: dict[str, Any], manifest: dict[str, Any], contract: dict[str, Any], acceptance: dict[str, Any], candidate: str | None, working_tree: bool) -> None:
    if scope.get("schema") != "PT603-V2-Collection-Scope/1" or scope.get("baseline") != BASELINE:
        raise GateError("V2 scope is not bound to the immutable baseline")
    if scope.get("directProductionConsumers", {}).get("count") != 27 or scope.get("demoConsumers", {}).get("count") != 7:
        raise GateError("V2 scope must carry 27 direct and 7 Demo consumers")

    if manifest.get("schema") != "PT603-V2-Collection-AB-Manifest/1":
        raise GateError("A/B manifest schema is invalid")
    fixture = manifest.get("fixture", {})
    fixture_source = fixture.get("source")
    if not isinstance(fixture_source, str) or not fixture_source or not candidate_has(candidate, fixture_source, working_tree):
        raise GateError("A/B manifest fixture source is missing")
    if fixture.get("publicAPIOnly") is not True or fixture.get("privateDependencies") is not False:
        raise GateError("A/B fixture must use only public APIs")
    workload_ids = [workload.get("id") for workload in manifest.get("workloads", [])]
    if workload_ids != ["fixed-normal-10k-first-screen", "public-single-row-update", "item-snap-drag-deceleration"]:
        raise GateError("A/B manifest must contain exactly the three minimum workloads")
    if manifest.get("sampleRules", {}).get("noSyntheticMeasurements") is not True:
        raise GateError("A/B manifest must reject synthetic measurements")

    if contract.get("schema") != "PT603-V2-Collection-Release-Contract/1":
        raise GateError("V2 release contract schema is invalid")
    if contract.get("status") != "STATIC_PASS" or contract.get("externalValidation") != "PENDING_JAX":
        raise GateError("V2 release contract must separate static pass from Jax validation")
    if contract.get("baseline") != BASELINE or contract.get("parser", {}).get("requiredWhenAvailable") is not True:
        raise GateError("V2 release contract parser/baseline policy is invalid")

    if acceptance.get("schema") != "PT603-V2-Collection-Acceptance-Matrix/1":
        raise GateError("V2 acceptance matrix schema is invalid")
    if acceptance.get("status") != "STATIC_MATRIX" or acceptance.get("externalValidation") != "PENDING_JAX":
        raise GateError("V2 acceptance matrix must remain pending for external runs")
    if len(acceptance.get("workloads", [])) != 3:
        raise GateError("V2 acceptance matrix must contain exactly three minimum workloads")


def parse_changed_swift(paths: set[str], candidate: str | None, working_tree: bool) -> None:
    swiftc = shutil.which("swiftc")
    if swiftc is None:
        raise BlockedEnvironment("swiftc is unavailable; parser status is BLOCKED_ENV")
    swift_paths = sorted(path for path in paths if path.endswith(".swift") and candidate_has(candidate, path, working_tree))
    with tempfile.TemporaryDirectory(prefix="pt603-v2-parse-") as temp_dir:
        temp_root = Path(temp_dir)
        for relative in swift_paths:
            source = ROOT / relative if working_tree else None
            if source is None:
                source = temp_root / relative
                source.parent.mkdir(parents=True, exist_ok=True)
                source.write_text(candidate_text(candidate, relative, False), encoding="utf-8")
            result = subprocess.run([swiftc, "-frontend", "-parse", str(source)], cwd=ROOT,
                                    text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
            if result.returncode:
                detail = (result.stderr or result.stdout).strip()
                raise GateError(f"Swift parser failed for {relative}: {detail}")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--candidate")
    parser.add_argument("--working-tree", action="store_true")
    parser.add_argument("--phase", choices=tuple(PHASE_RANGES))
    parser.add_argument("--no-parse-swift", action="store_true")
    parser.add_argument("--portable-source", action="store_true", help="accepted for release-gate compatibility")
    args = parser.parse_args()
    if args.working_tree and args.candidate:
        parser.error("choose --candidate or --working-tree, not both")
    if not args.working_tree and not args.candidate:
        parser.error("choose --candidate <sha> or --working-tree explicitly")
    working_tree = args.working_tree
    candidate = args.candidate

    try:
        validate_baseline()
        candidate_commit, candidate_tree = validate_candidate_binding(candidate, working_tree)
        paths = changed_paths(candidate, working_tree)
        validate_scope(paths)
        ledger = load_json(candidate, LEDGER, working_tree)
        validate_ledger(ledger, candidate, working_tree)
        validate_v1_closure(candidate, working_tree)
        validate_artifacts(load_json(candidate, SCOPE, working_tree),
                           load_json(candidate, AB_MANIFEST, working_tree),
                           load_json(candidate, CONTRACT, working_tree),
                           load_json(candidate, ACCEPTANCE, working_tree),
                           candidate, working_tree)
        if args.phase:
            numbers = PHASE_RANGES[args.phase]
            tasks = ledger["tasks"]
            if any(tasks[number - 1].get("status") not in COMPLETE for number in numbers):
                raise GateError(f"phase {args.phase} is not complete")
        if not args.no_parse_swift:
            parse_changed_swift(paths, candidate, working_tree)
        print(f"PT603 V2 STATIC_PASS: candidate={candidate_commit} tree={candidate_tree} changedPaths={len(paths)}")
        print("PT603 V2 SOURCE: CODE_DONE")
        print("PT603 V2 UNIT: NOT_RUN (XCTest/Xcode host execution remains external)")
        print("PT603 V2 EXTERNAL: PENDING_JAX (Archive, host, device, visual and Instruments evidence)")
        print("PT603 V2 TAG: not created automatically")
        return 0
    except BlockedEnvironment as error:
        print(f"PT603 V2 BLOCKED_ENV: {error}", file=sys.stderr)
        return 78
    except (GateError, OSError, json.JSONDecodeError) as error:
        print(f"PT603 V2 FAIL: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
