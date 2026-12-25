#!/usr/bin/env python3
"""Fail-closed PT601 V5 static and external hand-off gate."""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
GOVERNANCE = ROOT / "Data/pt601-v5-release-governance.json"
EXTERNAL_KEYS = ("consumerMatrix", "archive", "runtime", "device")


def run(command: list[str]) -> tuple[int, str]:
    result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, check=False)
    return result.returncode, (result.stdout + result.stderr).strip()


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--require-complete", action="store_true")
    parser.add_argument("--report-path", type=Path)
    args = parser.parse_args()

    try:
        governance = json.loads(GOVERNANCE.read_text(encoding="utf-8"))
    except (FileNotFoundError, json.JSONDecodeError) as error:
        print(f"FAIL [PT601_V5_RELEASE_GATE] governance invalid: {error}", file=sys.stderr)
        return 1

    failures: list[str] = []
    commands = [
        [sys.executable, "Scripts/CI/validate_pt601_v5_phase_a.py"],
        [sys.executable, "Scripts/CI/validate_pt601_v5_phase_b.py"],
        [sys.executable, "Scripts/CI/validate_pt601_v5_phase_c.py"],
        [sys.executable, "Scripts/CI/validate_pt601_v5_phase_d.py"],
        [sys.executable, "Scripts/CI/validate_pt601_v5_phase_e.py"],
        [sys.executable, "Scripts/CI/validate_pt601_v5_phase_f.py"],
        [sys.executable, "Scripts/CI/generate_pt601_v5_api_diff.py"],
        [sys.executable, "Scripts/CI/validate_pt6_api_diff_contract.py"],
        [sys.executable, "Scripts/CI/validate_pt6_consumer_release_contract.py"],
    ]
    outputs: list[str] = []
    for command in commands:
        code, output = run(command)
        outputs.append(output)
        if code != 0:
            failures.append("command failed: " + " ".join(command))

    diff_code, diff_output = run(["git", "diff", "--check"])
    outputs.append(diff_output)
    if diff_code != 0:
        failures.append("git diff --check failed")

    external = governance.get("externalEvidence", {})
    if not isinstance(external, dict):
        failures.append("externalEvidence must be an object")
        external = {}
    pending = [key for key in EXTERNAL_KEYS if external.get(key) != "PASS"]
    if args.require_complete and pending:
        failures.append("external evidence remains pending: " + ", ".join(pending))
    if args.require_complete:
        status_code, status_output = run(["git", "status", "--porcelain"])
        outputs.append(status_output)
        if status_code != 0 or status_output:
            failures.append("worktree is not clean at release hand-off")

    report = {
        "schema": "PT601-V5-Release-Gate/1",
        "version": governance.get("version"),
        "sourceStatic": "PASS" if not failures else "FAIL",
        "consumerMatrix": external.get("consumerMatrix", "PENDING_JAX"),
        "archive": external.get("archive", "PENDING_JAX"),
        "runtime": external.get("runtime", "PENDING_JAX"),
        "device": external.get("device", "PENDING_JAX"),
        "tagPolicy": governance.get("tagPolicy", "JAX_DECIDES"),
        "mode": "complete" if args.require_complete else "static",
        "pending": pending,
        "result": "FAIL" if failures else ("PASS" if args.require_complete else "PENDING_JAX"),
        "notes": [
            "This gate never creates, moves or approves a Git tag.",
            "Consumer build, Archive, runtime and real-device evidence remain external hand-off items.",
        ],
    }
    if args.report_path:
        args.report_path.parent.mkdir(parents=True, exist_ok=True)
        args.report_path.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    for output in outputs:
        if output:
            print(output)
    print(json.dumps(report, ensure_ascii=False, sort_keys=True))
    if failures:
        for failure in failures:
            print(f"FAIL [PT601_V5_RELEASE_GATE] {failure}", file=sys.stderr)
        return 1
    print("PENDING [PT601_V5_RELEASE_GATE] static=pass external=" + ",".join(pending))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
