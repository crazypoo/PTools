#!/usr/bin/env python3
"""Validate structured, same-candidate PT601-V15 external evidence.

The release gate accepts only evidence whose artifact and log can be read and
whose contents independently report PASS for the exact candidate SHA, tree and
source digest.  A hash over an arbitrary text file is deliberately insufficient.
"""

from __future__ import annotations

import hashlib
import json
import re
import urllib.request
from datetime import datetime
from pathlib import Path
from typing import Any


ROOT = Path(__file__).resolve().parents[2]
SCHEMA = "PT601-V15-External-Evidence/1"
ARTIFACT_SCHEMA = "PT601-V15-External-Artifact/1"
LOG_SCHEMA = "PT601-V15-LOG/1"
EXTERNAL_KEYS = ("consumer", "archive", "runtime", "device")
SHA256_RE = re.compile(r"^[0-9a-fA-F]{64}$")
MAX_BYTES = 128 * 1024 * 1024


def _timestamp_is_valid(value: object) -> bool:
    if not isinstance(value, str) or not value.strip():
        return False
    try:
        datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        return False
    return True


def _hash_bytes(value: bytes) -> str:
    return hashlib.sha256(value).hexdigest()


def _resolve_path(value: object, base_directory: Path) -> Path | None:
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


def _read_url(url: str) -> bytes | None:
    if not url.startswith("https://"):
        return None
    request = urllib.request.Request(url, headers={"User-Agent": "PT601-V15-release-gate/1"})
    data = bytearray()
    try:
        with urllib.request.urlopen(request, timeout=20) as response:
            while True:
                chunk = response.read(1024 * 1024)
                if not chunk:
                    break
                data.extend(chunk)
                if len(data) > MAX_BYTES:
                    return None
    except Exception:
        return None
    return bytes(data)


def _read_artifact(value: dict[str, Any], base_directory: Path) -> tuple[bytes | None, tuple[str, str] | None]:
    path = _resolve_path(value.get("artifactPath"), base_directory)
    if path is not None:
        try:
            data = path.read_bytes()
        except OSError:
            return None, None
        return data, ("path", str(path))
    url = value.get("artifactURL")
    if isinstance(url, str) and url:
        data = _read_url(url)
        return (data, ("url", url)) if data is not None else (None, None)
    return None, None


def _matrix_is_valid(value: object, key: str) -> bool:
    if not isinstance(value, list) or not value or len(value) > 64:
        return False
    names: set[str] = set()
    for item in value:
        if not isinstance(item, dict):
            return False
        name = item.get("name")
        if not isinstance(name, str) or not name.strip() or name in names:
            return False
        if item.get("status") != "PASS" or item.get("result") != "PASS":
            return False
        if item.get("exitCode") != 0 or not isinstance(item.get("command"), str) or not item["command"].strip():
            return False
        target = f"{name} {item.get('target', '')}".lower()
        if key not in target:
            return False
        names.add(name)
    return True


def _candidate_matches(candidate: object, expected: dict[str, Any]) -> bool:
    return isinstance(candidate, dict) and all(candidate.get(key) == expected.get(key) for key in ("sha", "tree", "digest"))


def _validate_log(key: str, log_path: Path, expected: dict[str, Any]) -> tuple[bool, str]:
    try:
        text = log_path.read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError) as error:
        return False, f"{key} log is not readable UTF-8: {error}"
    required = {
        "PT601-V15-LOG/1",
        "RESULT=PASS",
        "EXIT_CODE=0",
        f"CANDIDATE_SHA={expected.get('sha')}",
        f"CANDIDATE_TREE={expected.get('tree')}",
        f"CANDIDATE_DIGEST={expected.get('digest')}",
    }
    lines = {line.strip() for line in text.splitlines()}
    missing = sorted(required - lines)
    if missing:
        return False, f"{key} log is missing structured markers: {', '.join(missing)}"
    if re.search(r"(?:BUILD|ARCHIVE|TEST|RUNTIME|DEVICE)\s+FAILED\b", text, re.IGNORECASE):
        return False, f"{key} log contains a failure marker"
    if re.search(r"\bEXIT[_ ]?CODE\s*[:=]\s*[1-9]\d*\b", text, re.IGNORECASE):
        return False, f"{key} log contains a non-zero exit code"
    return True, f"{key} structured log accepted"


