#!/usr/bin/env python3
"""Capture the immutable PT6-P0 release baseline and current-tree facts.

The baseline is read from the requested Git revision, not from a mutable
working tree.  That distinction keeps a later P0 edit from accidentally
rewriting the evidence for the 6.0.0 starting point.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import subprocess
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo


ROOT = Path(__file__).resolve().parents[2]
DEFAULT_OUTPUT = ROOT / "Data/pt6-p0-baseline.json"
TRACKED_INPUTS = (
    "VERSION",
    "Package.swift",
    "Package.resolved",
    "PooTools.xcworkspace/xcshareddata/swiftpm/Package.resolved",
    "Podfile.lock",
)


def run_git(*arguments: str, check: bool = True) -> str:
    result = subprocess.run(
        ["git", "-C", str(ROOT), *arguments],
        check=check,
        capture_output=True,
    )
    return result.stdout.decode("utf-8", errors="replace")


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def git_bytes(revision: str, relative: str) -> bytes | None:
    result = subprocess.run(
        ["git", "-C", str(ROOT), "cat-file", "-e", f"{revision}:{relative}"],
        capture_output=True,
    )
    if result.returncode != 0:
        return None
    result = subprocess.run(
        ["git", "-C", str(ROOT), "show", f"{revision}:{relative}"],
        check=True,
        capture_output=True,
    )
    return result.stdout


def current_bytes(relative: str) -> bytes | None:
    path = ROOT / relative
    return path.read_bytes() if path.is_file() else None


def input_digest(records: dict[str, dict[str, object]], key: str) -> str:
    digest = hashlib.sha256()
    for relative in TRACKED_INPUTS:
        record = records[relative]
        digest.update(relative.encode("utf-8"))
        digest.update(b"\0")
        value = record.get(key) or "MISSING"
        digest.update(str(value).encode("utf-8"))
        digest.update(b"\0")
    return digest.hexdigest()


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--revision", default=None, help="baseline Git revision; defaults to HEAD")
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    args = parser.parse_args()

    revision = args.revision or run_git("rev-parse", "HEAD").strip()
    version = (ROOT / "VERSION").read_text(encoding="utf-8").strip()
    records: dict[str, dict[str, object]] = {}
    for relative in TRACKED_INPUTS:
        baseline = git_bytes(revision, relative)
        current = current_bytes(relative)
        records[relative] = {
            "baseline_sha256": sha256(baseline) if baseline is not None else None,
            "current_sha256": sha256(current) if current is not None else None,
            "baseline_present": baseline is not None,
            "current_present": current is not None,
        }

    payload = {
        "schemaVersion": 1,
        "plan": "PT6-P0-001..040",
        "version": version,
        "baselineRevision": revision,
        "workingRevision": run_git("rev-parse", "HEAD", check=False).strip() or "working-tree",
        "branch": run_git("branch", "--show-current", check=False).strip() or "DETACHED",
        "capturedAt": datetime.now(ZoneInfo("Asia/Shanghai")).isoformat(timespec="seconds"),
        "files": records,
        "baselineInputsDigest": input_digest(records, "baseline_sha256"),
        "currentInputsDigest": input_digest(records, "current_sha256"),
        "workingTreeDirty": bool(run_git("status", "--porcelain", check=False).strip()),
        "referenceRevision": "cf460c81864b6fd0a1c7bbc843239cf228518250",
        "deviceEvidence": {
            "status": "JAX_REPORTED_BUILD_PASS",
            "owner": "Jax",
            "details": "The 6.0.0 baseline device build was reported by Jax; device/toolchain details were not supplied.",
        },
    }
    output = args.output if args.output.is_absolute() else ROOT / args.output
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(
        f"PASS: PT6 baseline revision={revision} version={version} "
        f"baseline_inputs_digest={payload['baselineInputsDigest']} output={output}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
