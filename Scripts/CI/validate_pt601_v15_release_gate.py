#!/usr/bin/env python3
"""Current PT601-V15 source/release gate.

The source side is deterministic and may be run on a dirty implementation
worktree with ``--allow-dirty``. A complete release handoff additionally needs
clean exact-candidate source and structured external evidence supplied by Jax.
This command never creates, pushes or approves a Git tag.
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
PHASES = (
    "Scripts/CI/validate_pt601_v15_phase_a.py",
    "Scripts/CI/validate_pt601_v15_phase_b.py",
    "Scripts/CI/validate_pt601_v15_phase_c.py",
)
CORE_CHECKS = (
    ("v13-phase-a", (sys.executable, "Scripts/CI/validate_pt601_v13_phase_a.py")),
    ("v13-phase-b", (sys.executable, "Scripts/CI/validate_pt601_v13_phase_b.py")),
    ("v13-phase-c", (sys.executable, "Scripts/CI/validate_pt601_v13_phase_c.py")),
    ("v13-phase-d", (sys.executable, "Scripts/CI/validate_pt601_v13_phase_d.py")),
    ("v2-phase-e-safety", (sys.executable, "Scripts/CI/validate_pt601_v2_phase_e.py")),
    ("v3-phase-b", (sys.executable, "Scripts/CI/validate_pt601_v3_phase_b.py")),
    ("demo-coverage", (sys.executable, "Scripts/Example/validate_demo_coverage.py", "--check", "--verify-only")),
    ("string-catalog", (sys.executable, "Scripts/Localization/validate_string_catalog.py")),
    ("docs-audit", (sys.executable, "Scripts/Docs/audit_docs.py", "--check")),
    ("spm-graph", (sys.executable, "Scripts/CI/validate_pt601_spm_graph.py")),
    ("api-diff", (sys.executable, "Scripts/CI/validate_pt6_api_diff_contract.py")),
    ("privacy-manifest", (sys.executable, "Scripts/CI/validate_pt6_privacy_contract.py")),
)


def run(command: tuple[str, ...]) -> tuple[int, str]:
    try:
        result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, check=False)
    except OSError as error:
        return 78, f"BLOCKED_ENV [PT601_V15_RELEASE] command unavailable: {error}"
    return result.returncode, (result.stdout + result.stderr).strip()


def load_json(relative: str) -> dict:
    return json.loads((ROOT / relative).read_text(encoding="utf-8"))


def load_provenance(require_clean: bool = False) -> tuple[int, dict | None, str]:
    command = [sys.executable, "Scripts/CI/pt601_v15_provenance.py", "--json"]
    if require_clean:
        command.append("--require-clean")
    code, output = run(tuple(command))
    if code:
        return code, None, output
    try:
        return 0, json.loads(output), output
    except json.JSONDecodeError as error:
        return 1, None, f"invalid V15 provenance JSON: {error}"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--allow-dirty", action="store_true")
    parser.add_argument("--source-only", action="store_true", help="tag push mode; do not run external evidence")
    parser.add_argument(
        "--portable-source",
        action="store_true",
        help="portable source mode; do not require Apple SDK or external evidence",
    )
    parser.add_argument("--require-complete", action="store_true")
    parser.add_argument("--evidence", type=Path)
    parser.add_argument("--write-report", type=Path)
    args = parser.parse_args()

    source_mode = args.source_only or args.portable_source
    if source_mode and (args.require_complete or args.evidence):
        print("FAIL [PT601_V15_RELEASE] source-only/portable-source cannot be combined with external evidence", file=sys.stderr)
        return 1

    failures: list[str] = []
    blocked: list[str] = []
    for phase in PHASES:
        code, output = run((sys.executable, phase))
        if output:
            print(output)
        if code == 78:
            blocked.append(phase)
        elif code != 0:
            failures.append(phase)
    for name, command in CORE_CHECKS:
        code, output = run(command)
        if output:
            print(output)
        if code == 78:
            blocked.append(name)
        elif code != 0:
            failures.append(name)

    if args.require_complete:
        code, output = run((sys.executable, "Scripts/CI/validate_pt601_v15_toolchain.py", "--apple"))
        if output:
            print(output)
        if code == 78:
            blocked.append("apple-toolchain")
        elif code != 0:
            failures.append("apple-toolchain")

    provenance_code, attestation, provenance_output = load_provenance(require_clean=args.require_complete)
    if provenance_output and provenance_code:
        print(provenance_output)
    if provenance_code == 78:
        blocked.append("v15-provenance")
    elif provenance_code != 0 or attestation is None:
        failures.append("v15-provenance")
    try:
        ledger = load_json("Data/pt601-v15-task-ledger.json")
    except (OSError, json.JSONDecodeError) as error:
        print(f"FAIL [PT601_V15_RELEASE] {error}", file=sys.stderr)
        failures.append("v15-ledger")
        ledger = {}

    if attestation is not None:
        if attestation.get("candidate", {}).get("workingTree") == "DIRTY" and not args.allow_dirty:
            blocked.append("dirty-working-tree")
        if attestation.get("historicalSelfReference") and attestation.get("candidate", {}).get("workingTree") == "CLEAN":
            blocked.append("historical-baseline")
    for task in ledger.get("tasks", []):
        if task.get("sourceStatus") not in {"CODE_DONE", "NO_CHANGE_VERIFIED"}:
            failures.append(f"open source task {task.get('id')}")
        if task.get("staticStatus") != "PASS":
            failures.append(f"static task is not PASS {task.get('id')}")

    evidence_status = "NOT_RUN_PORTABLE_SOURCE" if source_mode else "PENDING_JAX"
    evidence_message = (
        "portable source mode intentionally skipped Apple SDK and external validation"
        if source_mode
        else "consumer/archive/runtime/device evidence remains PENDING_JAX"
    )
    if not source_mode and args.evidence:
        if attestation is None:
            failures.append("cannot validate external evidence without provenance")
        else:
            from validate_pt601_v15_external_evidence import validate_external

            valid, evidence_message = validate_external(args.evidence, attestation)
            if not valid:
                failures.append(f"external evidence: {evidence_message}")
            else:
                evidence_status = "PASS"
    elif not source_mode and args.require_complete:
        failures.append("--require-complete needs --evidence from the same SHA/tree/digest")

    report = {
        "schema": "PT601-V15-Release-Gate-Report/1",
        "sourceTasks": len(ledger.get("tasks", [])),
        "sourceClosed": not any(task.get("sourceStatus") not in {"CODE_DONE", "NO_CHANGE_VERIFIED"} for task in ledger.get("tasks", [])),
        "candidate": attestation.get("candidate") if attestation else None,
        "protectedTag": attestation.get("protectedTag") if attestation else None,
        "externalValidation": evidence_status,
        "evidenceMessage": evidence_message,
        "blockedChecks": blocked,
        "failedChecks": failures,
        "tagPolicy": "JAX_DECIDES",
    }
    if args.write_report:
        destination = args.write_report if args.write_report.is_absolute() else ROOT / args.write_report
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_text(json.dumps(report, ensure_ascii=False, indent=2, sort_keys=True) + "\n", encoding="utf-8")

    if failures:
        print(f"FAIL [PT601_V15_RELEASE] failures={len(failures)} blocked={len(blocked)}", file=sys.stderr)
        return 1
    if blocked:
        print(f"BLOCKED_ENV [PT601_V15_RELEASE] checks={','.join(blocked)}", file=sys.stderr)
        return 78
    print(f"PASS [PT601_V15_RELEASE] sourceTasks={report['sourceTasks']} externalValidation={evidence_status}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
