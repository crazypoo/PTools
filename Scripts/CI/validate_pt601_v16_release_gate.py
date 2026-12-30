#!/usr/bin/env python3
"""Current PT601-V16 portable/full source release gate.

Portable source validation never claims an Apple SDK, consumer build, Archive,
runtime or device result.  ``--require-complete`` adds the Apple preflight and
still requires same-candidate structured evidence supplied by Jax.
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
PHASES = (
    "Scripts/CI/validate_pt601_v16_phase_a.py",
    "Scripts/CI/validate_pt601_v16_phase_b.py",
    "Scripts/CI/validate_pt601_v16_phase_c.py",
)


def run(command: tuple[str, ...]) -> tuple[int, str]:
    try:
        result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, check=False)
    except OSError as error:
        return 78, f"BLOCKED_ENV [PT601_V16_RELEASE] command unavailable: {error}"
    return result.returncode, (result.stdout + result.stderr).strip()


def load_json(relative: str) -> dict:
    return json.loads((ROOT / relative).read_text(encoding="utf-8"))


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--allow-dirty", action="store_true")
    parser.add_argument("--source-only", action="store_true", help="compatibility alias for portable source mode")
    parser.add_argument("--portable-source", action="store_true")
    parser.add_argument("--require-complete", action="store_true")
    parser.add_argument("--evidence", type=Path)
    parser.add_argument("--write-report", type=Path)
    args = parser.parse_args()

    source_mode = args.source_only or args.portable_source
    if source_mode and (args.require_complete or args.evidence):
        print("FAIL [PT601_V16_RELEASE] source mode cannot be combined with external evidence", file=sys.stderr)
        return 1

    failures: list[str] = []
    blocked: list[str] = []

    # V15 remains the previous source contract; V16 adds the three current
    # portability/language checks on top of it.
    v15_code, v15_output = run((
        sys.executable,
        "Scripts/CI/validate_pt601_v15_release_gate.py",
        "--portable-source",
        "--allow-dirty",
    ))
    if v15_output:
        print(v15_output)
    if v15_code == 78:
        blocked.append("v15-source-gate")
    elif v15_code:
        failures.append("v15-source-gate")

    # Keep the consumer contract in the canonical release entry point.  This
    # is static-only: it proves the target/scheme/product inventory and direct
    # linkage, but it never claims an Xcode consumer build or device result.
    consumer_code, consumer_output = run((
        sys.executable,
        "Scripts/CI/validate_pt6_consumer_release_contract.py",
    ))
    if consumer_output:
        print(consumer_output)
    if consumer_code == 78:
        blocked.append("pt6-consumer-release-contract")
    elif consumer_code:
        failures.append("pt6-consumer-release-contract")

    for phase in PHASES:
        code, output = run((sys.executable, phase))
        if output:
            print(output)
        if code == 78:
            blocked.append(phase)
        elif code:
            failures.append(phase)

    if args.require_complete:
        code, output = run((sys.executable, "Scripts/CI/validate_pt601_v15_toolchain.py", "--apple"))
        if output:
            print(output)
        if code == 78:
            blocked.append("apple-toolchain")
        elif code:
            failures.append("apple-toolchain")

    try:
        ledger = load_json("Data/pt601-v16-task-ledger.json")
        attestation_code, attestation_output = run((sys.executable, "Scripts/CI/pt601_v16_provenance.py", "--json"))
        attestation = json.loads(attestation_output) if attestation_code == 0 else None
    except (OSError, json.JSONDecodeError) as error:
        print(f"FAIL [PT601_V16_RELEASE] {error}", file=sys.stderr)
        failures.append("v16-metadata")
        ledger = {}
        attestation_code, attestation_output, attestation = 1, "", None
    if attestation_code:
        if attestation_output:
            print(attestation_output)
        if attestation_code == 78:
            blocked.append("v16-provenance")
        else:
            failures.append("v16-provenance")

    if attestation is not None:
        if attestation.get("candidate", {}).get("workingTree") == "DIRTY" and not args.allow_dirty:
            blocked.append("dirty-working-tree")
        if attestation.get("historicalSelfReference") and attestation.get("candidate", {}).get("workingTree") == "CLEAN":
            blocked.append("historical-baseline")

    tasks = ledger.get("tasks", [])
    for task in tasks:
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
            sys.path.insert(0, str(ROOT / "Scripts/CI"))
            from validate_pt601_v15_external_evidence import validate_external
            valid, evidence_message = validate_external(args.evidence, attestation)
            if not valid:
                failures.append(f"external evidence: {evidence_message}")
            else:
                evidence_status = "PASS"
    elif not source_mode and args.require_complete:
        failures.append("--require-complete needs --evidence from the same SHA/tree/digest")

    report = {
        "schema": "PT601-V16-Release-Gate-Report/1",
        "sourceTasks": len(tasks),
        "sourceClosed": not any(task.get("sourceStatus") not in {"CODE_DONE", "NO_CHANGE_VERIFIED"} for task in tasks),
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
        print(f"FAIL [PT601_V16_RELEASE] failures={len(failures)} blocked={len(blocked)}", file=sys.stderr)
        return 1
    if blocked:
        print(f"BLOCKED_ENV [PT601_V16_RELEASE] checks={','.join(blocked)}", file=sys.stderr)
        return 78
    print(f"PASS [PT601_V16_RELEASE] sourceTasks={len(tasks)} externalValidation={evidence_status}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
