#!/usr/bin/env python3
"""Compatibility wrapper for the current PTools 6.0.3 PT603-V3 gate."""

from __future__ import annotations

import argparse
import subprocess
import sys
from pathlib import Path


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--candidate")
    parser.add_argument("--working-tree", action="store_true")
    parser.add_argument("--portable-source", action="store_true")
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[2]
    command = [
        sys.executable,
        str(root / "Scripts/CI/validate_pt603_v3_release_gate.py"),
        "--require-complete",
    ]
    if args.candidate:
        command.extend(["--candidate", args.candidate])
    if args.working_tree:
        command.append("--working-tree")
    if args.portable_source:
        command.append("--portable-source")
    result = subprocess.run(command, cwd=root, check=False)
    if result.returncode:
        return result.returncode

    matrix_path = Path("/tmp/pt603-v1-release-matrix.json")
    benchmark = subprocess.run(
        [
            sys.executable,
            str(root / "Scripts/CI/pt603_collection_benchmark.py"),
            "--write-matrix",
            str(matrix_path),
        ],
        cwd=root,
        check=False,
    )
    if benchmark.returncode:
        return benchmark.returncode
    if not matrix_path.exists():
        print("PT603 RELEASE FAIL: benchmark matrix was not emitted", file=sys.stderr)
        return 1
    print("PT603 RELEASE PASS: static contract, complete ledger, and benchmark matrix are present")
    print("PT603 RELEASE EXTERNAL: PENDING_JAX (consumer, Archive, host, device, visual and Instruments evidence)")
    print("PT603 RELEASE TAG: not created automatically; Jax decides after external validation")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