def _validate_external_entry(
    key: str,
    value: object,
    expected: dict[str, Any],
    seen_artifacts: set[tuple[str, str]],
    base_directory: Path,
) -> tuple[bool, str]:
    if not isinstance(value, dict):
        return False, f"{key} evidence must be a structured object"
    required = (
        "runID", "attempt", "sha256", "sdk", "configuration", "target",
        "capturedAt", "result", "matrix", "logPath", "logSha256",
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
    if key not in str(value.get("target", "")).lower():
        return False, f"{key} evidence target does not describe {key}"
    if not _matrix_is_valid(value.get("matrix"), key):
        return False, f"{key} evidence matrix must contain structured PASS results"
    supplied_hash = str(value.get("sha256", ""))
    if not SHA256_RE.fullmatch(supplied_hash):
        return False, f"{key} evidence sha256 must be a 64-character hexadecimal digest"

    artifact, identity = _read_artifact(value, base_directory)
    if artifact is None or identity is None:
        return False, f"{key} evidence requires a readable artifactPath or verifiable artifactURL"
    if not artifact or len(artifact) > MAX_BYTES:
        return False, f"{key} artifact is empty or exceeds the size limit"
    if supplied_hash.lower() != _hash_bytes(artifact):
        return False, f"{key} artifact sha256 does not match the supplied digest"
    if identity in seen_artifacts:
        return False, f"{key} reuses an artifact already assigned to another evidence row"
    seen_artifacts.add(identity)
    try:
        payload = json.loads(artifact.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError) as error:
        return False, f"{key} artifact must be structured JSON: {error}"
    if not isinstance(payload, dict) or payload.get("schema") != ARTIFACT_SCHEMA:
        return False, f"{key} artifact schema must be {ARTIFACT_SCHEMA}"
    if payload.get("evidenceType") != key or payload.get("status") != "PASS" or payload.get("result") != "PASS":
        return False, f"{key} artifact evidenceType/status/result is invalid"
    if payload.get("exitCode") != 0 or key not in str(payload.get("target", "")).lower():
        return False, f"{key} artifact target or exitCode is invalid"
    if not _candidate_matches(payload.get("candidate"), expected):
        return False, f"{key} artifact candidate does not match current candidate"
    if not _matrix_is_valid(payload.get("matrix"), key):
        return False, f"{key} artifact matrix is not structured PASS evidence"

    log_path = _resolve_path(value.get("logPath"), base_directory)
    if log_path is None:
        return False, f"{key} evidence requires a readable separate logPath"
    artifact_path = _resolve_path(value.get("artifactPath"), base_directory)
    if artifact_path is not None and log_path == artifact_path:
        return False, f"{key} artifact and log must be separate files"
    log_hash = str(value.get("logSha256", ""))
    if not SHA256_RE.fullmatch(log_hash) or log_hash.lower() != _hash_bytes(log_path.read_bytes()):
        return False, f"{key} logSha256 does not match logPath"
    return _validate_log(key, log_path, expected)


def validate_external(path: Path, attestation: dict[str, Any]) -> tuple[bool, str]:
    if not path.is_file():
        return False, f"missing external evidence: {path}"
    try:
        evidence = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        return False, f"invalid external evidence: {error}"
    if not isinstance(evidence, dict) or evidence.get("schema") != SCHEMA:
        return False, f"external evidence schema must be {SCHEMA}"
    expected = attestation.get("candidate", {})
    if not _candidate_matches(evidence.get("candidate"), expected):
        return False, "external evidence candidate does not match current candidate"
    statuses = evidence.get("statuses")
    if not isinstance(statuses, dict):
        return False, "external evidence statuses must be an object"
    seen_artifacts: set[tuple[str, str]] = set()
    for key in EXTERNAL_KEYS:
        valid, message = _validate_external_entry(key, statuses.get(key), expected, seen_artifacts, path.parent)
        if not valid:
            return False, message
    return True, "same-candidate structured external evidence accepted"
