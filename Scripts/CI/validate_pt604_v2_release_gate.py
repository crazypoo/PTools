#!/usr/bin/env python3
"""Fail-closed current candidate gate for PTools 6.0.4 V2.

The 6.0.3 tag and the 6.0.4 V1 commit are immutable anchors.  A working-tree
run is intentionally development feedback only; release validation must bind
the manifest, VERSION, commit and tree to one explicit candidate.
"""

from __future__ import annotations

import argparse
import fnmatch
import json
import subprocess
import sys
from pathlib import Path
from typing import Any


ROOT = Path(__file__).resolve().parents[2]
EXPECTED_VERSION = "6.0.4"
BASELINE = {
    "commit": "25ebb9be427adf60d0a67eb6cb4f5cfdb831e4c6",
    "tree": "824c3d2a0d3eceac61083cb409bb056900657ba7",
    "tag": "6.0.3",
}
V1_ANCHOR = {
    "commit": "4adf1d1a9139f3544aaba659f79a71f03d8dd696",
    "tree": "65011acba938d0c88b780a59bce1724e62cd31fc",
}
SCOPE = "Data/pt604-v2-scope.json"
CONTRACT = "Data/pt604-v2-release-contract.json"
ACCEPTANCE = "Data/pt604-v2-acceptance-matrix.json"
MANIFEST = "Data/pt604-v2-ab-manifest.json"
LEDGER = "Data/pt604-v2-task-ledger.json"
COMPLETE = {"DONE", "NO_CHANGE_VERIFIED"}
PHASE_RANGES = {
    "A": range(1, 6),
    "B": range(6, 13),
    "C": range(13, 18),
    "D": range(18, 23),
    "E": range(23, 26),
    "F": range(26, 31),
}


class GateError(RuntimeError):
    pass


def git(*args: str) -> str:
    result = subprocess.run(
        ["git", *args],
        cwd=ROOT,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )
    if result.returncode:
        raise GateError(result.stderr.strip() or "git command failed")
    return result.stdout.strip()


def git_nul(*args: str) -> bytes:
    result = subprocess.run(
        ["git", *args], cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False
    )
    if result.returncode:
        raise GateError(result.stderr.decode("utf-8", errors="replace").strip() or "git command failed")
    return result.stdout


def load_json(path: Path) -> dict[str, Any]:
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise GateError(f"invalid JSON: {path}: {error}") from error
    if not isinstance(value, dict):
        raise GateError(f"JSON root must be an object: {path}")
    return value


def candidate_bytes(candidate: str | None, relative: str, working_tree: bool) -> bytes:
    if working_tree or not candidate:
        path = ROOT / relative
        if not path.is_file():
            raise GateError(f"working tree is missing {relative}")
        return path.read_bytes()
    result = subprocess.run(
        ["git", "show", f"{candidate}:{relative}"],
        cwd=ROOT,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )
    if result.returncode:
        raise GateError(f"candidate is missing {relative}")
    return result.stdout


def candidate_text(candidate: str | None, relative: str, working_tree: bool) -> str:
    return candidate_bytes(candidate, relative, working_tree).decode("utf-8")


def candidate_json(candidate: str | None, relative: str, working_tree: bool) -> dict[str, Any]:
    try:
        value = json.loads(candidate_text(candidate, relative, working_tree))
    except json.JSONDecodeError as error:
        raise GateError(f"{relative} is not valid JSON: {error}") from error
    if not isinstance(value, dict):
        raise GateError(f"{relative} must contain an object")
    return value


def candidate_has(candidate: str | None, relative: str, working_tree: bool) -> bool:
    if working_tree or not candidate:
        return (ROOT / relative).is_file()
    result = subprocess.run(
        ["git", "cat-file", "-e", f"{candidate}:{relative}"],
        cwd=ROOT,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )
    return result.returncode == 0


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
        paths.update(paths_from_name_status(git_nul("diff", "--name-status", "-z", "--find-renames")))
        paths.update(paths_from_name_status(git_nul("diff", "--cached", "--name-status", "-z", "--find-renames")))
        paths.update(paths_from_porcelain(git_nul("status", "--porcelain=v1", "--untracked-files=all", "-z")))
        return paths
    if not candidate:
        raise GateError("release mode requires --candidate <sha>")
    return paths_from_name_status(
        git_nul("diff", "--name-status", "-z", "--find-renames", f"{V1_ANCHOR['commit']}..{candidate}")
    )


def pattern_matches(path: str, pattern: str) -> bool:
    """Match exact paths and directory globs without accidental prefix matches."""
    if pattern.endswith("/**"):
        prefix = pattern[:-3].rstrip("/")
        return path == prefix or path.startswith(prefix + "/")
    return fnmatch.fnmatchcase(path, pattern)


