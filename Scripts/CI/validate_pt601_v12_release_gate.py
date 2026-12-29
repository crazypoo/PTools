#!/usr/bin/env python3
"""Run the source-side V12 handoff gate without pretending to run device tests."""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def run(script: str) -> tuple[int, str]:
    result = subprocess.run(
        [sys.executable, str(ROOT / script)],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=False,
    )
    output = (result.stdout + result.stderr).strip()
    return result.returncode, output


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--allow-dirty", action="store_true")
    args = parser.parse_args()

    for script in (
        "Scripts/CI/validate_pt601_v12_contract.py",
        "Scripts/CI/validate_pt601_v12_phase_e.py",
        "Scripts/CI/validate_pt601_v12_phase_f.py",
    ):
        code, output = run(script)
        if code != 0:
            print(output, file=sys.stderr)
            return code
        print(output)

    provenance = subprocess.run(
        [sys.executable, str(ROOT / "Scripts/CI/pt601_v12_provenance.py"), "--json"],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=False,
    )
    if provenance.returncode != 0:
        print(provenance.stdout + provenance.stderr, file=sys.stderr)
        return provenance.returncode
    try:
        attestation = json.loads(provenance.stdout)
    except json.JSONDecodeError as error:
        print(f"FAIL [PT601_V12_RELEASE] invalid provenance JSON: {error}", file=sys.stderr)
        return 1

    if attestation.get("candidate", {}).get("workingTree") == "DIRTY" and not args.allow_dirty:
        print("BLOCKED_ENV [PT601_V12_RELEASE] working tree is dirty; rerun with --allow-dirty for source-side checks", file=sys.stderr)
        return 78

    ledger = json.loads((ROOT / "Data/pt601-v12-task-ledger.json").read_text(encoding="utf-8"))
    pending = []
    for task in ledger["tasks"]:
        if task["sourceStatus"] not in {"CODE_DONE", "NO_CHANGE_VERIFIED"}:
            print(f"FAIL [PT601_V12_RELEASE] source task is not closed: {task['id']}", file=sys.stderr)
            return 1
        pending.extend(
            status for status in (task["unitStatus"], task["consumerStatus"], task["archiveStatus"], task["deviceStatus"])
            if status == "PENDING_JAX"
        )

    report = {
        "schema": "PT601-V12-Release-Gate-Report/1",
        "sourceTasks": len(ledger["tasks"]),
        "sourceClosed": True,
        "provenance": attestation,
        "externalValidation": "PENDING_JAX",
        "pendingExternalChecks": len(pending),
    }
    report_path = ROOT / "report/PT601/pt601-v12-release-gate.json"
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text(json.dumps(report, ensure_ascii=False, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    print(f"PASS [PT601_V12_RELEASE] sourceTasks={len(ledger['tasks'])} externalValidation=PENDING_JAX")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
