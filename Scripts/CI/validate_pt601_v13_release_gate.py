#!/usr/bin/env python3
"""Single current PT601-V13 release gate.

This gate validates source/static contracts by default.  ``--require-complete``
also requires explicit same-candidate external evidence and therefore cannot
be satisfied by this script alone or by a PENDING_JAX marker.
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
PHASES = (
    "Scripts/CI/validate_pt601_v13_phase_a.py",
    "Scripts/CI/validate_pt601_v13_phase_b.py",
    "Scripts/CI/validate_pt601_v13_phase_c.py",
    "Scripts/CI/validate_pt601_v13_phase_d.py",
    "Scripts/CI/validate_pt601_v13_phase_e.py",
)


def run_script(relative: str) -> tuple[int, str]:
    result = subprocess.run(
        [sys.executable, str(ROOT / relative)],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=False,
    )
    return result.returncode, (result.stdout + result.stderr).strip()


def load_provenance() -> dict:
    result = subprocess.run(
        [sys.executable, str(ROOT / "Scripts/CI/pt601_v13_provenance.py"), "--json"],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=False,
    )
    if result.returncode != 0:
        raise RuntimeError((result.stdout + result.stderr).strip())
    return json.loads(result.stdout)


def validate_external(path: Path, attestation: dict) -> tuple[bool, str]:
    if not path.is_file():
        return False, f"missing external evidence: {path}"
    try:
        evidence = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        return False, f"invalid external evidence: {error}"
    candidate = evidence.get("candidate", {})
    expected = attestation.get("candidate", {})
    for key in ("sha", "tree", "digest"):
        if candidate.get(key) != expected.get(key):
            return False, f"external evidence candidate.{key} does not match current candidate"
    statuses = evidence.get("statuses", {})
    required = ("consumer", "archive", "runtime", "device")
    if any(statuses.get(key) != "PASS" for key in required):
        return False, "external evidence must mark consumer/archive/runtime/device as PASS"
    return True, "same-candidate external evidence accepted"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--allow-dirty", action="store_true")
    parser.add_argument("--require-complete", action="store_true")
    parser.add_argument("--evidence", type=Path)
    parser.add_argument("--write-report", type=Path)
    args = parser.parse_args()

    for phase in PHASES:
        code, output = run_script(phase)
        if output:
            print(output)
        if code != 0:
            return code

    try:
        attestation = load_provenance()
        ledger = json.loads((ROOT / "Data/pt601-v13-task-ledger.json").read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError, RuntimeError) as error:
        print(f"FAIL [PT601_V13_RELEASE] {error}", file=sys.stderr)
        return 1

    if attestation.get("candidate", {}).get("workingTree") == "DIRTY" and not args.allow_dirty:
        print("BLOCKED_ENV [PT601_V13_RELEASE] working tree is dirty; use --allow-dirty for source checks", file=sys.stderr)
        return 78

    for task in ledger.get("tasks", []):
        if task.get("sourceStatus") not in {"CODE_DONE", "NO_CHANGE_VERIFIED"}:
            print(f"FAIL [PT601_V13_RELEASE] source task is not closed: {task.get('id')}", file=sys.stderr)
            return 1

    evidence_status = "PENDING_JAX"
    evidence_message = "consumer/archive/runtime/device evidence remains PENDING_JAX"
    if args.evidence:
        valid, evidence_message = validate_external(args.evidence, attestation)
        if not valid:
            print(f"FAIL [PT601_V13_RELEASE] {evidence_message}", file=sys.stderr)
            return 1
        evidence_status = "PASS"
    elif args.require_complete:
        print("FAIL [PT601_V13_RELEASE] --require-complete needs --evidence from the same SHA/tree/digest", file=sys.stderr)
        return 1

    report = {
        "schema": "PT601-V13-Release-Gate-Report/1",
        "sourceTasks": len(ledger.get("tasks", [])),
        "sourceClosed": True,
        "candidate": attestation.get("candidate"),
        "protectedTag": attestation.get("protectedTag"),
        "externalValidation": evidence_status,
        "evidenceMessage": evidence_message,
        "tagPolicy": "JAX_DECIDES",
    }
    if args.write_report:
        destination = args.write_report if args.write_report.is_absolute() else ROOT / args.write_report
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_text(json.dumps(report, ensure_ascii=False, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    print(f"PASS [PT601_V13_RELEASE] sourceTasks={report['sourceTasks']} externalValidation={evidence_status}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
