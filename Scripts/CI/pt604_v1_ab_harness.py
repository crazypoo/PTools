#!/usr/bin/env python3
"""PT604 V1 A/B binding for the public Collection fixture.

The harness prepares and validates an execution manifest only. It never creates
device measurements. A complete result must name a real 6.0.4 commit and its
tree; placeholders are valid only for local/static preparation.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import subprocess
from pathlib import Path
from typing import Any


ROOT = Path(__file__).resolve().parents[2]
BASELINE = {
    "tag": "6.0.3",
    "commit": "25ebb9be427adf60d0a67eb6cb4f5cfdb831e4c6",
    "tree": "824c3d2a0d3eceac61083cb409bb056900657ba7",
}
FIXTURE = "Tests/Fixtures/PT603CollectionAB/PT603CollectionABHost.swift"
HOST_SEED = "0x604_0001"
WORKLOAD_VERSION = "PT604-V1-AB/1"


def git(*args: str) -> str:
    result = subprocess.run(["git", *args], cwd=ROOT, text=True,
                            stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                            check=False)
    if result.returncode:
        raise RuntimeError(result.stderr.strip() or "git command failed")
    return result.stdout.strip()


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def candidate_bytes(candidate: str | None, relative: str, working_tree: bool) -> bytes:
    if working_tree:
        return (ROOT / relative).read_bytes()
    if not candidate:
        raise ValueError("candidate commit is required")
    result = subprocess.run(["git", "show", f"{candidate}:{relative}"], cwd=ROOT,
                            stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
    if result.returncode:
        raise RuntimeError(f"candidate is missing {relative}")
    return result.stdout


def ensure_immutable_baseline() -> None:
    if git("rev-parse", f'{BASELINE["tag"]}^{{commit}}') != BASELINE["commit"]:
        raise RuntimeError("6.0.3 tag no longer points at the PT604 baseline")
    if git("rev-parse", f'{BASELINE["tag"]}^{{tree}}') != BASELINE["tree"]:
        raise RuntimeError("6.0.3 tree no longer matches the PT604 baseline")


def revision_binding(candidate: str | None, working_tree: bool) -> tuple[str, str]:
    if working_tree:
        return "WORKING_TREE", "WORKING_TREE"
    if not candidate:
        raise ValueError("--candidate or --working-tree is required")
    commit = git("rev-parse", f"{candidate}^{{commit}}")
    tree = git("rev-parse", f"{candidate}^{{tree}}")
    if subprocess.run(["git", "merge-base", "--is-ancestor", BASELINE["commit"], commit],
                      cwd=ROOT, check=False).returncode:
        raise RuntimeError("candidate is not descended from the immutable 6.0.3 baseline")
    version = subprocess.run(["git", "show", f"{commit}:VERSION"], cwd=ROOT,
                             text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                             check=False)
    if version.returncode or version.stdout.strip() != "6.0.4":
        raise RuntimeError("complete A/B candidate must carry VERSION 6.0.4")
    return commit, tree


def build_manifest(fixture: Path, candidate: str | None, working_tree: bool) -> dict[str, Any]:
    ensure_immutable_baseline()
    candidate_commit, candidate_tree = revision_binding(candidate, working_tree)
    fixture_relative = str(fixture.relative_to(ROOT)) if fixture.is_relative_to(ROOT) else str(fixture)
    fixture_hash = sha256_bytes(candidate_bytes(None if working_tree else candidate,
                                               fixture_relative,
                                               working_tree))
    return {
        "schemaVersion": 1,
        "schema": "PT604-V1-Collection-AB-Manifest/1",
        "version": "6.0.4",
        "status": "READY_STATIC" if working_tree else "READY_COMPLETE",
        "externalValidation": "PENDING_JAX",
        "baseline": BASELINE,
        "candidate": {"commit": candidate_commit, "tree": candidate_tree},
        "fixture": {
            "source": fixture_relative,
            "hash": fixture_hash,
            "sourceHash": fixture_hash,
            "publicAPIOnly": True,
            "privateDependencies": False,
        },
        "host": {
            "id": "PT603CollectionABHost",
            "seed": HOST_SEED,
            "workloadVersion": WORKLOAD_VERSION,
        },
        "schemes": [
            {"id": "PT604-AB-6.0.3", "revision": BASELINE["tag"], "configuration": "Release"},
            {"id": "PT604-AB-6.0.4-candidate", "revision": candidate_commit, "configuration": "Release"},
        ],
        "sampleRules": {
            "sameDevice": True,
            "sameOSBuild": True,
            "sameHost": True,
            "sameSeed": True,
            "sameWorkloadVersion": True,
            "noSyntheticMeasurements": True,
            "exactSamplePlan": True,
            "missingEvidence": "PENDING_JAX",
        },
    }


def validate_manifest(manifest: dict[str, Any], *, require_complete: bool = False,
                      candidate: str | None = None, working_tree: bool = True) -> list[str]:
    errors: list[str] = []
    if manifest.get("schema") != "PT604-V1-Collection-AB-Manifest/1":
        errors.append("manifest schema is invalid")
    if manifest.get("version") != "6.0.4":
        errors.append("manifest version must be 6.0.4")
    if manifest.get("baseline") != BASELINE:
        errors.append("manifest baseline is not the immutable 6.0.3 baseline")
    if manifest.get("externalValidation") != "PENDING_JAX":
        errors.append("manifest must keep external validation pending")

    fixture = manifest.get("fixture", {})
    source = fixture.get("source")
    if source != FIXTURE:
        errors.append("manifest fixture source is invalid")
    elif not working_tree and candidate:
        actual_hash = sha256_bytes(candidate_bytes(candidate, source, False))
        if fixture.get("hash") != actual_hash or fixture.get("sourceHash") != actual_hash:
            errors.append("manifest fixture hash is not bound to the candidate object")
    elif working_tree:
        actual_hash = sha256_bytes((ROOT / source).read_bytes()) if (ROOT / source).is_file() else None
        hashes_are_placeholders = fixture.get("hash") == "PLACEHOLDER_UNTIL_CANDIDATE_BINDING" and fixture.get("sourceHash") == fixture.get("hash")
        if actual_hash is None or ((fixture.get("hash") != actual_hash or fixture.get("sourceHash") != actual_hash)
                                   and not hashes_are_placeholders):
            errors.append("manifest fixture/source hash does not match the working fixture")
    if not fixture.get("publicAPIOnly") or fixture.get("privateDependencies") is not False:
        errors.append("manifest fixture must be public-API-only")

    bound_candidate = manifest.get("candidate", {})
    commit = bound_candidate.get("commit")
    tree = bound_candidate.get("tree")
    placeholders = {None, "", "SUPPLIED_BY_GATE", "WORKING_TREE"}
    if require_complete:
        if commit in placeholders or tree in placeholders:
            errors.append("complete evidence cannot use candidate placeholders")
        elif commit and tree:
            try:
                if git("rev-parse", f"{commit}^{{commit}}") != commit:
                    errors.append("manifest candidate commit is not a real commit")
                if git("rev-parse", f"{commit}^{{tree}}") != tree:
                    errors.append("manifest candidate tree does not match the candidate commit")
            except RuntimeError as error:
                errors.append(str(error))
        if manifest.get("status") != "READY_COMPLETE":
            errors.append("complete evidence requires READY_COMPLETE")
    elif commit in placeholders or tree in placeholders:
        if manifest.get("status") not in {"READY_STATIC", "PENDING_JAX"}:
            errors.append("static placeholder manifest must be READY_STATIC or PENDING_JAX")
    return errors


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--candidate")
    parser.add_argument("--working-tree", action="store_true")
    parser.add_argument("--fixture", type=Path, default=ROOT / FIXTURE)
    parser.add_argument("--write-manifest", type=Path)
    parser.add_argument("--validate-manifest", type=Path)
    parser.add_argument("--require-complete", action="store_true")
    args = parser.parse_args()
    if args.validate_manifest:
        manifest = json.loads(args.validate_manifest.read_text(encoding="utf-8"))
        errors = validate_manifest(manifest,
                                   require_complete=args.require_complete,
                                   candidate=args.candidate,
                                   working_tree=args.working_tree or not args.candidate)
        if errors:
            print("PT604 V1 A/B manifest: FAIL")
            for error in errors:
                print(f"- {error}")
            return 1
        print("PT604 V1 A/B manifest: PASS")
        return 0
    manifest = build_manifest(args.fixture, args.candidate, args.working_tree)
    if args.write_manifest:
        args.write_manifest.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    else:
        print(json.dumps(manifest, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
