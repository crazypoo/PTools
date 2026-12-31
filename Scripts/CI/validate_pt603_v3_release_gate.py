#!/usr/bin/env python3
"""Fail-closed current source gate for PT603 V3 (001..013).

V1 and V2 gates remain historical validators. This gate resolves the exact
path union from the immutable 6.0.2 baseline through the V1 and V2 anchors and
then admits only explicit V3 artifact paths. A working tree is useful for
development feedback but is never a committed release candidate.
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
V1_ANCHOR = {"commit": "4c9b48bbf15798dc3e239c4b79b463127adf524d", "tree": "8527b4ce6365055e2b750e6fdfe1627824d8d00d"}
V2_ANCHOR = {"commit": "adfedeae02049268e46482829815f43b5a3754f7", "tree": "348ddf89925a216f77f55d3b9ec050a4ebcd546e"}
LEDGER = "Data/pt603-v3-task-ledger.json"
SCOPE = "Data/pt603-v3-scope.json"
CONTRACT = "Data/pt603-v3-release-contract.json"
ACCEPTANCE = "Data/pt603-v3-acceptance-matrix.json"
AB_MANIFEST = "Data/pt603-v3-ab-manifest.json"
V1_LEDGER = "Data/pt603-v1-task-ledger.json"
V2_LEDGER = "Data/pt603-v2-task-ledger.json"
PHASE_RANGES = {"A": range(1, 3), "B": range(3, 7), "C": range(7, 10), "D": range(10, 12), "E": range(12, 14)}
COMPLETE = {"DONE", "NO_CHANGE_VERIFIED"}


class GateError(RuntimeError):
    pass


class BlockedEnvironment(GateError):
    pass


def git(*args: str) -> str:
    result = subprocess.run(["git", *args], cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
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


def candidate_text(candidate: str | None, relative: str, working_tree: bool) -> str:
    if working_tree or not candidate:
        path = ROOT / relative
        if not path.is_file():
            raise GateError(f"working tree is missing {relative}")
        return path.read_text(encoding="utf-8")
    result = subprocess.run(["git", "show", f"{candidate}:{relative}"], cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
    if result.returncode:
        raise GateError(f"candidate is missing {relative}")
    return result.stdout


def candidate_has(candidate: str | None, relative: str, working_tree: bool) -> bool:
    if working_tree or not candidate:
        return (ROOT / relative).is_file()
    result = subprocess.run(["git", "cat-file", "-e", f"{candidate}:{relative}"], cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
    return result.returncode == 0


def load_json(candidate: str | None, relative: str, working_tree: bool) -> dict[str, Any]:
    try:
        value = json.loads(candidate_text(candidate, relative, working_tree))
    except json.JSONDecodeError as error:
        raise GateError(f"{relative} is not valid JSON: {error}") from error
    if not isinstance(value, dict):
        raise GateError(f"{relative} must contain an object")
    return value


def validate_anchors() -> None:
    for label, anchor in (("6.0.2", BASELINE), ("V1", V1_ANCHOR), ("V2", V2_ANCHOR)):
        ref = BASELINE["tag"] if label == "6.0.2" else anchor["commit"]
        if git("rev-parse", f"{ref}^{{commit}}") != anchor["commit"]:
            raise GateError(f"{label} anchor commit does not match the recorded immutable commit")
        if git("rev-parse", f"{ref}^{{tree}}") != anchor["tree"]:
            raise GateError(f"{label} anchor tree does not match the recorded immutable tree")
    for older, newer in ((BASELINE["commit"], V1_ANCHOR["commit"]), (V1_ANCHOR["commit"], V2_ANCHOR["commit"])):
        result = subprocess.run(["git", "merge-base", "--is-ancestor", older, newer], cwd=ROOT, check=False)
        if result.returncode:
            raise GateError(f"anchor {newer} is not descended from {older}")


def history_paths() -> set[str]:
    paths: set[str] = set()
    for left, right in ((BASELINE["commit"], V1_ANCHOR["commit"]), (V1_ANCHOR["commit"], V2_ANCHOR["commit"])):
        paths.update(paths_from_name_status(git_nul("diff", "--name-status", "-z", "--find-renames", f"{left}..{right}")))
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


def validate_scope(paths: set[str], scope: dict[str, Any], history: set[str]) -> None:
    if scope.get("schema") != "PT603-V3-Collection-Scope/1":
        raise GateError("V3 scope schema is invalid")
    if scope.get("baseline") != BASELINE:
        raise GateError("V3 scope baseline is not immutable 6.0.2")
    if scope.get("approvedHistory", [])[0].get("commit") != V1_ANCHOR["commit"] or scope.get("approvedHistory", [])[1].get("commit") != V2_ANCHOR["commit"]:
        raise GateError("V3 scope approved history anchors are invalid")
    allowed = history | set(scope.get("v3AllowedPaths", []))
    protected = tuple(scope.get("protectedPrefixes", []))
    for path in sorted(paths):
        if path.startswith(protected):
            raise GateError(f"protected Debug path changed: {path}")
        if path not in allowed:
            raise GateError(f"out-of-scope PT603 V3 change: {path}")


def validate_candidate_binding(candidate: str | None, working_tree: bool) -> tuple[str, str]:
    if working_tree:
        return "WORKING_TREE", "WORKING_TREE"
    if not candidate:
        raise GateError("candidate binding is missing")
    commit = git("rev-parse", f"{candidate}^{{commit}}")
    tree = git("rev-parse", f"{candidate}^{{tree}}")
    if subprocess.run(["git", "merge-base", "--is-ancestor", BASELINE["commit"], commit], cwd=ROOT, check=False).returncode:
        raise GateError("candidate is not descended from immutable 6.0.2 baseline")
    return commit, tree


def validate_ledger(ledger: dict[str, Any], candidate: str | None, working_tree: bool, required_phase: str | None, require_complete: bool) -> None:
    if ledger.get("schema") != "PT603-V3-Collection-Task-Ledger/1" or ledger.get("version") != EXPECTED_VERSION:
        raise GateError("V3 ledger schema/version is invalid")
    if ledger.get("baseline") != BASELINE:
        raise GateError("V3 ledger baseline is invalid")
    tasks = ledger.get("tasks")
    expected = [f"PT603-V3-{index:03d}" for index in range(1, 14)]
    if not isinstance(tasks, list) or [task.get("id") for task in tasks] != expected:
        raise GateError("V3 ledger must contain PT603-V3-001..013 with no gaps")
    if sum(task.get("priority") == "P0" for task in tasks) != 11 or sum(task.get("priority") == "P1" for task in tasks) != 2:
        raise GateError("V3 ledger priority distribution must be 11 P0 and 2 P1")
    for index, task in enumerate(tasks, start=1):
        expected_phase = next(name for name, values in PHASE_RANGES.items() if index in values)
        if task.get("phase") != expected_phase:
            raise GateError(f"{task.get('id')} has an invalid phase")
        if task.get("status") not in ledger.get("statusPolicy", []):
            raise GateError(f"{task.get('id')} has an unknown status")
        if task.get("status") in COMPLETE:
            sources = task.get("sourceFiles")
            if not sources or any(not candidate_has(candidate, source, working_tree) for source in sources):
                raise GateError(f"{task.get('id')} is complete without non-empty source evidence")
    required = set(range(1, 14)) if require_complete else set(PHASE_RANGES[required_phase]) if required_phase else set()
    for index in sorted(required):
        if tasks[index - 1].get("status") not in COMPLETE:
            raise GateError(f"{tasks[index - 1].get('id')} is not complete")


def validate_historical_closure(candidate: str | None, working_tree: bool) -> None:
    for relative, expected_count, prefix in ((V1_LEDGER, 60, "PT603-V1-"), (V2_LEDGER, 22, "PT603-V2-")):
        ledger = load_json(candidate, relative, working_tree)
        tasks = ledger.get("tasks")
        if not isinstance(tasks, list) or len(tasks) != expected_count or [task.get("id") for task in tasks] != [f"{prefix}{index:03d}" for index in range(1, expected_count + 1)]:
            raise GateError(f"{relative} is not an exact historical closure ledger")
        if any(task.get("status") not in COMPLETE for task in tasks):
            raise GateError(f"{relative} contains an incomplete task")


def validate_artifacts(scope: dict[str, Any], contract: dict[str, Any], acceptance: dict[str, Any], manifest: dict[str, Any], candidate: str | None, working_tree: bool) -> None:
    if scope.get("directProductionConsumers", {}).get("count") != 27 or scope.get("demoConsumers", {}).get("count") != 7:
        raise GateError("V3 scope must carry 27 direct and 7 Demo consumers")
    if contract.get("schema") != "PT603-V3-Collection-Release-Contract/1" or contract.get("version") != EXPECTED_VERSION:
        raise GateError("V3 release contract schema/version is invalid")
    if contract.get("status") != "STATIC_PASS" or contract.get("externalValidation") != "PENDING_JAX":
        raise GateError("V3 release contract must separate static pass from Jax validation")
    if contract.get("baseline") != BASELINE or contract.get("candidatePolicy", {}).get("noParseBypass") is not True:
        raise GateError("V3 release contract candidate policy is invalid")
    if acceptance.get("schema") != "PT603-V3-Collection-Acceptance-Matrix/1" or acceptance.get("status") != "STATIC_MATRIX" or acceptance.get("externalValidation") != "PENDING_JAX":
        raise GateError("V3 acceptance matrix is invalid")
    if len(acceptance.get("workloads", [])) != 3 or acceptance.get("rules", {}).get("noSyntheticMeasurements") is not True:
        raise GateError("V3 acceptance matrix workload/sample policy is invalid")
    if manifest.get("schema") != "PT603-V3-Collection-AB-Manifest/1" or manifest.get("externalValidation") != "PENDING_JAX":
        raise GateError("V3 A/B manifest is invalid")
    fixture = manifest.get("fixture", {})
    if not fixture.get("publicAPIOnly") or fixture.get("privateDependencies") is not False or not candidate_has(candidate, fixture.get("source", ""), working_tree):
        raise GateError("V3 A/B manifest fixture is invalid")


def parse_changed_swift(paths: set[str], candidate: str | None, working_tree: bool) -> None:
    swiftc = shutil.which("swiftc")
    if swiftc is None:
        raise BlockedEnvironment("swiftc is unavailable; parser status is BLOCKED_ENV")
    swift_paths = sorted(path for path in paths if path.endswith(".swift") and candidate_has(candidate, path, working_tree))
    with tempfile.TemporaryDirectory(prefix="pt603-v3-parse-") as temp_dir:
        temp_root = Path(temp_dir)
        for relative in swift_paths:
            source = ROOT / relative if working_tree else temp_root / relative
            if not working_tree:
                source.parent.mkdir(parents=True, exist_ok=True)
                source.write_text(candidate_text(candidate, relative, False), encoding="utf-8")
            result = subprocess.run([swiftc, "-frontend", "-parse", str(source)], cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
            if result.returncode:
                detail = (result.stderr or result.stdout).strip()
                raise GateError(f"Swift parser failed for {relative}: {detail}")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--candidate")
    parser.add_argument("--working-tree", action="store_true")
    parser.add_argument("--phase", choices=tuple(PHASE_RANGES))
    parser.add_argument("--require-complete", action="store_true")
    parser.add_argument("--portable-source", action="store_true", help="accepted for workflow compatibility")
    args = parser.parse_args()
    if args.working_tree == bool(args.candidate):
        parser.error("choose exactly one of --candidate <sha> or --working-tree")
    working_tree = args.working_tree
    candidate = args.candidate
    try:
        validate_anchors()
        candidate_commit, candidate_tree = validate_candidate_binding(candidate, working_tree)
        scope = load_json(candidate, SCOPE, working_tree)
        paths = changed_paths(candidate, working_tree)
        validate_scope(paths, scope, history_paths())
        ledger = load_json(candidate, LEDGER, working_tree)
        validate_ledger(ledger, candidate, working_tree, args.phase, args.require_complete)
        validate_historical_closure(candidate, working_tree)
        validate_artifacts(scope, load_json(candidate, CONTRACT, working_tree), load_json(candidate, ACCEPTANCE, working_tree), load_json(candidate, AB_MANIFEST, working_tree), candidate, working_tree)
        version = candidate_text(candidate, "VERSION", working_tree).strip()
        if version != EXPECTED_VERSION:
            raise GateError(f"candidate VERSION is {version!r}, expected {EXPECTED_VERSION}")
        parse_changed_swift(paths, candidate, working_tree)
        print(f"PT603 V3 STATIC_PASS: candidate={candidate_commit} tree={candidate_tree} changedPaths={len(paths)}")
        print("PT603 V3 SOURCE: CODE_DONE" if args.require_complete else "PT603 V3 SOURCE: PHASE_BOUNDARY")
        print("PT603 V3 UNIT: NOT_RUN (XCTest/Xcode host execution remains external)")
        print("PT603 V3 EXTERNAL: PENDING_JAX (Archive, host, device, visual and Instruments evidence)")
        print("PT603 V3 TAG: not created automatically")
        return 0
    except BlockedEnvironment as error:
        print(f"PT603 V3 BLOCKED_ENV: {error}", file=sys.stderr)
        return 78
    except (GateError, OSError, json.JSONDecodeError) as error:
        print(f"PT603 V3 FAIL: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
