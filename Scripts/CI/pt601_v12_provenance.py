#!/usr/bin/env python3
"""Emit an independent PT601-V12 candidate attestation.

The V12 ledger stores only the historical ``basedOn`` candidate.  The current
candidate is calculated at invocation time so a source edit cannot silently
reuse an old V11 ``candidateLock``.  A dirty tree is reported explicitly and
is a release blocker, not a successful build result.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
LEDGER = ROOT / "Data/pt601-v12-task-ledger.json"
BOUND_FILES = (
    "Package.swift",
    "PooToolsSource/Language/PTLanguage.swift",
    "PooToolsSource/PToolsLocalization/Resources/Localizable.xcstrings",
    "Data/pt601-v12-task-ledger.json",
    "Data/pt601-v12-resource-ownership.json",
    "Data/pt601-v12-user-visible-string-classification.json",
    "Data/pt601-v12-localization-fixtures.json",
    "Scripts/CI/validate_pt601_v12_contract.py",
    "Scripts/CI/validate_pt601_v12_phase_e.py",
    "Scripts/CI/validate_pt601_v12_phase_f.py",
    "Scripts/CI/pt601_v12_provenance.py",
)


def git(*args: str) -> str:
    result = subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True, check=False)
    if result.returncode != 0:
        raise RuntimeError(result.stderr.strip() or f"git {' '.join(args)} failed")
    return result.stdout.strip()


def digest(files: tuple[str, ...]) -> str:
    hasher = hashlib.sha256()
    for relative in files:
        path = ROOT / relative
        hasher.update(relative.encode("utf-8"))
        hasher.update(b"\0")
        if path.is_file():
            hasher.update(path.read_bytes())
        else:
            hasher.update(b"<missing>")
        hasher.update(b"\0")
    return hasher.hexdigest()


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--require-clean", action="store_true")
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()

    try:
        ledger = json.loads(LEDGER.read_text(encoding="utf-8"))
        based_on = ledger["basedOn"]
        current_sha = git("rev-parse", "HEAD")
        current_tree = git("rev-parse", "HEAD^{tree}")
        status = git("status", "--porcelain=v1")
        protected_tag = git("rev-parse", "6.0.0^{}")
    except (OSError, KeyError, json.JSONDecodeError, RuntimeError) as error:
        print(f"FAIL [PT601_V12_PROVENANCE] {error}", file=sys.stderr)
        return 1

    working_tree = "CLEAN" if not status else "DIRTY"
    attestation = {
        "schema": "PT601-V12-Candidate-Attestation/1",
        "version": ledger.get("version"),
        "basedOn": {
            "sha": based_on.get("sha"),
            "tree": based_on.get("tree"),
        },
        "candidate": {
            "sha": current_sha,
            "tree": current_tree,
            "workingTree": working_tree,
            "digest": digest(BOUND_FILES),
        },
        "protectedTag": protected_tag,
        "boundFiles": list(BOUND_FILES),
        "selfReference": current_sha == based_on.get("sha") and current_tree == based_on.get("tree"),
    }

    if protected_tag != ledger.get("protectedTag"):
        print("FAIL [PT601_V12_PROVENANCE] protected 6.0.0 tag drifted", file=sys.stderr)
        return 1
    if args.require_clean and attestation["selfReference"]:
        print("FAIL [PT601_V12_PROVENANCE] candidate is still the historical basedOn revision", file=sys.stderr)
        return 1
    if args.require_clean and working_tree != "CLEAN":
        print("BLOCKED_ENV [PT601_V12_PROVENANCE] candidate working tree is dirty", file=sys.stderr)
        return 78
    if not args.require_clean and working_tree == "DIRTY":
        attestation["releaseStatus"] = "BLOCKED_ENV"
    else:
        attestation["releaseStatus"] = "PASS"

    output = json.dumps(attestation, ensure_ascii=False, indent=2, sort_keys=True)
    print(output if args.json else f"PASS [PT601_V12_PROVENANCE] digest={attestation['candidate']['digest']} workingTree={working_tree}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
