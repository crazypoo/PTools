#!/usr/bin/env python3
"""Current PT601-V14 source/release gate.

Source checks are local and deterministic. External consumer, Archive, runtime
and device evidence is accepted only when a manually supplied JSON artifact is
bound to this exact SHA/tree/source digest and each row contains independently
hashable artifacts and logs.
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
PHASES = (
    "Scripts/CI/validate_pt601_v14_phase_a.py",
    "Scripts/CI/validate_pt601_v14_phase_b.py",
    "Scripts/CI/validate_pt601_v14_phase_c.py",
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
    result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, check=False)
    return result.returncode, (result.stdout + result.stderr).strip()


def load_json(relative: str) -> dict:
    return json.loads((ROOT / relative).read_text(encoding="utf-8"))


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--allow-dirty", action="store_true")
    parser.add_argument("--require-complete", action="store_true")
    parser.add_argument("--evidence", type=Path)
    parser.add_argument("--write-report", type=Path)
    args = parser.parse_args()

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

    provenance_code, provenance_output = run((sys.executable, "Scripts/CI/pt601_v14_provenance.py", "--json"))
    if provenance_code != 0:
        if provenance_code == 78:
            blocked.append("v14-provenance")
        else:
            failures.append("v14-provenance")
        return 78 if blocked and not failures else 1
    try:
        attestation = json.loads(provenance_output)
        ledger = load_json("Data/pt601-v14-task-ledger.json")
    except (OSError, json.JSONDecodeError) as error:
        print(f"FAIL [PT601_V14_RELEASE] {error}", file=sys.stderr)
        return 1

    if attestation.get("candidate", {}).get("workingTree") == "DIRTY" and not args.allow_dirty:
        print("BLOCKED_ENV [PT601_V14_RELEASE] working tree is dirty; use --allow-dirty for source checks", file=sys.stderr)
        return 78
    if attestation.get("historicalSelfReference") and not args.allow_dirty:
        print("BLOCKED_ENV [PT601_V14_RELEASE] candidate is still the historical basedOn revision", file=sys.stderr)
        return 78
    if any(task.get("sourceStatus") not in {"CODE_DONE", "NO_CHANGE_VERIFIED"} for task in ledger.get("tasks", [])):
        failures.append("v14 task ledger has open source tasks")

    evidence_status = "PENDING_JAX"
    evidence_message = "consumer/archive/runtime/device evidence remains PENDING_JAX"
    if args.evidence:
        from validate_pt601_v13_release_gate import validate_external

        valid, evidence_message = validate_external(args.evidence, attestation)
        if not valid:
            failures.append(f"external evidence: {evidence_message}")
        else:
            evidence_status = "PASS"
    elif args.require_complete:
        failures.append("--require-complete needs --evidence from the same SHA/tree/digest")

    report = {
        "schema": "PT601-V14-Release-Gate-Report/1",
        "sourceTasks": len(ledger.get("tasks", [])),
        "sourceClosed": not any(task.get("sourceStatus") not in {"CODE_DONE", "NO_CHANGE_VERIFIED"} for task in ledger.get("tasks", [])),
        "candidate": attestation.get("candidate"),
        "protectedTag": attestation.get("protectedTag"),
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
        print(f"FAIL [PT601_V14_RELEASE] failures={len(failures)} blocked={len(blocked)}", file=sys.stderr)
        return 1
    if blocked:
        print(f"BLOCKED_ENV [PT601_V14_RELEASE] checks={','.join(blocked)}", file=sys.stderr)
        return 78
    print(f"PASS [PT601_V14_RELEASE] sourceTasks={report['sourceTasks']} externalValidation={evidence_status}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
