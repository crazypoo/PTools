#!/usr/bin/env python3
"""Fail-closed PT601 V4 release gate.

The default invocation validates the source/static side and reports the
external hand-off as pending.  ``--require-complete`` is the tag/release mode:
it additionally requires a clean exact-SHA worktree and all Jax-owned evidence.
This script never creates, moves, or approves a Git tag.
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
GOVERNANCE = ROOT / "Data/pt601-v4-phase-f-governance.json"
EXTERNAL_KEYS = ("consumerMatrix", "archive", "runtime", "device")
PENDING_STATUSES = {"PENDING_JAX", "BLOCKED_ENV"}
SHA256_RE = re.compile(r"^[0-9a-fA-F]{64}$")
SHA1_RE = re.compile(r"^[0-9a-fA-F]{40}$")


def run(command: list[str]) -> tuple[int, str]:
    result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, check=False)
    output = (result.stdout + result.stderr).strip()
    return result.returncode, output


def load_governance() -> dict:
    try:
        value = json.loads(GOVERNANCE.read_text(encoding="utf-8"))
    except (FileNotFoundError, json.JSONDecodeError) as error:
        raise SystemExit(f"FAIL [PT601_V4_RELEASE_GATE] governance file is invalid: {error}")
    if not isinstance(value, dict) or value.get("schema") != "PT601-V4-Phase-F-Governance/1":
        raise SystemExit("FAIL [PT601_V4_RELEASE_GATE] governance schema mismatch")
    return value


def external_evidence(governance: dict, head: str) -> tuple[dict[str, str], list[str]]:
    """Read external evidence without allowing a status-only green claim.

    The old releaseGate strings remain as display metadata for compatibility.
    A PASS now requires an independently captured record bound to this exact
    checkout SHA and carrying toolchain, host, run, artifact and capture-date
    provenance.  Missing records intentionally remain PENDING_JAX.
    """

    configured = governance.get("externalEvidence")
    statuses: dict[str, str] = {}
    failures: list[str] = []
    if configured is None:
        configured = {}
    if not isinstance(configured, dict):
        return {}, ["externalEvidence must be an object"]

    release_gate = governance.get("releaseGate", {})
    if not isinstance(release_gate, dict):
        release_gate = {}

    for key in EXTERNAL_KEYS:
        entry = configured.get(key)
        if entry is None:
            status = "PENDING_JAX"
            statuses[key] = status
            if release_gate.get(key) == "PASS":
                failures.append(f"releaseGate.{key}=PASS has no externalEvidence record")
            continue
        if not isinstance(entry, dict):
            failures.append(f"externalEvidence.{key} must be an object")
            continue
        status = str(entry.get("status", "PENDING_JAX"))
        statuses[key] = status
        if status in PENDING_STATUSES:
            if release_gate.get(key) == "PASS":
                failures.append(f"releaseGate.{key}=PASS conflicts with externalEvidence.{key}={status}")
            continue
        if status != "PASS":
            failures.append(f"unsupported externalEvidence.{key} status: {status}")
            continue

        candidate = str(entry.get("candidateRevision", ""))
        if not SHA1_RE.fullmatch(candidate) or candidate.lower() != head.lower():
            failures.append(f"externalEvidence.{key} candidateRevision must equal exact HEAD SHA")
        for field in ("sdk", "host", "run", "artifact"):
            if not str(entry.get(field, "")).strip():
                failures.append(f"externalEvidence.{key} missing {field}")
        artifact_digest = str(entry.get("artifactDigest", ""))
        if not SHA256_RE.fullmatch(artifact_digest):
            failures.append(f"externalEvidence.{key} artifactDigest must be a SHA-256")
        captured_at = str(entry.get("capturedAt", ""))
        try:
            datetime.fromisoformat(captured_at.replace("Z", "+00:00"))
        except ValueError:
            failures.append(f"externalEvidence.{key} capturedAt must be an ISO-8601 date")
        if release_gate.get(key) != "PASS":
            failures.append(f"externalEvidence.{key}=PASS requires releaseGate.{key}=PASS")
    return statuses, failures


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--require-complete",
        action="store_true",
        help="require clean exact-SHA and all external consumer/archive/runtime/device evidence",
    )
    parser.add_argument("--report-path", type=Path, help="optional JSON output path")
    args = parser.parse_args()

    governance = load_governance()
    version = (ROOT / "VERSION").read_text(encoding="utf-8").strip()
    failures: list[str] = []
    if version != "6.0.1":
        failures.append(f"VERSION must be 6.0.1, got {version}")

    required = [
        "Scripts/CI/validate_pt601_v4_contract.py",
        "Scripts/CI/validate_pt6_consumer_release_contract.py",
        "Scripts/CI/validate_pt6_v6_contract.py",
        ".github/workflows/release-validation.yml",
        "Data/pt601-v4-phase-f-fixtures.json",
    ]
    for relative in required:
        if not (ROOT / relative).is_file():
            failures.append(f"missing release-gate asset: {relative}")

    static_code, static_output = run([sys.executable, "Scripts/CI/validate_pt601_v4_contract.py", "--phase", "all"])
    if static_code != 0:
        failures.append("PT601 V4 A-F static contract failed")
    diff_code, diff_output = run(["git", "diff", "--check"])
    if diff_code != 0:
        failures.append("git diff --check failed")

    status = governance.get("releaseGate", {})
    porcelain_code, porcelain_output = run(["git", "status", "--porcelain"])
    clean = porcelain_code == 0 and not porcelain_output
    head_code, head = run(["git", "rev-parse", "HEAD"])
    if head_code != 0:
        failures.append("cannot resolve HEAD")

    evidence_status, evidence_failures = external_evidence(governance, head if head_code == 0 else "")
    failures.extend(evidence_failures)
    pending = [key for key in EXTERNAL_KEYS if evidence_status.get(key, "PENDING_JAX") != "PASS"]

    if args.require_complete:
        if pending:
            failures.append("external evidence remains pending: " + ", ".join(pending))
        if not clean:
            failures.append("worktree is not clean at release hand-off")
        consumer_code, consumer_output = run([sys.executable, "Scripts/CI/validate_pt6_consumer_release_contract.py"])
        if consumer_code != 0:
            failures.append("consumer release contract failed")
        v6_code, v6_output = run([sys.executable, "Scripts/CI/validate_pt6_v6_contract.py"])
        if v6_code != 0:
            failures.append("PT6 V6 active-boundary contract failed")

    report = {
        "schema": "PT601-V4-Release-Gate/1",
        "version": version,
        "head": head if head_code == 0 else None,
        "worktree": "CLEAN" if clean else "DIRTY",
        "sourceStatic": "PASS" if static_code == 0 and diff_code == 0 else "FAIL",
        "consumerMatrix": evidence_status.get("consumerMatrix", "PENDING_JAX"),
        "archive": evidence_status.get("archive", "PENDING_JAX"),
        "runtime": evidence_status.get("runtime", "PENDING_JAX"),
        "device": evidence_status.get("device", "PENDING_JAX"),
        "externalEvidence": evidence_status,
        "tagPolicy": status.get("tag", "JAX_DECIDES"),
        "mode": "complete" if args.require_complete else "static",
        "pending": pending,
        "result": "FAIL" if failures else ("PASS" if args.require_complete else "PENDING_JAX"),
        "notes": [
            "Consumer build, archive, runtime, and real-device evidence are external hand-off items.",
            "This gate never creates or approves a tag.",
        ],
    }
    if args.report_path:
        args.report_path.parent.mkdir(parents=True, exist_ok=True)
        args.report_path.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    if static_output:
        print(static_output)
    if diff_output:
        print(diff_output)
    print(json.dumps(report, ensure_ascii=False, sort_keys=True))
    if failures:
        for failure in failures:
            print(f"FAIL [PT601_V4_RELEASE_GATE] {failure}", file=sys.stderr)
        return 1
    if args.require_complete:
        print(f"PASS [PT601_V4_RELEASE_GATE] version={version} head={head} complete=true")
    else:
        print(f"PENDING [PT601_V4_RELEASE_GATE] version={version} source-static=pass external={','.join(pending)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
