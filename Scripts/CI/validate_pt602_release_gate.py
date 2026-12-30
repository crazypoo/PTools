#!/usr/bin/env python3
"""Candidate-aware current release gate for PTools 6.0.2 Debug V3.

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

V3_ALLOWED_PREFIXES = [
    "Data/pt602-v3-",
    "Scripts/CI/validate_pt602_v3",
]
V3_ALLOWED_EXACT = {
    "ROADMAP.md",
    "PooTools.xcodeproj/project.pbxproj",
    "PooToolsSource/Inspector/Resources/Inspector.xcstrings",
    "PooToolsSource/PToolsLocalization/Resources/Localizable.xcstrings",
}


def run(*args: str) -> str:
    return subprocess.check_output(args, cwd=ROOT, text=True).strip()


def git(*args: str) -> tuple[int, str]:
    result = subprocess.run(["git", *args], cwd=ROOT, text=True,
                            capture_output=True, check=False)
    return result.returncode, (result.stdout + result.stderr).strip()


def git_nul(*args: str) -> tuple[int, bytes, str]:
    result = subprocess.run(["git", *args], cwd=ROOT, capture_output=True, check=False)
    error = result.stderr.decode("utf-8", errors="replace").strip()
    return result.returncode, result.stdout, error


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


def paths_from_name_status(payload: bytes) -> set[str]:
    """Return both sides of Git rename/copy records from NUL-delimited output."""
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
    """Return all paths from NUL-delimited porcelain status, including renames."""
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


def changed_paths(baseline: str, candidate: str, include_working_tree: bool) -> list[str]:
    paths: set[str] = set()
    code, payload, error = git_nul("diff", "--name-status", "-z", "--find-renames", f"{baseline}..{candidate}")
    if code != 0:
        raise RuntimeError(error or "cannot inspect candidate diff")
    paths.update(paths_from_name_status(payload))
    if include_working_tree:
        for args in (("diff", "--name-status", "-z", candidate),
                     ("diff", "--cached", "--name-status", "-z", candidate)):
            code, payload, error = git_nul(*args)
            if code != 0:
                raise RuntimeError(error or "cannot inspect working tree diff")
            paths.update(paths_from_name_status(payload))
        code, payload, error = git_nul("status", "--porcelain=v1", "--untracked-files=all", "-z")
        if code != 0:
            raise RuntimeError(error or "cannot inspect working tree status")
        paths.update(paths_from_porcelain(payload))
    return sorted(paths)


def candidate_text(candidate: str, relative: str, include_working_tree: bool) -> str:
    if include_working_tree and candidate == run("git", "rev-parse", "HEAD"):
        path = ROOT / relative
        if path.is_file():
            return path.read_text(encoding="utf-8")
    return run("git", "show", f"{candidate}:{relative}")


def check_scope(paths: list[str], allowed: list[str]) -> str | None:
    outside = [
        path for path in paths
        if path not in V3_ALLOWED_EXACT
        and not any(path.startswith(prefix) for prefix in [*allowed, *V3_ALLOWED_PREFIXES])
    ]
    return f"out-of-scope changes: {', '.join(outside)}" if outside else None


def check_tags(baseline: dict) -> tuple[str | None, int]:
    for tag, expected in baseline["protectedTags"].items():
        code, actual = git("rev-parse", f"{tag}^{{commit}}")
        if code != 0:
            return f"protected tag {tag} is unavailable", 78
        if actual != expected:
            return f"protected tag {tag} changed", 1
    return None, 0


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
        "Scripts/CI/validate_pt602_v3_phase.py": [
            "PT602_V3_LEDGER", "PT602-V3-001..014", "v2Closure"
        ],
        "Data/pt602-v2-task-ledger.json": [
            "PT602-V2-Debug-Task-Ledger/1", "PT602-V2-027"
        ],
        "Data/pt602-v3-task-ledger.json": [
            "PT602-V3-Debug-Final-Task-Ledger/1", "PT602-V3-014", "PT602-V2-032"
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
    try:
        workflow = candidate_text(candidate, ".github/workflows/release-validation.yml", include_working_tree)
    except subprocess.CalledProcessError:
        return "release-validation workflow is missing from the candidate"
    if "validate_pt602_release_gate.py" not in workflow or "validate_pt602_v3_phase.py" not in workflow:
        return "release-validation workflow does not route to the current 6.0.2 V3 gates"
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
    try:
        v3_ledger = json.loads(candidate_text(candidate, "Data/pt602-v3-task-ledger.json", include_working_tree))
    except (json.JSONDecodeError, subprocess.CalledProcessError):
        return "V3 task ledger is not valid JSON"
    expected_v3_ids = [f"PT602-V3-{index:03d}" for index in range(1, 15)]
    v3_tasks = v3_ledger.get("tasks")
    if v3_ledger.get("schema") != "PT602-V3-Debug-Final-Task-Ledger/1" or \
            not isinstance(v3_tasks, list) or [task.get("id") for task in v3_tasks] != expected_v3_ids:
        return "V3 task ledger must contain exactly PT602-V3-001..014"
    if any(task.get("codeStatus") == "DONE" and task.get("staticStatus") != "PASS" for task in v3_tasks):
        return "V3 task ledger contains DONE tasks without static PASS"
    if len(v3_ledger.get("v2Closure", [])) != 32:
        return "V3 task ledger must carry forward V2 001..032"
    for relative in ("README.md", "ROADMAP.md", "CHANGELOG.md", "RELEASE.md"):
        if "PT602-V3" not in candidate_text(candidate, relative, include_working_tree):
            return f"{relative} is missing PT602-V3 release marker"
    return None


def check_parser() -> tuple[bool, str, int]:
    sources = [
        ROOT / "PooToolsSource/PToolsDebugCore/PTDebugCapabilityContracts.swift",
        ROOT / "PooToolsSource/PToolsDebugCore/PTDebugSessionOwnerLedger.swift",
    ]
    swiftc = subprocess.run(["swiftc", "--version"], cwd=ROOT,
                            text=True, capture_output=True, check=False)
    if swiftc.returncode != 0:
        return False, "swiftc unavailable", 78
    result = subprocess.run(
        ["swiftc", "-swift-version", "6", "-parse",
         "-enable-upcoming-feature", "StrictConcurrency", *map(str, sources)],
        cwd=ROOT, text=True, capture_output=True, check=False,
    )
    return result.returncode == 0, result.stderr.strip() or "Foundation parser passed", result.returncode or 0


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
        ancestry_code, _ = git("merge-base", "--is-ancestor", baseline_sha, candidate)
        if ancestry_code != 0:
            return fail("candidate is not descended from the frozen V2 baseline")
        tag_error, tag_code = check_tags(baseline)
        if tag_error:
            return fail(tag_error, tag_code)
        paths = changed_paths(baseline_sha, candidate, args.working_tree)
        if not paths:
            return fail("candidate contains no PT602 changes")
        if error := check_scope(paths, baseline["allowedChangePrefixes"]):
            return fail(error)
        if error := check_contracts(candidate, args.working_tree):
            return fail(error)
        version = candidate_text(candidate, "VERSION", args.working_tree).strip()
        if version != "6.0.2":
            return fail(f"candidate VERSION is {version}, expected 6.0.2")
    except (OSError, RuntimeError, subprocess.CalledProcessError) as error:
        return fail(str(error))

    parser_ok, parser_message, parser_code = check_parser()
    if not parser_ok:
        if parser_code == 78:
            print(f"BLOCKED_ENV [PT602_RELEASE_GATE] {parser_message}")
        else:
            print(f"FAIL [PT602_RELEASE_GATE] {parser_message}")
        return parser_code or 1
    print(f"PASS [PT602_RELEASE_GATE] baseline={baseline_sha[:12]} candidate={candidate[:12]} scope=pass contracts=pass parser=pass")
    print("PENDING_JAX [PT602_RELEASE_GATE] consumer/Archive/runtime/device/performance/tag evidence")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
