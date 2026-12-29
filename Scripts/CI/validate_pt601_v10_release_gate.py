#!/usr/bin/env python3
"""Current PT601-V10 release gate.

Static checks are exact-candidate checks. Consumer, Archive, runtime and device
evidence must be supplied independently by Jax and bound to the same SHA/tree
and source digest. This command never commits, tags, pushes, or starts Actions.
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GOVERNANCE = ROOT / "Data/pt601-v10-release-governance.json"
EXTERNAL_KEYS = ("consumerMatrix", "archive", "runtime", "device")


def run(command: list[str]) -> tuple[int, str]:
    result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, check=False)
    return result.returncode, (result.stdout + result.stderr).strip()


def git_output(*args: str) -> str:
    result = subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True, check=False)
    return result.stdout.strip() if result.returncode == 0 else ""


def candidate_tree() -> str:
    """Return a stable tree without requiring a writable .git/index lock."""
    staged = git_output("diff", "--cached", "--name-only")
    if staged:
        return "INDEX_DIRTY:" + git_output("rev-parse", "HEAD^{tree}")
    return git_output("rev-parse", "HEAD^{tree}")


def source_digest() -> str:
    from pt601_provenance import source_inputs_digest
    return source_inputs_digest()


def evidence_status(value: object) -> str:
    if isinstance(value, dict) and value.get("status") == "PASS":
        required = ("sha256", "log", "sdk", "target", "capturedAt")
        return "PASS" if all(value.get(key) for key in required) else "INVALID"
    return "PENDING_JAX"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--require-complete", action="store_true")
    parser.add_argument("--evidence", type=Path)
    parser.add_argument("--report-path", type=Path)
    args = parser.parse_args()

    governance = json.loads(GOVERNANCE.read_text(encoding="utf-8"))
    failures: list[str] = []
    blocked: list[str] = []
    checks: list[dict[str, object]] = []
    commands = [
        ("v10-contract", [sys.executable, "Scripts/CI/validate_pt601_v10_contract.py"]),
        ("spm-graph", [sys.executable, "Scripts/CI/validate_pt601_spm_graph.py"]),
        ("foundation-registry", [sys.executable, "Scripts/CI/validate_pt601_foundation_product_registry.py"]),
        ("demo-coverage", [sys.executable, "Scripts/Example/validate_demo_coverage.py", "--check", "--verify-only"]),
        ("v9-behavior-crosswalk", [sys.executable, "Scripts/CI/validate_pt601_v9_behavior_crosswalk.py"]),
        ("v10-semantic-evidence", [sys.executable, "Scripts/CI/validate_pt601_v10_semantic_evidence.py"]),
        ("api-diff-contract", [sys.executable, "Scripts/CI/validate_pt6_api_diff_contract.py"]),
        ("git-diff-check", ["git", "diff", "--check"]),
    ]
    for name, command in commands:
        code, output = run(command)
        status = "PASS" if code == 0 else ("BLOCKED_ENV" if code == 78 else "FAIL")
        checks.append({"name": name, "status": status, "exitCode": code, "output": output})
        if code == 78:
            blocked.append(name)
        elif code != 0:
            failures.append(name)

    candidate_sha = git_output("rev-parse", "HEAD")
    candidate_tree_value = candidate_tree()
    digest = source_digest()
    worktree_entries = git_output("status", "--porcelain=v1", "--untracked-files=all")
    evidence: dict[str, object] | None = None
    if args.evidence:
        path = args.evidence if args.evidence.is_absolute() else ROOT / args.evidence
        try:
            evidence = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as error:
            failures.append(f"evidence unreadable: {error}")

    external = {key: "PENDING_JAX" for key in EXTERNAL_KEYS}
    if evidence is not None:
        if evidence.get("candidateSHA") != candidate_sha:
            failures.append("evidence candidateSHA mismatch")
        if evidence.get("candidateTree") != candidate_tree_value:
            failures.append("evidence candidateTree mismatch")
        if evidence.get("sourceInputsDigest") != digest:
            failures.append("evidence sourceInputsDigest mismatch")
        for key in EXTERNAL_KEYS:
            status = evidence_status(evidence.get(key))
            external[key] = status
            if status != "PASS":
                failures.append(f"evidence {key} is {status}")
    pending = [key for key, value in external.items() if value != "PASS"]
    ledger = json.loads((ROOT / "Data/pt601-v10-task-ledger.json").read_text(encoding="utf-8"))
    incomplete_tasks = [task["id"] for task in ledger["tasks"] if task.get("sourceStatus") == "TODO"]

    if args.require_complete:
        if pending:
            failures.append("external evidence remains pending: " + ", ".join(pending))
        if worktree_entries:
            failures.append("working tree is dirty at release hand-off")
        if incomplete_tasks:
            failures.append("source tasks remain TODO: " + ", ".join(incomplete_tasks))

    result = "FAIL" if failures else ("BLOCKED_ENV" if blocked else ("PASS" if args.require_complete else "PENDING_JAX"))
    report = {
        "schema": "PT601-V10-Release-Gate/1",
        "plan": governance.get("plan"),
        "version": governance.get("version"),
        "candidateSHA": candidate_sha or "UNRESOLVED",
        "candidateTree": candidate_tree_value or "UNRESOLVED",
        "sourceInputsDigest": digest,
        "worktree": "DIRTY" if worktree_entries else "CLEAN",
        "sourceStatic": "PASS" if not failures and not blocked else ("BLOCKED_ENV" if blocked and not failures else "FAIL"),
        "externalEvidence": external,
        "incompleteSourceTasks": incomplete_tasks,
        "result": result,
        "checks": checks,
        "tagPolicy": "JAX_DECIDES",
        "notes": [
            "Verify-only mode never writes tracked reports unless --report-path is explicitly supplied.",
            "Consumer, Archive, runtime and device evidence remain PENDING_JAX until independently captured.",
        ],
    }
    if args.report_path:
        report_path = args.report_path if args.report_path.is_absolute() else ROOT / args.report_path
        report_path.parent.mkdir(parents=True, exist_ok=True)
        report_path.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, ensure_ascii=False, sort_keys=True))
    if failures:
        for failure in failures:
            print(f"FAIL [PT601_V10_RELEASE_GATE] {failure}", file=sys.stderr)
        return 1
    if blocked:
        print("BLOCKED_ENV [PT601_V10_RELEASE_GATE] " + ", ".join(blocked), file=sys.stderr)
        return 78
    print("PENDING [PT601_V10_RELEASE_GATE] external=" + ",".join(pending))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
