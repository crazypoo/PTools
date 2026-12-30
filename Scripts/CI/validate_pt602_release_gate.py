#!/usr/bin/env python3
"""Candidate-aware current release gate for PTools 6.0.2 Debug V2.

The gate compares an explicit candidate with the frozen V2 baseline. It never
requires HEAD to remain equal to the baseline and it never treats a dirty
working tree as proof of a committed candidate. ``--working-tree`` is an
explicit local-development mode; CI should pass ``--candidate`` after checkout.
Apple/Xcode, host, Archive and device evidence remain external to this gate.
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
BASELINE = ROOT / "Data/pt602-v2-baseline.json"


def run(*args: str) -> str:
    return subprocess.check_output(args, cwd=ROOT, text=True).strip()


def git(*args: str) -> tuple[int, str]:
    result = subprocess.run(["git", *args], cwd=ROOT, text=True,
                            capture_output=True, check=False)
    return result.returncode, (result.stdout + result.stderr).strip()


def fail(message: str, code: int = 1) -> int:
    print(f"FAIL [PT602_RELEASE_GATE] {message}")
    return code


def load_baseline() -> dict:
    try:
        value = json.loads(BASELINE.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise RuntimeError(f"baseline unreadable: {error}") from error
    if value.get("schema") != "PT602-V2-Debug-Baseline/1":
        raise RuntimeError("unexpected V2 baseline schema")
    return value


def changed_paths(baseline: str, candidate: str, include_working_tree: bool) -> list[str]:
    paths: set[str] = set()
    code, output = git("diff", "--name-only", "--find-renames", f"{baseline}..{candidate}")
    if code != 0:
        raise RuntimeError(output or "cannot inspect candidate diff")
    paths.update(line for line in output.splitlines() if line)
    if include_working_tree:
        for args in (("diff", "--name-only", candidate),
                     ("diff", "--cached", "--name-only", candidate)):
            code, output = git(*args)
            if code != 0:
                raise RuntimeError(output or "cannot inspect working tree diff")
            paths.update(line for line in output.splitlines() if line)
        status = subprocess.check_output(
            ("git", "status", "--porcelain=v1", "--untracked-files=all"),
            cwd=ROOT, text=True)
        for line in status.splitlines():
            if not line:
                continue
            path = line[3:].strip()
            if " -> " in path:
                path = path.split(" -> ", 1)[1]
            paths.add(path)
    return sorted(paths)


def candidate_text(candidate: str, relative: str, include_working_tree: bool) -> str:
    if include_working_tree and candidate == run("git", "rev-parse", "HEAD"):
        path = ROOT / relative
        if path.is_file():
            return path.read_text(encoding="utf-8")
    return run("git", "show", f"{candidate}:{relative}")


def check_scope(paths: list[str], allowed: list[str]) -> str | None:
    outside = [path for path in paths if not any(path.startswith(prefix) for prefix in allowed)]
    return f"out-of-scope changes: {', '.join(outside)}" if outside else None


def check_tags(baseline: dict) -> str | None:
    for tag, expected in baseline["protectedTags"].items():
        code, actual = git("rev-parse", f"{tag}^{{commit}}")
        if code != 0 or actual != expected:
            return f"protected tag {tag} changed"
    return None


def check_contracts(candidate: str, include_working_tree: bool) -> str | None:
    files = {
        "PooToolsSource/PToolsDebugCore/PTDebugCapabilityContracts.swift": [
            "PTDebugCapabilityLeaseError", "PTDebugCapabilityLease", "isCollectorBacked"
        ],
        "PooToolsSource/PToolsDebugCore/PTDebugSessionOwnerLedger.swift": [
            "PTDebugCapabilityLeaseKey", "activeCapabilities"
        ],
        "PooToolsSource/Debug/PTDebugFunction.swift": [
            "acquireLease(capability:", "release(_ lease:",
            "updateCapabilityPolicy", "registerCollectorHook", "rollback(_ keys:"
        ],
        "Scripts/CI/validate_pt602_release_gate.py": [
            "--candidate", "--working-tree", "Candidate-aware current release gate"
        ],
        "Scripts/CI/validate_pt602_v2_phase.py": [
            "PT602_V2_LEDGER", "PT602-V2-001..027"
        ],
        "Data/pt602-v2-task-ledger.json": [
            "PT602-V2-Debug-Task-Ledger/1", "PT602-V2-027"
        ],
    }
    for relative, markers in files.items():
        try:
            text = candidate_text(candidate, relative, include_working_tree)
        except subprocess.CalledProcessError:
            return f"missing candidate file: {relative}"
        for marker in markers:
            if marker not in text:
                return f"missing marker {marker!r} in {relative}"
    workflow = (ROOT / ".github/workflows/release-validation.yml").read_text(encoding="utf-8")
    if "validate_pt602_release_gate.py" not in workflow:
        return "release-validation workflow does not route to the current 6.0.2 gate"
    try:
        ledger = json.loads(candidate_text(candidate, "Data/pt602-v2-task-ledger.json", include_working_tree))
    except (json.JSONDecodeError, subprocess.CalledProcessError):
        return "V2 task ledger is not valid JSON"
    expected_ids = [f"PT602-V2-{index:03d}" for index in range(1, 28)]
    tasks = ledger.get("tasks")
    if ledger.get("schema") != "PT602-V2-Debug-Task-Ledger/1" or \
            not isinstance(tasks, list) or [task.get("id") for task in tasks] != expected_ids:
        return "V2 task ledger must contain exactly PT602-V2-001..027"
    if any(task.get("codeStatus") == "DONE" and task.get("staticStatus") != "PASS" for task in tasks):
        return "V2 task ledger contains DONE tasks without static PASS"
    return None


def check_parser() -> tuple[bool, str]:
    sources = [
        ROOT / "PooToolsSource/PToolsDebugCore/PTDebugCapabilityContracts.swift",
        ROOT / "PooToolsSource/PToolsDebugCore/PTDebugSessionOwnerLedger.swift",
    ]
    swiftc = subprocess.run(["swiftc", "--version"], cwd=ROOT,
                            text=True, capture_output=True, check=False)
    if swiftc.returncode != 0:
        return False, "swiftc unavailable"
    result = subprocess.run(
        ["swiftc", "-swift-version", "6", "-parse",
         "-enable-upcoming-feature", "StrictConcurrency", *map(str, sources)],
        cwd=ROOT, text=True, capture_output=True, check=False,
    )
    return result.returncode == 0, result.stderr.strip() or "Foundation parser passed"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--candidate", help="candidate commit/tree-ish; defaults to HEAD")
    parser.add_argument("--working-tree", action="store_true",
                        help="include staged, unstaged and untracked files")
    parser.add_argument("--portable-source", action="store_true",
                        help="accepted compatibility flag; external evidence stays pending")
    args = parser.parse_args()

    try:
        baseline = load_baseline()
        baseline_sha = baseline["commit"]
        candidate = args.candidate or run("git", "rev-parse", "HEAD")
        candidate = run("git", "rev-parse", candidate)
        baseline_tree = run("git", "rev-parse", f"{baseline_sha}^{{tree}}")
        if baseline_tree != baseline["tree"]:
            return fail("frozen baseline tree does not match its recorded tree")
        if check_tags(baseline):
            return fail(check_tags(baseline) or "protected tag check failed")
        paths = changed_paths(baseline_sha, candidate, args.working_tree)
        if not paths:
            return fail("candidate contains no V2 changes")
        if error := check_scope(paths, baseline["allowedChangePrefixes"]):
            return fail(error)
        if error := check_contracts(candidate, args.working_tree):
            return fail(error)
        version = candidate_text(candidate, "VERSION", args.working_tree).strip()
        if version != "6.0.2":
            return fail(f"candidate VERSION is {version}, expected 6.0.2")
    except (OSError, RuntimeError, subprocess.CalledProcessError) as error:
        return fail(str(error))

    parser_ok, parser_message = check_parser()
    if not parser_ok:
        print(f"BLOCKED_ENV [PT602_RELEASE_GATE] {parser_message}")
        return 78
    print(f"PASS [PT602_RELEASE_GATE] baseline={baseline_sha[:12]} candidate={candidate[:12]} scope=pass contracts=pass parser=pass")
    print("PENDING_JAX [PT602_RELEASE_GATE] consumer/Archive/runtime/device/performance/tag evidence")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
