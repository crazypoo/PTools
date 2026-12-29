#!/usr/bin/env python3
"""Create an independent PT601-V13 candidate attestation.

The attestation is deliberately read-only by default.  It binds the protected
6.0.0 tag, the checked-out SHA/tree and the content of the source, validator,
catalog and consumer inputs used by the V13 release gate.  A report is written
only when the caller explicitly supplies ``--output``.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
LEDGER = ROOT / "Data/pt601-v13-task-ledger.json"

# These roots include tracked and newly-created candidate inputs.  Generated
# reports and build products are intentionally excluded from the digest.
INPUT_ROOTS = (
    "VERSION",
    "Package.swift",
    "PooToolsSource",
    "PooTools",
    "Tests/PToolsLocalizationTests",
    "Tests/SPMConsumerFixtures",
    "Scripts/CI",
    "Scripts/Localization",
    "Scripts/Docs",
    "Data/pt601-v13-task-ledger.json",
    "Data/pt601-v13-",
    "docs/PT601",
    ".github/workflows/release-validation.yml",
)
EXCLUDED_PARTS = {".git", ".build", "build", "DerivedData", "Pods", "report", "__pycache__"}


def git(*args: str) -> str:
    result = subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True, check=False)
    if result.returncode != 0:
        raise RuntimeError(result.stderr.strip() or f"git {' '.join(args)} failed")
    return result.stdout.strip()


def input_paths() -> list[Path]:
    paths: set[Path] = set()
    for root_name in INPUT_ROOTS:
        if root_name.endswith("-"):
            paths.update(ROOT / path for path in (ROOT / "Data").glob(f"{root_name}*.json"))
            continue
        root = ROOT / root_name
        if root.is_file():
            paths.add(root)
        elif root.is_dir():
            for path in root.rglob("*"):
                if path.is_file() and not any(part in EXCLUDED_PARTS for part in path.parts):
                    paths.add(path)
    return sorted(paths)


def content_digest(paths: list[Path]) -> str:
    hasher = hashlib.sha256()
    for path in paths:
        relative = path.relative_to(ROOT).as_posix()
        hasher.update(relative.encode("utf-8"))
        hasher.update(b"\0")
        hasher.update(path.read_bytes())
        hasher.update(b"\0")
    return hasher.hexdigest()


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--json", action="store_true", help="print the full attestation JSON")
    parser.add_argument("--require-clean", action="store_true")
    parser.add_argument("--output", type=Path, help="explicitly write the attestation to this path")
    args = parser.parse_args()

    try:
        ledger = json.loads(LEDGER.read_text(encoding="utf-8"))
        current_sha = git("rev-parse", "HEAD")
        current_tree = git("rev-parse", "HEAD^{tree}")
        status = git("status", "--porcelain=v1")
        protected_tag = git("rev-parse", "6.0.0^{}")
        paths = input_paths()
    except (OSError, json.JSONDecodeError, RuntimeError) as error:
        print(f"FAIL [PT601_V13_PROVENANCE] {error}", file=sys.stderr)
        return 1

    working_tree = "CLEAN" if not status else "DIRTY"
    attestation = {
        "schema": "PT601-V13-Candidate-Attestation/1",
        "version": ledger.get("version"),
        "basedOn": ledger.get("basedOn"),
        "candidate": {
            "sha": current_sha,
            "tree": current_tree,
            "workingTree": working_tree,
            "digest": content_digest(paths),
        },
        "protectedTag": protected_tag,
        "inputFiles": [path.relative_to(ROOT).as_posix() for path in paths],
        "historicalSelfReference": (
            current_sha == ledger.get("basedOn", {}).get("sha")
            and current_tree == ledger.get("basedOn", {}).get("tree")
        ),
    }

    if protected_tag != ledger.get("protectedTag"):
        print("FAIL [PT601_V13_PROVENANCE] protected 6.0.0 tag drifted", file=sys.stderr)
        return 1
    if attestation["historicalSelfReference"] and args.require_clean:
        print("FAIL [PT601_V13_PROVENANCE] candidate is still the historical basedOn revision", file=sys.stderr)
        return 1
    if args.require_clean and working_tree != "CLEAN":
        print("BLOCKED_ENV [PT601_V13_PROVENANCE] candidate working tree is dirty", file=sys.stderr)
        return 78

    attestation["releaseStatus"] = "PASS" if working_tree == "CLEAN" else "BLOCKED_ENV"
    output = json.dumps(attestation, ensure_ascii=False, indent=2, sort_keys=True) + "\n"
    if args.output:
        destination = args.output if args.output.is_absolute() else ROOT / args.output
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_text(output, encoding="utf-8")
    if args.json:
        print(output, end="")
    else:
        print(
            f"{attestation['releaseStatus']} [PT601_V13_PROVENANCE] "
            f"sha={current_sha} tree={current_tree} digest={attestation['candidate']['digest']} "
            f"workingTree={working_tree} inputs={len(paths)}"
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
