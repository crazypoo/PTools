#!/usr/bin/env python3
"""Fail-closed current source gate for PT603 V4 (001..009).

V1/V2/V3 evidence remains historical. The current candidate must descend from
the immutable V3 anchor and may add only the exact V4 scope. Working-tree mode
is useful for phase feedback, but it can never be release evidence.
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
BASELINE = {"commit":"fd851d48b5be252cc1c2a5b67bf33c4ac257a1d6","tree":"03b6b83b36e49626f9cbdfde87e79b09ed37cfba","tag":"6.0.2"}
V1_ANCHOR = {"commit":"4c9b48bbf15798dc3e239c4b79b463127adf524d","tree":"8527b4ce6365055e2b750e6fdfe1627824d8d00d"}
V2_ANCHOR = {"commit":"adfedeae02049268e46482829815f43b5a3754f7","tree":"348ddf89925a216f77f55d3b9ec050a4ebcd546e"}
V3_ANCHOR = {"commit":"5b09d16dfad0c6cf9f839b35271eedff6eb11763","tree":"965ea25a0043199166c712024a942c6701bc5aa4"}
LEDGER = "Data/pt603-v4-task-ledger.json"
SCOPE = "Data/pt603-v4-scope.json"
CONTRACT = "Data/pt603-v4-release-contract.json"
ACCEPTANCE = "Data/pt603-v4-acceptance-matrix.json"
AB_MANIFEST = "Data/pt603-v4-ab-manifest.json"
V1_LEDGER = "Data/pt603-v1-task-ledger.json"
V2_LEDGER = "Data/pt603-v2-task-ledger.json"
V3_LEDGER = "Data/pt603-v3-task-ledger.json"
V4_FIXTURE = "Tests/Fixtures/PT603CollectionAB/PT603CollectionABHost.swift"
PHASE_RANGES = {"A": range(1, 3), "B": range(3, 5), "C": range(5, 7), "D": range(7, 9), "E": range(9, 10)}
COMPLETE = {"DONE", "NO_CHANGE_VERIFIED"}
HISTORICAL_FILES = (V1_LEDGER, V2_LEDGER, V3_LEDGER)
CURRENT_DOCS = ("README.md", "ROADMAP.md", "CHANGELOG.md", "RELEASE.md")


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


def candidate_bytes(candidate: str | None, relative: str, working_tree: bool) -> bytes:
    if working_tree or not candidate:
        path = ROOT / relative
        if not path.is_file():
            raise GateError(f"working tree is missing {relative}")
        return path.read_bytes()
    result = subprocess.run(["git", "show", f"{candidate}:{relative}"], cwd=ROOT,
                            stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
    if result.returncode:
        raise GateError(f"candidate is missing {relative}")
    return result.stdout


def candidate_text(candidate: str | None, relative: str, working_tree: bool) -> str:
    return candidate_bytes(candidate, relative, working_tree).decode("utf-8")


def candidate_has(candidate: str | None, relative: str, working_tree: bool) -> bool:
    if not isinstance(relative, str) or not relative:
        return False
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


def validate_anchors() -> None:
    for label, anchor in (("6.0.2", BASELINE), ("V1", V1_ANCHOR), ("V2", V2_ANCHOR), ("V3", V3_ANCHOR)):
        ref = BASELINE["tag"] if label == "6.0.2" else anchor["commit"]
        if git("rev-parse", f"{ref}^{{commit}}") != anchor["commit"]:
            raise GateError(f"{label} anchor commit does not match the recorded immutable commit")
        if git("rev-parse", f"{ref}^{{tree}}") != anchor["tree"]:
            raise GateError(f"{label} anchor tree does not match the recorded immutable tree")
    for older, newer in ((BASELINE["commit"], V1_ANCHOR["commit"]),
                         (V1_ANCHOR["commit"], V2_ANCHOR["commit"]),
                         (V2_ANCHOR["commit"], V3_ANCHOR["commit"])):
        if subprocess.run(["git", "merge-base", "--is-ancestor", older, newer], cwd=ROOT, check=False).returncode:
            raise GateError(f"anchor {newer} is not descended from {older}")


def history_paths() -> set[str]:
    paths: set[str] = set()
    for left, right in ((BASELINE["commit"], V1_ANCHOR["commit"]),
                        (V1_ANCHOR["commit"], V2_ANCHOR["commit"]),
                        (V2_ANCHOR["commit"], V3_ANCHOR["commit"])):
        paths.update(paths_from_name_status(git_nul("diff", "--name-status", "-z", "--find-renames", f"{left}..{right}")))
    return paths


def changed_paths(candidate: str | None, working_tree: bool) -> set[str]:
    if working_tree:
        paths: set[str] = set()
        paths.update(paths_from_name_status(git_nul("diff", "--name-status", "-z")))
        paths.update(paths_from_name_status(git_nul("diff", "--cached", "--name-status", "-z")))
        paths.update(paths_from_porcelain(git_nul("status", "--porcelain=v1", "--untracked-files=all", "-z")))
        return paths
    if not candidate:
        raise GateError("use --candidate <sha> or --working-tree")
    return paths_from_name_status(git_nul("diff", "--name-status", "-z", "--find-renames", f"{BASELINE['commit']}..{candidate}"))


def validate_candidate_binding(candidate: str | None, working_tree: bool) -> tuple[str, str]:
    if working_tree:
        return "WORKING_TREE", "WORKING_TREE"
    if not candidate:
        raise GateError("candidate binding is missing")
    commit = git("rev-parse", f"{candidate}^{{commit}}")
    tree = git("rev-parse", f"{candidate}^{{tree}}")
    if subprocess.run(["git", "merge-base", "--is-ancestor", V3_ANCHOR["commit"], commit], cwd=ROOT, check=False).returncode:
        raise GateError("candidate is not descended from the immutable PT603 V3 anchor")
    return commit, tree


def validate_scope(paths: set[str], scope: dict[str, Any], history: set[str]) -> None:
    if scope.get("schema") != "PT603-V4-Collection-Scope/1" or scope.get("version") != EXPECTED_VERSION:
        raise GateError("V4 scope schema/version is invalid")
    if scope.get("baseline") != BASELINE or scope.get("v3Anchor") != V3_ANCHOR:
        raise GateError("V4 scope baseline or V3 anchor is invalid")
    approved = scope.get("approvedHistory", [])
    expected_history = [V1_ANCHOR, V2_ANCHOR, V3_ANCHOR]
    if len(approved) != 3 or any(approved[index].get("commit") != expected_history[index]["commit"] or approved[index].get("tree") != expected_history[index]["tree"] for index in range(3)):
        raise GateError("V4 approved history anchors are invalid")
    allowed = history | set(scope.get("v4AllowedPaths", []))
    protected = tuple(scope.get("protectedPrefixes", []))
    for path in sorted(paths):
        if path.startswith(protected):
            raise GateError(f"protected Debug path changed: {path}")
        if path not in allowed:
            raise GateError(f"out-of-scope PT603 V4 change: {path}")


def validate_ledger(ledger: dict[str, Any], candidate: str | None, working_tree: bool,
                    required_phase: str | None, require_complete: bool) -> None:
    if ledger.get("schema") != "PT603-V4-Collection-Task-Ledger/1" or ledger.get("version") != EXPECTED_VERSION:
        raise GateError("V4 ledger schema/version is invalid")
    if ledger.get("baseline") != BASELINE or ledger.get("v3Anchor") != V3_ANCHOR:
        raise GateError("V4 ledger baseline or V3 anchor is invalid")
    tasks = ledger.get("tasks")
    expected = [f"PT603-V4-{index:03d}" for index in range(1, 10)]
    if not isinstance(tasks, list) or [task.get("id") for task in tasks] != expected:
        raise GateError("V4 ledger must contain PT603-V4-001..009 with no gaps")
    for index, task in enumerate(tasks, start=1):
        expected_phase = next(name for name, values in PHASE_RANGES.items() if index in values)
        if task.get("phase") != expected_phase or task.get("priority") != "P0":
            raise GateError(f"{task.get('id')} has an invalid phase/priority")
        if task.get("status") not in ledger.get("statusPolicy", []):
            raise GateError(f"{task.get('id')} has an unknown status")
        if task.get("status") in COMPLETE:
            sources = task.get("sourceFiles")
            if not sources or any(not candidate_has(candidate, source, working_tree) for source in sources):
                raise GateError(f"{task.get('id')} is complete without non-empty source evidence")
    required = set(range(1, 10)) if require_complete else set(PHASE_RANGES[required_phase]) if required_phase else set()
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
    if not working_tree:
        for relative in HISTORICAL_FILES:
            if candidate_text(candidate, relative, False) != candidate_text(V3_ANCHOR["commit"], relative, False):
                raise GateError(f"historical evidence was rewritten: {relative}")


def validate_artifacts(scope: dict[str, Any], contract: dict[str, Any], acceptance: dict[str, Any],
                       manifest: dict[str, Any], candidate: str | None, working_tree: bool) -> None:
    if scope.get("directProductionConsumers", {}).get("count") != 27 or scope.get("demoConsumers", {}).get("count") != 7:
        raise GateError("V4 scope must carry 27 direct and 7 Demo consumers")
    if contract.get("schema") != "PT603-V4-Collection-Release-Contract/1" or contract.get("version") != EXPECTED_VERSION:
        raise GateError("V4 release contract schema/version is invalid")
    if contract.get("status") != "STATIC_PASS" or contract.get("externalValidation") != "PENDING_JAX":
        raise GateError("V4 release contract must separate static pass from Jax validation")
    if contract.get("baseline") != BASELINE or contract.get("v3Anchor") != V3_ANCHOR or contract.get("candidatePolicy", {}).get("noParseBypass") is not True:
        raise GateError("V4 release contract candidate policy is invalid")
    if acceptance.get("schema") != "PT603-V4-Collection-Acceptance-Matrix/1" or acceptance.get("status") != "STATIC_MATRIX" or acceptance.get("externalValidation") != "PENDING_JAX":
        raise GateError("V4 acceptance matrix is invalid")
    if len(acceptance.get("workloads", [])) != 3 or acceptance.get("rules", {}).get("exactPairedSamples") is not True:
        raise GateError("V4 acceptance matrix workload/sample policy is invalid")
    if manifest.get("schema") != "PT603-V4-Collection-AB-Manifest/1" or manifest.get("externalValidation") != "PENDING_JAX":
        raise GateError("V4 A/B manifest is invalid")
    fixture = manifest.get("fixture", {})
    if fixture.get("source") != V4_FIXTURE or not fixture.get("publicAPIOnly") or fixture.get("privateDependencies") is not False:
        raise GateError("V4 A/B manifest fixture contract is invalid")
    actual_hash = hashlib.sha256(candidate_bytes(candidate, V4_FIXTURE, working_tree)).hexdigest()
    if fixture.get("hash") != actual_hash or fixture.get("sourceHash") != actual_hash:
        raise GateError("V4 A/B manifest fixture hash does not match the candidate source")
    candidate_binding = manifest.get("candidate", {})
    if candidate_binding.get("commit") not in {"SUPPLIED_BY_GATE", "WORKING_TREE"} and not working_tree and candidate_binding.get("commit") != git("rev-parse", f"{candidate}^{{commit}}"):
        raise GateError("V4 manifest candidate commit is not the current candidate")


def validate_current_docs(candidate: str | None, working_tree: bool) -> None:
    for relative in CURRENT_DOCS:
        text = candidate_text(candidate, relative, working_tree)
        if EXPECTED_VERSION not in text:
            raise GateError(f"{relative} has no current 6.0.3 entry")


def parse_changed_swift(paths: set[str], candidate: str | None, working_tree: bool) -> None:
    swiftc = shutil.which("swiftc")
    if swiftc is None:
        raise BlockedEnvironment("swiftc is unavailable; parser status is BLOCKED_ENV")
    swift_paths = sorted(path for path in paths if path.endswith(".swift") and candidate_has(candidate, path, working_tree))
    with tempfile.TemporaryDirectory(prefix="pt603-v4-parse-") as temp_dir:
        temp_root = Path(temp_dir)
        for relative in swift_paths:
            source = ROOT / relative if working_tree else temp_root / relative
            if not working_tree:
                source.parent.mkdir(parents=True, exist_ok=True)
                source.write_bytes(candidate_bytes(candidate, relative, False))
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
    parser.add_argument("--require-complete", action="store_true")
    parser.add_argument("--portable-source", action="store_true", help="accepted for workflow compatibility")
    args = parser.parse_args()
    if args.working_tree == bool(args.candidate):
        parser.error("choose exactly one of --candidate <sha> or --working-tree")
    try:
        validate_anchors()
        candidate_commit, candidate_tree = validate_candidate_binding(args.candidate, args.working_tree)
        scope = load_json(args.candidate, SCOPE, args.working_tree)
        paths = changed_paths(args.candidate, args.working_tree)
        validate_scope(paths, scope, history_paths())
        validate_ledger(load_json(args.candidate, LEDGER, args.working_tree), args.candidate, args.working_tree, args.phase, args.require_complete)
        validate_historical_closure(args.candidate, args.working_tree)
        validate_artifacts(scope,
                           load_json(args.candidate, CONTRACT, args.working_tree),
                           load_json(args.candidate, ACCEPTANCE, args.working_tree),
                           load_json(args.candidate, AB_MANIFEST, args.working_tree),
                           args.candidate, args.working_tree)
        if candidate_text(args.candidate, "VERSION", args.working_tree).strip() != EXPECTED_VERSION:
            raise GateError(f"candidate VERSION is not {EXPECTED_VERSION}")
        validate_current_docs(args.candidate, args.working_tree)
        parse_changed_swift(paths, args.candidate, args.working_tree)
        print(f"PT603 V4 STATIC_PASS: candidate={candidate_commit} tree={candidate_tree} changedPaths={len(paths)}")
        print("PT603 V4 SOURCE: CODE_DONE" if args.require_complete else "PT603 V4 SOURCE: PHASE_BOUNDARY")
        print("PT603 V4 UNIT: NOT_RUN (XCTest/Xcode host execution remains external)")
        print("PT603 V4 EXTERNAL: PENDING_JAX (Archive, host, device, visual and Instruments evidence)")
        print("PT603 V4 TAG: not created automatically")
        return 0
    except BlockedEnvironment as error:
        print(f"PT603 V4 BLOCKED_ENV: {error}", file=sys.stderr)
        return 78
    except (GateError, OSError, json.JSONDecodeError, UnicodeDecodeError) as error:
        print(f"PT603 V4 FAIL: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
