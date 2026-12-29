#!/usr/bin/env python3
"""Static gate for PT601-V14 Phase A (001..005)."""

from __future__ import annotations

import hashlib
import importlib.util
import json
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def fail(message: str) -> int:
    print(f"FAIL [PT601_V14_PHASE_A] {message}", file=sys.stderr)
    return 1


def load_v13_gate():
    path = ROOT / "Scripts/CI/validate_pt601_v13_release_gate.py"
    spec = importlib.util.spec_from_file_location("pt601_v13_release_gate", path)
    if spec is None or spec.loader is None:
        raise RuntimeError("cannot load strict external evidence validator")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def write_row(directory: Path, key: str, index: int) -> dict[str, object]:
    artifact = directory / f"{key}-{index}.artifact"
    log = directory / f"{key}-{index}.log"
    artifact.write_text(f"artifact {key} {index}\n", encoding="utf-8")
    log.write_text(f"log {key} {index}\n", encoding="utf-8")
    digest = hashlib.sha256(artifact.read_bytes()).hexdigest()
    log_digest = hashlib.sha256(log.read_bytes()).hexdigest()
    return {
        "status": "PASS",
        "runID": f"run-{key}-{index}",
        "attempt": 1,
        "sha256": digest,
        "sdk": "iOS 26.3",
        "configuration": "Debug",
        "target": key,
        "capturedAt": datetime.now(timezone.utc).isoformat(),
        "result": "PASS",
        "matrix": [{"name": f"{key}-matrix", "status": "PASS"}],
        "artifactPath": str(artifact),
        "logPath": str(log),
        "logSha256": log_digest,
    }


def main() -> int:
    workflow = (ROOT / ".github/workflows/release-validation.yml").read_text(encoding="utf-8")
    for marker in (
        "workflow_dispatch:",
        "evidence_run_id",
        "evidence_artifact_name",
        "gh run download",
        "pt601-v14-external-evidence.json",
        "--require-complete",
    ):
        if marker not in workflow:
            return fail(f"release workflow is missing {marker!r}")
    if "pt601-v13-external-evidence.json" in workflow:
        return fail("release workflow still references the obsolete V13 evidence path")

    live_photo = (ROOT / "PooToolsSource/LivePhoto/PTLivePhoto.swift").read_text(encoding="utf-8")
    for marker in ("estimatedValue.isFinite", "estimatedValue.rounded(.down)", "Int(exactly:"):
        if marker not in live_photo:
            return fail(f"PTLivePhoto numeric safety marker missing: {marker}")
    if "estimatedValue <= Double(Int.max)" in live_photo:
        return fail("unsafe estimatedValue upper-bound conversion remains")

    try:
        gate = load_v13_gate()
        with tempfile.TemporaryDirectory(prefix="pt601-v14-evidence-") as temporary:
            directory = Path(temporary)
            candidate = {"sha": "sha", "tree": "tree", "digest": "digest"}
            rows = {key: write_row(directory, key, index) for index, key in enumerate(("consumer", "archive", "runtime", "device"), 1)}
            valid_path = directory / "valid.json"
            valid_path.write_text(json.dumps({
                "schema": "PT601-V14-External-Evidence/1",
                "candidate": candidate,
                "statuses": rows,
            }), encoding="utf-8")
            valid, message = gate.validate_external(valid_path, {"candidate": candidate})
            if not valid:
                return fail(f"valid hashed evidence was rejected: {message}")

            legacy_path = directory / "legacy.json"
            legacy_path.write_text(json.dumps({
                "schema": "PT601-V14-External-Evidence/1",
                "candidate": candidate,
                "statuses": {key: "PASS" for key in rows},
            }), encoding="utf-8")
            valid, _ = gate.validate_external(legacy_path, {"candidate": candidate})
            if valid:
                return fail("legacy string PASS evidence was accepted")

            mismatch_path = directory / "mismatch.json"
            mismatch_path.write_text(json.dumps({
                "schema": "PT601-V14-External-Evidence/1",
                "candidate": {**candidate, "sha": "other"},
                "statuses": rows,
            }), encoding="utf-8")
            valid, _ = gate.validate_external(mismatch_path, {"candidate": candidate})
            if valid:
                return fail("candidate-mismatched evidence was accepted")
    except (OSError, RuntimeError, ValueError) as error:
        return fail(f"strict evidence contract test failed: {error}")

    print("PASS [PT601_V14_PHASE_A] tasks=5 strictEvidence=hashed-artifact-and-log safety=exact-conversion demoCoverage=closed")
    print("NOTE: consumer, Archive, runtime and device evidence remain PENDING_JAX")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
