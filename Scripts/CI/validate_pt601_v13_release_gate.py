#!/usr/bin/env python3
"""Single current PT601-V13 release gate.

This gate validates source/static contracts by default.  ``--require-complete``
also requires explicit same-candidate external evidence and therefore cannot
be satisfied by this script alone or by a PENDING_JAX marker.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import subprocess
import sys
import urllib.request
from datetime import datetime
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
PHASES = (
    "Scripts/CI/validate_pt601_v13_phase_a.py",
    "Scripts/CI/validate_pt601_v13_phase_b.py",
    "Scripts/CI/validate_pt601_v13_phase_c.py",
    "Scripts/CI/validate_pt601_v13_phase_d.py",
    "Scripts/CI/validate_pt601_v13_phase_e.py",
)
EXTERNAL_KEYS = ("consumer", "archive", "runtime", "device")
TARGET_HINTS = {key: key for key in EXTERNAL_KEYS}
SHA256_RE = re.compile(r"^[0-9a-fA-F]{64}$")


def run_script(relative: str) -> tuple[int, str]:
    result = subprocess.run(
        [sys.executable, str(ROOT / relative)],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=False,
    )
    return result.returncode, (result.stdout + result.stderr).strip()


def load_provenance() -> dict:
    result = subprocess.run(
        [sys.executable, str(ROOT / "Scripts/CI/pt601_v13_provenance.py"), "--json"],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=False,
    )
    if result.returncode != 0:
        raise RuntimeError((result.stdout + result.stderr).strip())
    return json.loads(result.stdout)


def _hash_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def _resolve_path(value: object, base_directory: Path = ROOT) -> Path | None:
    if not isinstance(value, str) or not value.strip():
        return None
    path = Path(value).expanduser()
    if not path.is_absolute():
        path = base_directory / path
    try:
        resolved = path.resolve(strict=True)
    except OSError:
        return None
    return resolved if resolved.is_file() else None


def _downloaded_hash(url: str) -> tuple[str, int] | None:
    if not url.startswith("https://"):
        return None
    request = urllib.request.Request(url, headers={"User-Agent": "PT601-release-gate/1"})
    digest = hashlib.sha256()
    size = 0
    try:
        with urllib.request.urlopen(request, timeout=20) as response:
            while True:
                chunk = response.read(1024 * 1024)
                if not chunk:
                    break
                size += len(chunk)
                if size > 128 * 1024 * 1024:
                    return None
                digest.update(chunk)
    except Exception:
        return None
    return digest.hexdigest(), size


def _timestamp_is_valid(value: object) -> bool:
    if not isinstance(value, str) or not value.strip():
        return False
    try:
        datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        return False
    return True


def _matrix_is_valid(value: object) -> bool:
    if not isinstance(value, list) or not value:
        return False
    for item in value:
        if isinstance(item, str) and item.strip():
            continue
        if isinstance(item, dict) and item.get("status") == "PASS" and item.get("name"):
            continue
        return False
    return True


def _validate_external_entry(
    key: str,
    value: object,
    seen_artifacts: set[tuple[str, str]],
    base_directory: Path,
) -> tuple[bool, str]:
    # A string marker such as "PASS" is intentionally invalid. It carries no
    # run identity, target, matrix, artifact or log that can be audited.
    if not isinstance(value, dict):
        return False, f"{key} evidence must be an object with artifact and log metadata"
    required = (
        "runID", "attempt", "sha256", "sdk", "configuration", "target",
        "capturedAt", "result", "matrix",
    )
    missing = [field for field in required if not value.get(field)]
    if missing:
        return False, f"{key} evidence is missing: {', '.join(missing)}"
    if value.get("status") != "PASS" or value.get("result") != "PASS":
        return False, f"{key} evidence status/result must both be PASS"
    if not isinstance(value.get("attempt"), int) or value["attempt"] < 1:
        return False, f"{key} evidence attempt must be a positive integer"
    if not _timestamp_is_valid(value.get("capturedAt")):
        return False, f"{key} evidence capturedAt must be ISO-8601"
    if not _matrix_is_valid(value.get("matrix")):
        return False, f"{key} evidence matrix must contain named PASS entries"
    if TARGET_HINTS[key] not in str(value.get("target", "")).lower():
        return False, f"{key} evidence target does not describe {key}"
    supplied_hash = str(value.get("sha256", ""))
    if not SHA256_RE.fullmatch(supplied_hash):
        return False, f"{key} evidence sha256 must be a 64-character hexadecimal digest"

    artifact_path = _resolve_path(value.get("artifactPath"), base_directory)
    artifact_url = value.get("artifactURL")
    if artifact_path is not None:
        actual_hash = _hash_file(artifact_path)
        size = artifact_path.stat().st_size
        identity = ("path", str(artifact_path))
    elif isinstance(artifact_url, str) and artifact_url:
        downloaded = _downloaded_hash(artifact_url)
        if downloaded is None:
            return False, f"{key} artifactURL could not be downloaded and hashed"
        actual_hash, size = downloaded
        identity = ("url", artifact_url)
    else:
        return False, f"{key} evidence requires a readable artifactPath or verifiable artifactURL"
    if size <= 0:
        return False, f"{key} artifact is empty"
    if supplied_hash.lower() != actual_hash:
        return False, f"{key} artifact sha256 does not match the supplied digest"
    if identity in seen_artifacts:
        return False, f"{key} reuses an artifact already assigned to another evidence row"
    seen_artifacts.add(identity)

    log_path = _resolve_path(value.get("logPath"), base_directory)
    if log_path is None:
        return False, f"{key} evidence requires a readable separate logPath"
    if artifact_path is not None and log_path == artifact_path:
        return False, f"{key} artifact and log must be separate files"
    log_hash = value.get("logSha256")
    if log_hash is not None:
        if not SHA256_RE.fullmatch(str(log_hash)) or str(log_hash).lower() != _hash_file(log_path):
            return False, f"{key} logSha256 does not match logPath"
    return True, f"{key} evidence accepted"


def validate_external(path: Path, attestation: dict) -> tuple[bool, str]:
    if not path.is_file():
        return False, f"missing external evidence: {path}"
    try:
        evidence = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        return False, f"invalid external evidence: {error}"
    if evidence.get("schema") != "PT601-V14-External-Evidence/1":
        return False, "external evidence schema must be PT601-V14-External-Evidence/1"
    candidate = evidence.get("candidate", {})
    expected = attestation.get("candidate", {})
    if not isinstance(candidate, dict) or not isinstance(expected, dict):
        return False, "external evidence candidate must be an object"
    for key in ("sha", "tree", "digest"):
        if candidate.get(key) != expected.get(key):
            return False, f"external evidence candidate.{key} does not match current candidate"
    statuses = evidence.get("statuses", {})
    if not isinstance(statuses, dict):
        return False, "external evidence statuses must be an object"
    seen_artifacts: set[tuple[str, str]] = set()
    for key in EXTERNAL_KEYS:
        valid, message = _validate_external_entry(key, statuses.get(key), seen_artifacts, path.parent)
        if not valid:
            return False, message
    return True, "same-candidate external evidence accepted with hashed artifacts/logs"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--allow-dirty", action="store_true")
    parser.add_argument("--require-complete", action="store_true")
    parser.add_argument("--evidence", type=Path)
    parser.add_argument("--write-report", type=Path)
    args = parser.parse_args()

    for phase in PHASES:
        code, output = run_script(phase)
        if output:
            print(output)
        if code != 0:
            return code

    try:
        attestation = load_provenance()
        ledger = json.loads((ROOT / "Data/pt601-v13-task-ledger.json").read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError, RuntimeError) as error:
        print(f"FAIL [PT601_V13_RELEASE] {error}", file=sys.stderr)
        return 1

    if attestation.get("candidate", {}).get("workingTree") == "DIRTY" and not args.allow_dirty:
        print("BLOCKED_ENV [PT601_V13_RELEASE] working tree is dirty; use --allow-dirty for source checks", file=sys.stderr)
        return 78

    for task in ledger.get("tasks", []):
        if task.get("sourceStatus") not in {"CODE_DONE", "NO_CHANGE_VERIFIED"}:
            print(f"FAIL [PT601_V13_RELEASE] source task is not closed: {task.get('id')}", file=sys.stderr)
            return 1

    evidence_status = "PENDING_JAX"
    evidence_message = "consumer/archive/runtime/device evidence remains PENDING_JAX"
    if args.evidence:
        valid, evidence_message = validate_external(args.evidence, attestation)
        if not valid:
            print(f"FAIL [PT601_V13_RELEASE] {evidence_message}", file=sys.stderr)
            return 1
        evidence_status = "PASS"
    elif args.require_complete:
        print("FAIL [PT601_V13_RELEASE] --require-complete needs --evidence from the same SHA/tree/digest", file=sys.stderr)
        return 1

    report = {
        "schema": "PT601-V13-Release-Gate-Report/1",
        "sourceTasks": len(ledger.get("tasks", [])),
        "sourceClosed": True,
        "candidate": attestation.get("candidate"),
        "protectedTag": attestation.get("protectedTag"),
        "externalValidation": evidence_status,
        "evidenceMessage": evidence_message,
        "tagPolicy": "JAX_DECIDES",
    }
    if args.write_report:
        destination = args.write_report if args.write_report.is_absolute() else ROOT / args.write_report
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_text(json.dumps(report, ensure_ascii=False, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    print(f"PASS [PT601_V13_RELEASE] sourceTasks={report['sourceTasks']} externalValidation={evidence_status}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
