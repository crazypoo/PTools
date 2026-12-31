#!/usr/bin/env python3
"""Version-aware static gate for the PTools 6.0.4 V1 workstream.

This gate intentionally validates the current candidate only. Historical 6.0.3
tags remain an immutable comparison point and are never rewritten by this script.
"""

from __future__ import annotations

import argparse
import fnmatch
import json
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
SCOPE_PATH = ROOT / "Data/pt604-v1-scope.json"
LEDGER_PATH = ROOT / "Data/pt604-v1-task-ledger.json"
VERSION_PATH = ROOT / "VERSION"


def git(*args: str) -> str:
    result = subprocess.run(
        ["git", *args], cwd=ROOT, check=True, text=True,
        stdout=subprocess.PIPE, stderr=subprocess.PIPE
    )
    return result.stdout.strip()


def fail(message: str) -> None:
    raise RuntimeError(message)


def load_json(path: Path) -> dict:
    with path.open(encoding="utf-8") as handle:
        return json.load(handle)


def matches(path: str, patterns: list[str]) -> bool:
    return any(fnmatch.fnmatch(path, pattern) or path.startswith(pattern.rstrip("**")) for pattern in patterns)


def validate(phase: str | None = None, require_complete: bool = False) -> None:
    scope = load_json(SCOPE_PATH)
    ledger = load_json(LEDGER_PATH)

    if VERSION_PATH.read_text(encoding="utf-8").strip() != "6.0.4":
        fail("VERSION must be exactly 6.0.4 for the PT604 candidate")

    baseline = scope["baseline"]
    if git("rev-parse", f'{baseline["tag"]}^{{commit}}') != baseline["commit"]:
        fail("historical baseline tag commit changed")
    if git("rev-parse", f'{baseline["tag"]}^{{tree}}') != baseline["tree"]:
        fail("historical baseline tag tree changed")

    tasks = ledger.get("tasks", [])
    expected_ids = [f"PT604-V1-{index:03d}" for index in range(1, 81)]
    actual_ids = [task.get("id") for task in tasks]
    if actual_ids != expected_ids:
        fail("task ledger must contain PT604-V1-001..080 in order")

    valid_statuses = set(ledger["statusPolicy"])
    if any(task.get("status") not in valid_statuses for task in tasks):
        fail("task ledger contains an unknown status")
    if phase:
        phase_tasks = [task for task in tasks if task.get("phase") == phase]
        if not phase_tasks:
            fail(f"unknown phase: {phase}")
        if any(task.get("status") not in {"DONE", "NO_CHANGE_VERIFIED"} for task in phase_tasks):
            fail(f"phase {phase} contains unfinished tasks")
    if require_complete and any(task.get("status") not in {"DONE", "NO_CHANGE_VERIFIED"} for task in tasks):
        fail("complete release gate requires all PT604 tasks to be closed")

    changed = git("diff", "--name-only", f'{baseline["tag"]}..HEAD').splitlines()
    changed += git("diff", "--name-only").splitlines()
    changed += git("diff", "--name-only", "--cached").splitlines()
    changed += git("ls-files", "--others", "--exclude-standard").splitlines()
    changed = sorted(set(path for path in changed if path))
    allowed = scope["scope"]["allowedSourcePatterns"] + scope["scope"]["allowedSupportPatterns"]
    protected = tuple(scope["scope"].get("protectedHistoricalPaths", []))
    protected_changes = [path for path in changed if path.startswith(protected)]
    if protected_changes:
        fail("protected historical paths changed: " + ", ".join(protected_changes))
    unexpected = [path for path in changed if not matches(path, allowed)]
    if unexpected:
        fail("out-of-scope changed paths: " + ", ".join(unexpected))

    print("PT604-V1 static gate: PASS")
    print(f"baseline: {baseline['tag']} {baseline['commit']} {baseline['tree']}")
    print(f"candidate: {VERSION_PATH.read_text(encoding='utf-8').strip()}")
    print(f"changed paths: {len(changed)}")
    if phase:
        print(f"closed phase: {phase}")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--phase")
    parser.add_argument("--require-complete", action="store_true")
    args = parser.parse_args()
    try:
        validate(phase=args.phase, require_complete=args.require_complete)
    except (RuntimeError, subprocess.CalledProcessError) as error:
        print(f"PT604-V1 static gate: FAIL: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
