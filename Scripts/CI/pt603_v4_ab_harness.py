#!/usr/bin/env python3
"""Fail-closed PT603 V4 public-API A/B evidence binder.

This script binds raw XCTest/Instruments samples to one immutable baseline,
one candidate commit/tree, one fixture hash and one host/device/seed tuple. It
never creates measurements. Incomplete but well-formed evidence is
``PENDING_JAX``; malformed or incorrectly bound evidence is ``FAIL``.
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
BASELINE = {
    "tag": "6.0.2",
    "commit": "fd851d48b5be252cc1c2a5b67bf33c4ac257a1d6",
    "tree": "03b6b83b36e49626f9cbdfde87e79b09ed37cfba",
}
V3_ANCHOR = {
    "commit": "5b09d16dfad0c6cf9f839b35271eedff6eb11763",
    "tree": "965ea25a0043199166c712024a942c6701bc5aa4",
}
FIXTURE = "Tests/Fixtures/PT603CollectionAB/PT603CollectionABHost.swift"
HOST_SEED = "0x603_0001"
WORKLOAD_VERSION = "PT603-V4-001..009/1"
WORKLOADS: dict[str, dict[str, int]] = {
    "fixed-normal-10k-first-screen": {"cold": 5, "warm": 10},
    "public-single-row-update": {"warm": 10},
    "item-snap-drag-deceleration": {"warm": 10},
}
VALID_STATUSES = {"PASS", "NOT_RUN", "PENDING_JAX"}
VALID_MODES = {"baseline", "candidate"}
VALID_SAMPLE_KINDS = {"cold", "warm"}
METRIC_FIELDS = ("elapsedNanoseconds", "hitchTimeRatio", "cpuPercent", "memoryPeakBytes")
REQUIRED_PASS_FIELDS = {
    "sampleID", "baselineCommit", "baselineTree", "candidateCommit", "candidateTree",
    "fixtureHash", "sourceHash", "hostID", "deviceModel", "osBuild", "xcodeVersion",
    "sdk", "configuration", "seed", "workloadVersion", "workload", "mode",
    "sampleKind", "status", *METRIC_FIELDS,
}
REQUIRED_GROUP_FIELDS = {"sampleID", "workload", "mode", "sampleKind", "status"}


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


def ensure_immutable_anchors() -> None:
    if git("rev-parse", f"{BASELINE['tag']}^{{commit}}") != BASELINE["commit"]:
        raise RuntimeError("6.0.2 tag no longer points at the immutable PT603 baseline")
    if git("rev-parse", f"{BASELINE['tag']}^{{tree}}") != BASELINE["tree"]:
        raise RuntimeError("6.0.2 tree no longer matches the immutable PT603 baseline")
    if git("rev-parse", f"{V3_ANCHOR['commit']}^{{tree}}") != V3_ANCHOR["tree"]:
        raise RuntimeError("PT603 V3 anchor tree no longer matches the recorded tree")


def build_manifest(fixture: Path, candidate: str | None, working_tree: bool) -> dict[str, Any]:
    ensure_immutable_anchors()
    candidate_commit, candidate_tree = revision_binding(candidate, working_tree)
    fixture_hash = sha256(fixture)
    return {
        "schemaVersion": 1,
        "schema": "PT603-V4-Collection-AB-Manifest/1",
        "version": "6.0.3",
        "status": "READY_STATIC",
        "externalValidation": "PENDING_JAX",
        "baseline": BASELINE,
        "v3Anchor": V3_ANCHOR,
        "candidate": {"commit": candidate_commit, "tree": candidate_tree},
        "fixture": {
            "source": str(fixture.relative_to(ROOT)) if fixture.is_relative_to(ROOT) else str(fixture),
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
            {"id": "PT603-AB-6.0.2", "revision": BASELINE["tag"], "configuration": "Release"},
            {"id": "PT603-AB-6.0.3-candidate", "revision": candidate_commit, "configuration": "Release"},
        ],
        "workloads": [
            {"id": workload, "sampleKinds": counts}
            for workload, counts in WORKLOADS.items()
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


def _finite_metric(sample: dict[str, Any], field: str, errors: list[str], index: int) -> None:
    value = sample.get(field)
    if (not isinstance(value, (int, float)) or isinstance(value, bool)
            or not math.isfinite(float(value)) or value < 0):
        errors.append(f"sample {index} requires finite non-negative {field}")
        return
    if field in {"elapsedNanoseconds", "memoryPeakBytes"} and value <= 0:
        errors.append(f"sample {index} requires positive {field}; zero is not missing evidence")


def _expected_groups() -> dict[tuple[str, str, str], int]:
    return {
        (workload, mode, sample_kind): count
        for workload, kinds in WORKLOADS.items()
        for sample_kind, count in kinds.items()
        for mode in VALID_MODES
    }


def validate_manifest(manifest: dict[str, Any]) -> list[str]:
    errors: list[str] = []
    if manifest.get("schema") != "PT603-V4-Collection-AB-Manifest/1":
        errors.append("manifest schema is invalid")
    if manifest.get("baseline") != BASELINE:
        errors.append("manifest baseline is not the immutable 6.0.2 baseline")
    if manifest.get("v3Anchor") != V3_ANCHOR:
        errors.append("manifest V3 anchor is not immutable")
    fixture = manifest.get("fixture", {})
    source = fixture.get("source")
    if not fixture.get("publicAPIOnly") or fixture.get("privateDependencies") is not False:
        errors.append("manifest fixture must be public-API-only")
    if not isinstance(source, str) or not (ROOT / source).is_file():
        errors.append("manifest fixture source is missing")
    else:
        actual = sha256(ROOT / source)
        if fixture.get("hash") != actual or fixture.get("sourceHash") != actual:
            errors.append("manifest fixture/source hash does not match the raw fixture")
    if manifest.get("host", {}).get("seed") != HOST_SEED:
        errors.append("manifest seed is invalid")
    if manifest.get("host", {}).get("workloadVersion") != WORKLOAD_VERSION:
        errors.append("manifest workload version is invalid")
    candidate = manifest.get("candidate", {})
    if not candidate.get("commit") or not candidate.get("tree"):
        errors.append("manifest candidate commit/tree are required")
    return errors


def validate_samples(payload: dict[str, Any], manifest: dict[str, Any] | None = None,
                     require_complete: bool = False) -> tuple[str, list[str]]:
    samples = payload.get("samples")
    if not isinstance(samples, list):
        return "FAIL", ["samples must be an array"]
    if manifest is not None:
        manifest_errors = validate_manifest(manifest)
        if manifest_errors:
            return "FAIL", manifest_errors
    elif require_complete:
        return "FAIL", ["a manifest is required for complete evidence"]
    if not samples:
        return "PENDING_JAX", ["no raw samples were supplied"]

    errors: list[str] = []
    seen_sample_ids: set[str] = set()
    groups: dict[tuple[str, str, str], int] = {}
    pass_samples: list[dict[str, Any]] = []
    expected_candidate = (manifest or {}).get("candidate", {}).get("commit")
    expected_tree = (manifest or {}).get("candidate", {}).get("tree")
    expected_fixture = (manifest or {}).get("fixture", {}).get("hash")
    expected_source = (manifest or {}).get("fixture", {}).get("sourceHash")

    for index, sample in enumerate(samples):
        if not isinstance(sample, dict):
            errors.append(f"sample {index} must be an object")
            continue
        missing_group = REQUIRED_GROUP_FIELDS.difference(sample)
        if missing_group:
            errors.append(f"sample {index} is missing group fields: {', '.join(sorted(missing_group))}")
            continue
        sample_id = sample.get("sampleID")
        if not isinstance(sample_id, str) or not sample_id:
            errors.append(f"sample {index} has an invalid sampleID")
        elif sample_id in seen_sample_ids:
            errors.append(f"duplicate sampleID: {sample_id}")
        else:
            seen_sample_ids.add(sample_id)
        status = sample.get("status")
        if status not in VALID_STATUSES:
            errors.append(f"sample {index} has an invalid status")
            continue
        workload = sample.get("workload")
        mode = sample.get("mode")
        sample_kind = sample.get("sampleKind")
        if workload not in WORKLOADS:
            errors.append(f"sample {index} has an unknown workload")
            continue
        if mode not in VALID_MODES:
            errors.append(f"sample {index} has an invalid mode")
            continue
        if sample_kind not in WORKLOADS[workload]:
            errors.append(f"sample {index} has an invalid sampleKind for {workload}")
            continue
        group = (workload, mode, sample_kind)
        groups[group] = groups.get(group, 0) + 1
        if groups[group] > WORKLOADS[workload][sample_kind]:
            errors.append(f"sample group {group} exceeds its exact sample count")
        if status != "PASS":
            continue

        missing = REQUIRED_PASS_FIELDS.difference(sample)
        if missing:
            errors.append(f"sample {index} is missing: {', '.join(sorted(missing))}")
            continue
        if sample.get("configuration") != "Release":
            errors.append(f"sample {index} must use Release configuration")
        if expected_candidate not in {None, "", "SUPPLIED_BY_GATE", "WORKING_TREE"} and sample.get("candidateCommit") != expected_candidate:
            errors.append(f"sample {index} does not match the manifest candidate commit")
        if expected_tree not in {None, "", "SUPPLIED_BY_GATE", "WORKING_TREE"} and sample.get("candidateTree") != expected_tree:
            errors.append(f"sample {index} does not match the manifest candidate tree")
        if require_complete and sample.get("candidateCommit") == "WORKING_TREE":
            errors.append(f"sample {index} cannot use WORKING_TREE in complete evidence")
        if sample.get("baselineCommit") != BASELINE["commit"] or sample.get("baselineTree") != BASELINE["tree"]:
            errors.append(f"sample {index} does not match the immutable baseline commit/tree")
        if expected_fixture and sample.get("fixtureHash") != expected_fixture:
            errors.append(f"sample {index} does not match the manifest fixture hash")
        if expected_source and sample.get("sourceHash") != expected_source:
            errors.append(f"sample {index} does not match the manifest source hash")
        if sample.get("seed") != HOST_SEED or sample.get("workloadVersion") != WORKLOAD_VERSION:
            errors.append(f"sample {index} does not match the manifest host seed/workload version")
        for field in METRIC_FIELDS:
            _finite_metric(sample, field, errors, index)
        for field in ("source", "evidenceSource", "measurementSource"):
            if str(sample.get(field, "")).lower() in {"synthetic", "fake", "generated"}:
                errors.append(f"sample {index} declares a synthetic measurement source")
        pass_samples.append(sample)

    if errors:
        return "FAIL", errors

    if pass_samples:
        stable_fields = (
            "baselineCommit", "baselineTree", "candidateCommit", "candidateTree",
            "fixtureHash", "sourceHash", "hostID", "deviceModel", "osBuild",
            "xcodeVersion", "sdk", "configuration", "seed", "workloadVersion",
        )
        for field in stable_fields:
            values = {sample.get(field) for sample in pass_samples}
            if len(values) != 1:
                errors.append(f"PASS samples mix {field} values")
        if errors:
            return "FAIL", errors

    expected = _expected_groups()
    missing_groups = [group for group, count in expected.items() if groups.get(group, 0) != count]
    if missing_groups or len(pass_samples) != sum(expected.values()):
        return "PENDING_JAX", [
            f"pending exact sample groups: {len(missing_groups)}; validated PASS samples: {len(pass_samples)}"
        ]
    return "PASS", [f"validated {len(pass_samples)} raw PASS samples with exact paired groups"]


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--baseline", default=BASELINE["tag"])
    parser.add_argument("--candidate")
    parser.add_argument("--working-tree", action="store_true")
    parser.add_argument("--fixture", type=Path)
    parser.add_argument("--write-manifest", type=Path)
    parser.add_argument("--validate-samples", type=Path)
    parser.add_argument("--manifest", type=Path)
    parser.add_argument("--require-complete", action="store_true")
    args = parser.parse_args()

    if args.baseline != BASELINE["tag"]:
        parser.error(f"only immutable baseline {BASELINE['tag']} is supported")
    if bool(args.write_manifest) == bool(args.validate_samples):
        parser.error("choose exactly one of --write-manifest or --validate-samples")
    if args.working_tree and args.candidate:
        parser.error("choose either --candidate or --working-tree")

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
        return 1 if status == "FAIL" else 0
    except (OSError, json.JSONDecodeError, RuntimeError, ValueError) as error:
        print(f"PT603 V4 HARNESS FAIL: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
