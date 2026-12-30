#!/usr/bin/env python3
"""Create the exact-candidate PT601-V16 source attestation."""

from __future__ import annotations

import argparse
import hashlib
import json
import subprocess
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
LEDGER = ROOT / "Data/pt601-v16-task-ledger.json"
INPUTS = (
    "VERSION",
    "Package.swift",
    "Package.resolved",
    "PooToolsSource/Language/PTLanguage.swift",
    "PooToolsSource/PToolsLocalization",
    "PooTools/PTDemoSelectionCoordinator.swift",
    "PooTools/PTFuncNameViewController.swift",
    "Tests/PToolsLocalizationTests",
    "Scripts/CI/pt601_manifest_normalizer.py",
    "Scripts/CI/capture_pt601_v1_live_manifest.py",
    "Scripts/CI/capture_pt601_v15_live_manifest.py",
    "Scripts/CI/run_spm_onepass_audit.sh",
    "Scripts/CI/validate_pt601_v15_",
    "Scripts/CI/validate_pt601_v16_",
    "Scripts/CI/validate_pt601_release_gate.py",
    "Data/pt601-v15-manifest-freeze.json",
    "Data/pt601-v16-",
    "report/spm/onepass/manifest.json",
    "report/spm/onepass/manifest.provenance.json",
    ".github/workflows/release-validation.yml",
    ".github/workflows/pt601-v3-safety.yml",
)
EXCLUDED_PARTS = {".git", ".build", "build", "DerivedData", "Pods", "__pycache__"}


def git(*args: str) -> str:
    result = subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True, check=False)
    if result.returncode:
        raise RuntimeError(result.stderr.strip() or f"git {' '.join(args)} failed")
    return result.stdout.strip()


def input_paths() -> list[Path]:
    paths: set[Path] = set()
    for entry in INPUTS:
        if entry.endswith("-"):
            parent, prefix = entry.rsplit("/", 1)
            directory = ROOT / parent
            if directory.is_dir():
                paths.update(path for path in directory.glob(f"{prefix}*.json") if path.is_file())
            continue
        if entry.endswith("_"):
            parent, prefix = entry.rsplit("/", 1)
            directory = ROOT / parent
            if directory.is_dir():
                paths.update(path for path in directory.glob(f"{prefix}*.py") if path.is_file())
            continue
        path = ROOT / entry
        if path.is_file():
            paths.add(path)
        elif path.is_dir():
            paths.update(
                child for child in path.rglob("*")
                if child.is_file() and not any(part in EXCLUDED_PARTS for part in child.parts)
            )
    return sorted(paths)


def content_digest(paths: list[Path]) -> str:
    digest = hashlib.sha256()
    for path in paths:
        digest.update(path.relative_to(ROOT).as_posix().encode("utf-8"))
        digest.update(b"\0")
        digest.update(path.read_bytes())
        digest.update(b"\0")
    return digest.hexdigest()


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--json", action="store_true")
    parser.add_argument("--require-clean", action="store_true")
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()

    try:
        ledger = json.loads(LEDGER.read_text(encoding="utf-8"))
        current_sha = git("rev-parse", "HEAD")
        current_tree = git("rev-parse", "HEAD^{tree}")
        status = git("status", "--porcelain=v1", "--untracked-files=all")
        protected_tag = git("rev-parse", "6.0.0^{}")
        paths = input_paths()
    except (OSError, json.JSONDecodeError, RuntimeError) as error:
        print(f"FAIL [PT601_V16_PROVENANCE] {error}")
        return 1

    working_tree = "CLEAN" if not status else "DIRTY"
    attestation = {
        "schema": "PT601-V16-Candidate-Attestation/1",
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
        print("FAIL [PT601_V16_PROVENANCE] protected 6.0.0 tag drifted")
        return 1
    if attestation["historicalSelfReference"] and working_tree == "CLEAN":
        print("BLOCKED_ENV [PT601_V16_PROVENANCE] candidate is still the V15 baseline revision")
        return 78
    if args.require_clean and working_tree != "CLEAN":
        print("BLOCKED_ENV [PT601_V16_PROVENANCE] candidate working tree is dirty")
        return 78

    attestation["releaseStatus"] = "PASS" if working_tree == "CLEAN" else "SOURCE_ONLY_DIRTY"
    output = json.dumps(attestation, ensure_ascii=False, indent=2, sort_keys=True) + "\n"
    if args.output:
        destination = args.output if args.output.is_absolute() else ROOT / args.output
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_text(output, encoding="utf-8")
    if args.json:
        print(output, end="")
    else:
        print(
            f"{attestation['releaseStatus']} [PT601_V16_PROVENANCE] "
            f"sha={current_sha} tree={current_tree} digest={attestation['candidate']['digest']} "
            f"workingTree={working_tree} inputs={len(paths)}"
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
