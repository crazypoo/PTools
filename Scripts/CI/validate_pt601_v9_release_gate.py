#!/usr/bin/env python3
"""Exact-candidate release gate for PT601-V9.

Static source contracts can be checked here. Consumer build, Archive, runtime,
and device evidence must arrive as a separately captured JSON document bound to
the same candidate revision and source-input digest; this script never creates
or approves a tag.
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GOVERNANCE = ROOT / "Data/pt601-v9-release-governance.json"
EXTERNAL_KEYS = ("consumerMatrix", "archive", "runtime", "device")


def run(command: list[str]) -> tuple[int, str]:
    result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, check=False)
    return result.returncode, (result.stdout + result.stderr).strip()


def git_output(*args: str) -> str:
    result = subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True, check=False)
    return result.stdout.strip() if result.returncode == 0 else ""


def source_digest() -> str:
    from pt601_provenance import source_inputs_digest

    return source_inputs_digest()


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--require-complete", action="store_true")
    parser.add_argument("--evidence", type=Path)
    parser.add_argument("--report-path", type=Path)
    args = parser.parse_args()

    governance = json.loads(GOVERNANCE.read_text(encoding="utf-8"))
    failures: list[str] = []
    checks: list[dict[str, object]] = []

    for name, command in [
        ("v9-contract", [sys.executable, "Scripts/CI/validate_pt601_v9_contract.py"]),
        ("git-diff-check", ["git", "diff", "--check"]),
    ]:
        code, output = run(command)
        checks.append({"name": name, "status": "PASS" if code == 0 else "FAIL", "exitCode": code, "output": output})
        if code != 0:
            failures.append(name)

    candidate_sha = git_output("rev-parse", "HEAD")
    candidate_tree = git_output("write-tree")
    worktree = run(["git", "status", "--porcelain=v1", "--untracked-files=all"])[1]
    digest = source_digest()
    evidence: dict[str, object] | None = None
    if args.evidence:
        evidence_path = args.evidence if args.evidence.is_absolute() else ROOT / args.evidence
        try:
            evidence = json.loads(evidence_path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as error:
            failures.append(f"evidence unreadable: {error}")

    external_status = {key: "PENDING_JAX" for key in EXTERNAL_KEYS}
    if evidence is not None:
        if evidence.get("candidateSHA") != candidate_sha:
            failures.append("evidence candidateSHA does not match HEAD")
        if not candidate_tree or evidence.get("candidateTree") != candidate_tree:
            failures.append("evidence candidateTree does not match current index tree")
        if evidence.get("sourceInputsDigest") != digest:
            failures.append("evidence sourceInputsDigest does not match current source")
        for key in EXTERNAL_KEYS:
            value = evidence.get(key)
            if value != "PASS":
                failures.append(f"evidence {key} is not PASS")
            else:
                external_status[key] = "PASS"
        for key in ("sdk", "host", "run", "artifact", "capturedAt"):
            if not evidence.get(key):
                failures.append(f"evidence missing exact field: {key}")

    pending = [key for key, value in external_status.items() if value != "PASS"]
    if args.require_complete and (pending or worktree):
        if pending:
            failures.append("external evidence remains pending: " + ", ".join(pending))
        if worktree:
            failures.append("working tree is dirty at release hand-off")

    result = "FAIL" if failures else ("PASS" if not pending else "PENDING_JAX")
    report = {
        "schema": "PT601-V9-Release-Gate/1",
        "plan": governance.get("plan"),
        "version": governance.get("version"),
        "candidateSHA": candidate_sha or "UNRESOLVED",
        "candidateTree": candidate_tree or "UNRESOLVED",
        "sourceInputsDigest": digest,
        "worktree": "DIRTY" if worktree else "CLEAN",
        "sourceStatic": "PASS" if not failures else "FAIL",
        "externalEvidence": external_status,
        "result": result,
        "checks": checks,
        "tagPolicy": "JAX_DECIDES",
        "notes": [
            "No commit, push, tag or release action is performed by this gate.",
            "Consumer, Archive, runtime and device evidence must be captured against the exact candidate SHA/tree/digest.",
        ],
    }
    if args.report_path:
        report_path = args.report_path if args.report_path.is_absolute() else ROOT / args.report_path
        report_path.parent.mkdir(parents=True, exist_ok=True)
        report_path.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, ensure_ascii=False, sort_keys=True))
    if failures:
        for failure in failures:
            print(f"FAIL [PT601_V9_RELEASE_GATE] {failure}", file=sys.stderr)
        return 1
    print("PENDING [PT601_V9_RELEASE_GATE] external=" + ",".join(pending))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
