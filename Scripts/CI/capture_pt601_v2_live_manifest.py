#!/usr/bin/env python3
"""Capture a current SwiftPM manifest without promoting blocked output to green."""

from __future__ import annotations

import argparse
import hashlib
import json
import subprocess
import sys
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo

from capture_pt601_v1_live_manifest import compare, run_live_manifest
from generate_pt601_v2_status import source_inputs_digest


ROOT = Path(__file__).resolve().parents[2]


def git(*args: str) -> str:
    result = subprocess.run(
        ["git", *args], cwd=ROOT, capture_output=True, text=True, check=False
    )
    return (result.stdout + result.stderr).strip()


def write_output(path: Path | None, payload: dict[str, object]) -> None:
    if path is None:
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, default=None)
    parser.add_argument(
        "--snapshot",
        type=Path,
        default=ROOT / "report/spm/onepass/manifest.json",
        help="Historical comparison snapshot; it is never rewritten by this command",
    )
    args = parser.parse_args()
    evidence: dict[str, object] = {
        "schemaVersion": 2,
        "plan": "PT601-V2-087",
        "command": "source Scripts/CI/pt6_swiftpm_env.sh && pt6_swift_package dump-package",
        "sourceRevision": git("rev-parse", "HEAD") or "working-tree",
        "sourceInputsDigest": source_inputs_digest(),
        "workingTree": "DIRTY" if git("status", "--short") else "CLEAN",
        "generatedAt": datetime.now(ZoneInfo("Asia/Shanghai")).isoformat(timespec="seconds"),
        "status": "BLOCKED_ENV_OR_PENDING_JAX",
        "snapshot": str(args.snapshot.relative_to(ROOT)) if args.snapshot.is_relative_to(ROOT) else str(args.snapshot),
    }
    try:
        manifest = run_live_manifest()
    except Exception as error:  # noqa: BLE001 - the evidence must preserve the toolchain failure
        evidence["error"] = str(error)
        write_output(args.output, evidence)
        print(f"BLOCKED_ENV [PT601_V2_LIVE_MANIFEST] {error}", file=sys.stderr)
        return 2

    if not args.snapshot.is_file():
        evidence["error"] = f"missing comparison snapshot: {args.snapshot}"
        write_output(args.output, evidence)
        print(f"BLOCKED_ENV [PT601_V2_LIVE_MANIFEST] {evidence['error']}", file=sys.stderr)
        return 2
    snapshot = json.loads(args.snapshot.read_text(encoding="utf-8"))
    failures = compare(manifest, snapshot)
    canonical = json.dumps(manifest, ensure_ascii=False, sort_keys=True).encode("utf-8")
    evidence.update(
        {
            "status": "CAPTURED_MATCH_NOT_RELEASE_EVIDENCE" if not failures else "CAPTURED_DRIFT",
            "manifestSha256": hashlib.sha256(canonical).hexdigest(),
            "productCount": len(manifest.get("products", [])),
            "targetCount": len(manifest.get("targets", [])),
            "comparison": "match" if not failures else failures,
            "manifest": manifest,
        }
    )
    write_output(args.output, evidence)
    if failures:
        for failure in failures:
            print(f"FAIL [PT601_V2_LIVE_MANIFEST] {failure}", file=sys.stderr)
        return 1
    print(
        "PASS [PT601_V2_LIVE_MANIFEST] "
        f"products={evidence['productCount']} targets={evidence['targetCount']} "
        "status=CAPTURED_MATCH_NOT_RELEASE_EVIDENCE"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
