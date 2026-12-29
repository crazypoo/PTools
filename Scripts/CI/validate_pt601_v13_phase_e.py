#!/usr/bin/env python3
"""Static gate for PT601-V13 Phase E (evidence restoration and release policy)."""

from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def fail(message: str) -> None:
    print(f"FAIL [PT601_V13_PHASE_E] {message}", file=sys.stderr)
    raise SystemExit(1)


def run(script: str) -> None:
    result = subprocess.run([sys.executable, str(ROOT / script)], cwd=ROOT, text=True, capture_output=True)
    if result.returncode:
        fail(result.stderr.strip() or f"{script} failed")


def main() -> int:
    for script in (
        "Scripts/CI/validate_pt601_v13_phase_a.py",
        "Scripts/CI/validate_pt601_v13_phase_b.py",
        "Scripts/CI/validate_pt601_v13_phase_c.py",
        "Scripts/CI/validate_pt601_v13_phase_d.py",
    ):
        run(script)

    evidence_path = ROOT / "Data/pt601-v13-regression-evidence.json"
    try:
        evidence = json.loads(evidence_path.read_text(encoding="utf-8"))
        ledger = json.loads((ROOT / "Data/pt601-v13-task-ledger.json").read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        fail(f"cannot load regression evidence or ledger: {error}")

    if evidence.get("schema") != "PT601-V13-Regression-Evidence/1":
        fail("regression evidence schema mismatch")
    statuses = evidence.get("externalValidation", {})
    if set(statuses) != {"consumer", "archive", "runtime", "device"} or any(value != "PENDING_JAX" for value in statuses.values()):
        fail("external evidence must remain explicitly PENDING_JAX until user validation")
    if ledger.get("protectedTag") != "4eb621ff583cb9ffb6f12a5a605ef81a31e18888":
        fail("protected tag contract changed")
    workflow = (ROOT / ".github/workflows/release-validation.yml").read_text(encoding="utf-8")
    if "validate_pt601_release_gate.py" not in workflow or "--require-complete" not in workflow:
        fail("release workflow is not fail-closed on the V13 gate")
    if subprocess.run(["git", "diff", "--check"], cwd=ROOT, capture_output=True).returncode != 0:
        fail("git diff --check failed")

    print("PASS [PT601_V13_PHASE_E] sourceEvidence=restored externalEvidence=PENDING_JAX tagPolicy=JAX_DECIDES")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
