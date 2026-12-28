#!/usr/bin/env python3
"""Single, version-aware PT601 release gate.

The gate runs all historical static contracts and the active V8 contract.  It
never creates a commit, tag, release, or external evidence.  Missing toolchains
are reported as BLOCKED_ENV; only independently captured external evidence can
complete the gate.
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
GOVERNANCE = ROOT / "Data/pt601-v8-release-governance.json"
EXTERNAL_KEYS = ("consumerMatrix", "archive", "runtime", "device")
BLOCKED_CODES = {78}


def run(command: list[str]) -> tuple[int, str]:
    result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, check=False)
    return result.returncode, (result.stdout + result.stderr).strip()


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--require-complete", action="store_true")
    parser.add_argument("--report-path", type=Path)
    args = parser.parse_args()

    version = (ROOT / "VERSION").read_text(encoding="utf-8").strip()
    governance = json.loads(GOVERNANCE.read_text(encoding="utf-8"))
    failures: list[str] = []
    blocked: list[str] = []
    outputs: list[dict[str, object]] = []

    commands = [
        ("v2-phase-a", [sys.executable, "Scripts/CI/validate_pt601_v2_phase_a.py"]),
        ("v2-phase-b", [sys.executable, "Scripts/CI/validate_pt601_v2_phase_b.py"]),
        ("v2-phase-c", [sys.executable, "Scripts/CI/validate_pt601_v2_phase_c.py"]),
        ("v2-phase-d", [sys.executable, "Scripts/CI/validate_pt601_v2_phase_d.py"]),
        ("v2-phase-e", [sys.executable, "Scripts/CI/validate_pt601_v2_phase_e.py"]),
        # V2 is a closed historical plan. Its ledger remains bound to the old
        # candidate SHA and must not be re-bound to the current V8 checkout.
        ("v2-phase-f", [sys.executable, "Scripts/CI/validate_pt601_v2_phase_f.py", "--historical"]),
        ("v4-contract", [sys.executable, "Scripts/CI/validate_pt601_v4_contract.py", "--phase", "all"]),
        ("v5-phase-a", [sys.executable, "Scripts/CI/validate_pt601_v5_phase_a.py"]),
        ("v5-phase-b", [sys.executable, "Scripts/CI/validate_pt601_v5_phase_b.py"]),
        ("v5-phase-c", [sys.executable, "Scripts/CI/validate_pt601_v5_phase_c.py"]),
        ("v5-phase-d", [sys.executable, "Scripts/CI/validate_pt601_v5_phase_d.py"]),
        ("v5-phase-e", [sys.executable, "Scripts/CI/validate_pt601_v5_phase_e.py"]),
        ("v5-phase-f", [sys.executable, "Scripts/CI/validate_pt601_v5_phase_f.py"]),
        ("consumer-contract", [sys.executable, "Scripts/CI/validate_pt6_consumer_release_contract.py"]),
        ("spm-graph", [sys.executable, "Scripts/CI/validate_pt601_spm_graph.py"]),
        ("foundation-product-registry", [sys.executable, "Scripts/CI/validate_pt601_foundation_product_registry.py"]),
        ("v8-contract", [sys.executable, "Scripts/CI/validate_pt601_v8_contract.py"]),
        ("v8-behavior-crosswalk", [sys.executable, "Scripts/CI/validate_pt601_v8_behavior_crosswalk.py"]),
        ("v8-tabbar-transition", [sys.executable, "Scripts/CI/validate_pt601_v8_tabbar_transition.py"]),
        ("v8-legacy-runtime", [sys.executable, "Scripts/CI/validate_pt601_v8_legacy_runtime.py"]),
        ("v8-phase-e", [sys.executable, "Scripts/CI/validate_pt601_v8_phase_e.py"]),
        ("v8-handoff", [sys.executable, "Scripts/CI/validate_pt601_v8_handoff.py"]),
        ("v7-contract", [sys.executable, "Scripts/CI/validate_pt601_v7_contract.py", "--phase", "all"]),
    ]
    for name, command in commands:
        code, output = run(command)
        status = "PASS" if code == 0 else ("BLOCKED_ENV" if code in BLOCKED_CODES else "FAIL")
        outputs.append({"name": name, "status": status, "exitCode": code, "output": output})
        if code in BLOCKED_CODES:
            blocked.append(name)
        elif code != 0:
            failures.append(name)

    diff_code, diff_output = run(["git", "diff", "--check"])
    outputs.append({"name": "git-diff-check", "status": "PASS" if diff_code == 0 else "FAIL", "exitCode": diff_code, "output": diff_output})
    if diff_code != 0:
        failures.append("git-diff-check")

    external = governance.get("externalEvidence", {})
    pending = [key for key in EXTERNAL_KEYS if not isinstance(external, dict) or external.get(key) != "PASS"]
    if args.require_complete and pending:
        failures.append("external evidence remains pending: " + ", ".join(pending))
    if args.require_complete:
        status_code, status_output = run(["git", "status", "--porcelain"])
        if status_code != 0 or status_output:
            failures.append("worktree is not clean at release hand-off")

    result = "FAIL" if failures else ("BLOCKED_ENV" if blocked else ("PASS" if args.require_complete else "PENDING_JAX"))
    report = {
        "schema": "PT601-Release-Gate/1",
        "version": version,
        "plan": "PT601-V8-001..054",
        "mode": "complete" if args.require_complete else "static",
        "sourceStatic": "PASS" if not failures and not blocked else ("BLOCKED_ENV" if blocked and not failures else "FAIL"),
        "result": result,
        "blockedEnvironmentChecks": blocked,
        "pendingExternalEvidence": pending,
        "tagPolicy": "JAX_DECIDES",
        "checks": outputs,
        "notes": [
            "This gate never creates, moves or approves a Git tag.",
            "Consumer build, Archive, runtime and real-device evidence remain PENDING_JAX until independently supplied by Jax.",
        ],
    }
    if args.report_path:
        path = args.report_path if args.report_path.is_absolute() else ROOT / args.report_path
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    for item in outputs:
        if item["output"]:
            print(f"[{item['status']}] {item['name']}: {item['output']}")
    print(json.dumps(report, ensure_ascii=False, sort_keys=True))
    if failures:
        for failure in failures:
            print(f"FAIL [PT601_RELEASE_GATE] {failure}", file=sys.stderr)
        return 1
    if blocked:
        print("BLOCKED_ENV [PT601_RELEASE_GATE] " + ", ".join(blocked), file=sys.stderr)
        return 78
    if args.require_complete and pending:
        return 1
    print("PENDING [PT601_RELEASE_GATE] external=" + ",".join(pending))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
