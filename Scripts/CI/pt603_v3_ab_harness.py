#!/usr/bin/env python3
"""Bind and validate the PT603 V3 public-API A/B run.

The harness prepares a real host-run manifest and validates raw samples that
were captured by XCTest/Instruments on the same device and OS. It never
generates elapsed time, hitch, CPU, or memory values and never promotes an
empty sample set to PASS.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import subprocess
import sys
from pathlib import Path
from typing import Any


ROOT = Path(__file__).resolve().parents[2]
BASELINE_COMMIT = "fd851d48b5be252cc1c2a5b67bf33c4ac257a1d6"
BASELINE_TREE = "03b6b83b36e49626f9cbdfde87e79b09ed37cfba"
BASELINE_TAG = "6.0.2"
WORKLOADS = (
    "fixed-normal-10k-first-screen",
    "public-single-row-update",
    "item-snap-drag-deceleration",
)
REQUIRED_SAMPLE_FIELDS = {
    "baselineCommit", "candidateCommit", "fixtureHash", "deviceModel",
    "osBuild", "xcodeVersion", "sdk", "configuration", "workload", "mode",
    "elapsedNanoseconds", "hitchTimeRatio", "cpuPercent", "memoryPeakBytes",
    "status",
}
VALID_STATUSES = {"PASS", "NOT_RUN", "PENDING_JAX"}
VALID_MODES = {"baseline", "candidate"}


def git(*args: str) -> str:
    result = subprocess.run(["git", *args], cwd=ROOT, text=True,
                            stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                            check=False)
    if result.returncode:
        raise RuntimeError(result.stderr.strip() or "git command failed")
    return result.stdout.strip()


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def revision_binding(candidate: str | None, working_tree: bool) -> tuple[str, str]:
    if working_tree:
        return "WORKING_TREE", "WORKING_TREE"
    if not candidate:
        raise ValueError("--candidate or --working-tree is required")
    return git("rev-parse", f"{candidate}^{{commit}}"), git("rev-parse", f"{candidate}^{{tree}}")


def ensure_baseline() -> None:
    if git("rev-parse", f"{BASELINE_TAG}^{{commit}}") != BASELINE_COMMIT:
        raise RuntimeError("6.0.2 tag no longer points at the immutable PT603 baseline")
    if git("rev-parse", f"{BASELINE_TAG}^{{tree}}") != BASELINE_TREE:
        raise RuntimeError("6.0.2 tree no longer matches the immutable PT603 baseline")


def build_manifest(fixture: Path, candidate: str | None, working_tree: bool) -> dict[str, Any]:
    ensure_baseline()
    candidate_commit, candidate_tree = revision_binding(candidate, working_tree)
    return {
        "schemaVersion": 1,
        "schema": "PT603-V3-Collection-AB-Manifest/1",
        "version": "6.0.3",
        "status": "READY_STATIC",
        "externalValidation": "PENDING_JAX",
        "baseline": {"tag": BASELINE_TAG, "commit": BASELINE_COMMIT, "tree": BASELINE_TREE},
        "candidate": {"commit": candidate_commit, "tree": candidate_tree},
        "fixture": {
            "source": str(fixture.relative_to(ROOT)) if fixture.is_relative_to(ROOT) else str(fixture),
            "hash": sha256(fixture),
            "publicAPIOnly": True,
            "privateDependencies": False,
        },
        "schemes": [
            {"id": "PT603-AB-6.0.2", "revision": BASELINE_TAG, "configuration": "Release"},
            {"id": "PT603-AB-6.0.3-candidate", "revision": candidate_commit, "configuration": "Release"},
        ],
        "workloads": [
            {"id": WORKLOADS[0], "entryPoint": "loadFixedNormal10K", "rows": 10000, "coldStarts": 5, "warmSamples": 10},
            {"id": WORKLOADS[1], "entryPoint": "updatePublicSingleRow", "rows": 10000, "coldStarts": 0, "warmSamples": 10},
            {"id": WORKLOADS[2], "entryPoint": "enableItemSnap", "rows": 10000, "coldStarts": 0, "warmSamples": 10},
        ],
        "sampleRules": {
            "sameDevice": True,
            "sameOSBuild": True,
            "sameHost": True,
            "noSyntheticMeasurements": True,
            "missingEvidence": "PENDING_JAX",
        },
    }


def _finite_non_negative(sample: dict[str, Any], field: str, errors: list[str], index: int) -> None:
    value = sample.get(field)
    if not isinstance(value, (int, float)) or isinstance(value, bool) or not math.isfinite(float(value)) or value < 0:
        errors.append(f"sample {index} requires finite non-negative {field}")


def validate_samples(payload: dict[str, Any], manifest: dict[str, Any] | None = None,
                     require_complete: bool = False) -> tuple[str, list[str]]:
    samples = payload.get("samples")
    if not isinstance(samples, list):
        return "FAIL", ["samples must be an array"]
    if not samples:
        return "PENDING_JAX", ["no raw samples were supplied"]

    errors: list[str] = []
    pass_samples = [sample for sample in samples if isinstance(sample, dict) and sample.get("status") == "PASS"]
    expected_fixture_hash = (manifest or {}).get("fixture", {}).get("hash")
    expected_candidate = (manifest or {}).get("candidate", {}).get("commit")
    for index, sample in enumerate(samples):
        if not isinstance(sample, dict):
            errors.append(f"sample {index} must be an object")
            continue
        status = sample.get("status")
        if status not in VALID_STATUSES:
            errors.append(f"sample {index} has an invalid status")
            continue
        if status != "PASS":
            continue
        missing = REQUIRED_SAMPLE_FIELDS.difference(sample)
        if missing:
            errors.append(f"sample {index} is missing: {', '.join(sorted(missing))}")
        if sample.get("configuration") != "Release":
            errors.append(f"sample {index} must use Release configuration")
        if sample.get("mode") not in VALID_MODES:
            errors.append(f"sample {index} must use baseline or candidate mode")
        if sample.get("workload") not in WORKLOADS:
            errors.append(f"sample {index} has an unknown workload")
        for field in ("elapsedNanoseconds", "hitchTimeRatio", "cpuPercent", "memoryPeakBytes"):
            _finite_non_negative(sample, field, errors, index)
        fixture_hash = sample.get("fixtureHash")
        if fixture_hash in {None, "", "SUPPLIED_BY_HARNESS", "fixture-hash"}:
            errors.append(f"sample {index} uses a placeholder fixture hash")
        if expected_fixture_hash and fixture_hash != expected_fixture_hash:
            errors.append(f"sample {index} does not match the manifest fixture hash")
        if expected_candidate not in {None, "", "SUPPLIED_BY_HARNESS", "WORKING_TREE"} and sample.get("candidateCommit") != expected_candidate:
            errors.append(f"sample {index} does not match the manifest candidate commit")
        for field in ("source", "evidenceSource", "measurementSource"):
            if str(sample.get(field, "")).lower() in {"synthetic", "fake", "generated"}:
                errors.append(f"sample {index} declares a synthetic measurement source")

    if pass_samples:
        stable_fields = ("baselineCommit", "candidateCommit", "fixtureHash", "deviceModel", "osBuild", "xcodeVersion", "sdk")
        for field in stable_fields:
            values = {sample.get(field) for sample in pass_samples}
            if len(values) != 1:
                errors.append(f"PASS samples mix {field} values")
        if require_complete:
            modes = {sample.get("mode") for sample in pass_samples}
            workloads = {sample.get("workload") for sample in pass_samples}
            if modes != VALID_MODES:
                errors.append("complete A/B evidence requires both baseline and candidate modes")
            missing_workloads = set(WORKLOADS).difference(workloads)
            if missing_workloads:
                errors.append(f"complete A/B evidence is missing: {', '.join(sorted(missing_workloads))}")

    if errors:
        return "FAIL", errors
    return "PASS", [f"validated {len(pass_samples)} raw PASS sample(s)"]


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--baseline", default=BASELINE_TAG)
    parser.add_argument("--candidate")
    parser.add_argument("--working-tree", action="store_true")
    parser.add_argument("--fixture", type=Path)
    parser.add_argument("--write-manifest", type=Path)
    parser.add_argument("--validate-samples", type=Path)
    parser.add_argument("--manifest", type=Path)
    parser.add_argument("--require-complete", action="store_true")
    args = parser.parse_args()

    if args.baseline != BASELINE_TAG:
        parser.error(f"only immutable baseline {BASELINE_TAG} is supported")
    if bool(args.write_manifest) == bool(args.validate_samples):
        parser.error("choose exactly one of --write-manifest or --validate-samples")

    try:
        if args.write_manifest:
            if not args.fixture:
                parser.error("--fixture is required with --write-manifest")
            fixture = (ROOT / args.fixture).resolve() if not args.fixture.is_absolute() else args.fixture
            if not fixture.is_file():
                raise RuntimeError(f"fixture is missing: {fixture}")
            payload = build_manifest(fixture, args.candidate, args.working_tree)
            args.write_manifest.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
            print(args.write_manifest)
            return 0

        payload = json.loads(args.validate_samples.read_text(encoding="utf-8"))
        manifest = None
        if args.manifest:
            manifest = json.loads(args.manifest.read_text(encoding="utf-8"))
        status, messages = validate_samples(payload, manifest, args.require_complete)
        print(json.dumps({"status": status, "messages": messages}, ensure_ascii=False, indent=2))
        return 0 if status != "FAIL" else 1
    except (OSError, json.JSONDecodeError, RuntimeError, ValueError) as error:
        print(f"PT603 V3 HARNESS FAIL: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
