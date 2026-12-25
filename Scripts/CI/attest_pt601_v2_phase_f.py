#!/usr/bin/env python3
"""Create a clean-checkout attestation outside the tracked V2 ledger."""

from __future__ import annotations

import argparse
import json
import subprocess
from datetime import datetime, timezone
from pathlib import Path

from generate_pt601_v2_status import PROTECTED_TAG_REVISION
from pt601_provenance import source_inputs_digest, source_worktree_status


ROOT = Path(__file__).resolve().parents[2]


def git(*args: str) -> str:
    result = subprocess.run(
        ["git", *args], cwd=ROOT, capture_output=True, text=True, check=False
    )
    return result.stdout.strip()


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()

    dirty = source_worktree_status() == "DIRTY"
    head = git("rev-parse", "HEAD")
    protected = git("rev-parse", "6.0.0^{commit}")
    if dirty or not head or protected != PROTECTED_TAG_REVISION:
        payload = {
            "schemaVersion": 1,
            "status": "BLOCKED_INPUT",
            "reason": "clean checkout, HEAD, or protected tag invariant is not available",
            "checkoutRevision": head or None,
            "workingTree": "DIRTY" if dirty else "CLEAN",
            "protectedTagRevision": protected or None,
        }
        args.output.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
        print("BLOCKED_INPUT [PT601_V2_PHASE_F] clean checkout attestation unavailable")
        return 78

    payload = {
        "schemaVersion": 1,
        "status": "CAPTURED_CLEAN_CHECKOUT",
        "capturedAt": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "checkoutRevision": head,
        "treeObject": git("write-tree"),
        "workingTree": "CLEAN",
        "sourceInputsDigest": source_inputs_digest(),
        "protectedTagRevision": protected,
        "generator": "Scripts/CI/attest_pt601_v2_phase_f.py",
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
    print(f"PASS [PT601_V2_PHASE_F_ATTESTATION] revision={head} tree={payload['treeObject']}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