def validate_anchors() -> None:
    if git("rev-parse", f"{BASELINE['tag']}^{{commit}}") != BASELINE["commit"]:
        raise GateError("6.0.3 tag commit changed")
    if git("rev-parse", f"{BASELINE['tag']}^{{tree}}") != BASELINE["tree"]:
        raise GateError("6.0.3 tag tree changed")
    if git("rev-parse", f"{V1_ANCHOR['commit']}^{{commit}}") != V1_ANCHOR["commit"]:
        raise GateError("PT604 V1 anchor commit is not available")
    if git("rev-parse", f"{V1_ANCHOR['commit']}^{{tree}}") != V1_ANCHOR["tree"]:
        raise GateError("PT604 V1 anchor tree changed")
    result = subprocess.run(
        ["git", "merge-base", "--is-ancestor", BASELINE["commit"], V1_ANCHOR["commit"]],
        cwd=ROOT,
        check=False,
    )
    if result.returncode:
        raise GateError("PT604 V1 anchor does not descend from 6.0.3")


def validate_candidate_binding(candidate: str | None, working_tree: bool) -> tuple[str, str]:
    if working_tree:
        return "WORKING_TREE", "WORKING_TREE"
    if not candidate:
        raise GateError("release mode requires --candidate <sha>")
    commit = git("rev-parse", f"{candidate}^{{commit}}")
    tree = git("rev-parse", f"{candidate}^{{tree}}")
    result = subprocess.run(
        ["git", "merge-base", "--is-ancestor", V1_ANCHOR["commit"], commit],
        cwd=ROOT,
        check=False,
    )
    if result.returncode:
        raise GateError("candidate is not descended from the PT604 V1 anchor")
    return commit, tree


def validate_scope(scope: dict[str, Any], paths: set[str]) -> None:
    if scope.get("schema") != "PT604-V2-High-Frequency-Scope/1" or scope.get("version") != EXPECTED_VERSION:
        raise GateError("V2 scope schema/version is invalid")
    if scope.get("baseline") != BASELINE or scope.get("v1Anchor") != V1_ANCHOR:
        raise GateError("V2 scope anchor is invalid")
    rules = scope.get("scope", {})
    allowed = list(rules.get("allowedSourcePatterns", [])) + list(rules.get("allowedSupportPatterns", []))
    protected = tuple(rules.get("protectedPrefixes", []))
    for path in sorted(paths):
        if path == "VERSION.tmp" or path.endswith("/VERSION.tmp"):
            raise GateError(f"temporary VERSION path is never allowed: {path}")
        if path.startswith(protected):
            raise GateError(f"protected historical path changed: {path}")
        if not any(pattern_matches(path, pattern) for pattern in allowed):
            raise GateError(f"out-of-scope PT604 V2 change: {path}")


def validate_ledger(ledger: dict[str, Any], candidate: str | None, working_tree: bool,
                    phase: str | None, require_complete: bool) -> None:
    if ledger.get("schema") != "PT604-V2-High-Frequency-Task-Ledger/1":
        raise GateError("V2 task ledger schema is invalid")
    if ledger.get("version") != EXPECTED_VERSION or ledger.get("baseline") != BASELINE or ledger.get("v1Anchor") != V1_ANCHOR:
        raise GateError("V2 task ledger anchors/version are invalid")
    tasks = ledger.get("tasks")
    expected = [f"PT604-V2-{index:03d}" for index in range(1, 31)]
    if not isinstance(tasks, list) or [task.get("id") for task in tasks] != expected:
        raise GateError("V2 task ledger must contain PT604-V2-001..030 with no gaps")
    policies = set(ledger.get("statusPolicy", []))
    for index, task in enumerate(tasks, start=1):
        expected_phase = next(name for name, values in PHASE_RANGES.items() if index in values)
        if task.get("phase") != expected_phase or task.get("status") not in policies:
            raise GateError(f"{task.get('id')} has an invalid phase/status")
        if task.get("status") in COMPLETE:
            sources = task.get("sourceFiles")
            if not sources or any(not candidate_has(candidate, source, working_tree) for source in sources):
                raise GateError(f"{task.get('id')} is complete without source evidence")
    required = set(range(1, 31)) if require_complete else set(PHASE_RANGES[phase]) if phase else set()
    for index in sorted(required):
        if tasks[index - 1].get("status") not in COMPLETE:
            raise GateError(f"{tasks[index - 1].get('id')} is not complete")


def validate_artifacts(scope: dict[str, Any], contract: dict[str, Any], acceptance: dict[str, Any],
                       manifest: dict[str, Any], candidate: str | None, working_tree: bool) -> None:
    if contract.get("schema") != "PT604-V2-High-Frequency-Release-Contract/1" or contract.get("version") != EXPECTED_VERSION:
        raise GateError("V2 release contract schema/version is invalid")
    if contract.get("baseline") != BASELINE or contract.get("v1Anchor") != V1_ANCHOR:
        raise GateError("V2 release contract anchors are invalid")
    if contract.get("candidatePolicy", {}).get("requiresExactCommitAndTree") is not True:
        raise GateError("V2 release contract does not require exact candidate binding")
    if acceptance.get("schema") != "PT604-V2-High-Frequency-Acceptance-Matrix/1":
        raise GateError("V2 acceptance matrix schema is invalid")
    if acceptance.get("externalValidation") != "PENDING_JAX" or acceptance.get("rules", {}).get("exactPairedSamples") is not True:
        raise GateError("V2 acceptance matrix must keep runtime evidence external")
    if manifest.get("schema") != "PT604-V2-High-Frequency-AB-Manifest/1":
        raise GateError("V2 A/B manifest schema is invalid")
    host = manifest.get("host", {})
    if not host.get("id") or not host.get("seed") or not host.get("workloadVersion"):
        raise GateError("V2 A/B manifest host binding is incomplete")
    schemes = manifest.get("schemes", [])
    if len(schemes) != 2 or any(scheme.get("configuration") != "Release" for scheme in schemes):
        raise GateError("V2 A/B manifest requires two Release schemes")
    rules = manifest.get("sampleRules", {})
    if not rules.get("pairedSamples") or not rules.get("sameDeviceAndOS") or not rules.get("sameSeed"):
        raise GateError("V2 A/B sample rules are incomplete")
    fixture = manifest.get("fixture", {})
    if not fixture.get("source") or not fixture.get("publicAPIOnly") or fixture.get("privateDependencies") is not False:
        raise GateError("V2 A/B fixture contract is invalid")
    if not candidate_has(candidate, fixture["source"], working_tree):
        raise GateError("V2 A/B fixture source is missing")
    if not working_tree:
        binding = manifest.get("candidate", {})
        actual_commit = git("rev-parse", f"{candidate}^{{commit}}")
        actual_tree = git("rev-parse", f"{candidate}^{{tree}}")
        if binding.get("commit") != actual_commit or binding.get("tree") != actual_tree:
            raise GateError("V2 A/B manifest candidate commit/tree are not exact")
        candidate_scheme = schemes[1].get("revision")
        if candidate_scheme != actual_commit:
            raise GateError("V2 candidate Release scheme is not bound to the exact commit")
    else:
        if manifest.get("candidate", {}).get("commit") == "EXACT_CANDIDATE_REQUIRED":
            print("V2 A/B manifest: development placeholder accepted only in --working-tree mode")


def validate_docs(candidate: str | None, working_tree: bool) -> None:
    for relative in ("README.md", "ROADMAP.md", "CHANGELOG.md", "RELEASE.md"):
        text = candidate_text(candidate, relative, working_tree)
        if EXPECTED_VERSION not in text or "PT604-V2" not in text:
            raise GateError(f"{relative} is missing the PT604 V2 release marker")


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
        paths = changed_paths(args.candidate, args.working_tree)
        scope = candidate_json(args.candidate, SCOPE, args.working_tree)
        validate_scope(scope, paths)
        validate_ledger(candidate_json(args.candidate, LEDGER, args.working_tree), args.candidate, args.working_tree,
                       args.phase, args.require_complete)
        validate_artifacts(scope,
                           candidate_json(args.candidate, CONTRACT, args.working_tree),
                           candidate_json(args.candidate, ACCEPTANCE, args.working_tree),
                           candidate_json(args.candidate, MANIFEST, args.working_tree),
                           args.candidate, args.working_tree)
        if candidate_text(args.candidate, "VERSION", args.working_tree).strip() != EXPECTED_VERSION:
            raise GateError(f"VERSION is not {EXPECTED_VERSION}")
        validate_docs(args.candidate, args.working_tree)
        print(f"PT604 V2 STATIC_GATE: PASS candidate={candidate_commit} tree={candidate_tree} changedPaths={len(paths)}")
        print("PT604 V2 SOURCE: PHASE_BOUNDARY" if args.phase else "PT604 V2 SOURCE: DEVELOPMENT")
        print("PT604 V2 UNIT: NOT_RUN (Jax owns Xcode/XCTest execution)")
        print("PT604 V2 EXTERNAL: PENDING_JAX")
        return 0
    except (GateError, OSError, UnicodeDecodeError) as error:
        print(f"PT604 V2 STATIC_GATE: FAIL: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
