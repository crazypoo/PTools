#!/usr/bin/env python3
"""Current exact-candidate release gate for PT601-V11.

Static checks are run locally and historical contracts are classified by the
V11 ledger. Consumer, Archive, runtime and device evidence is accepted only
when the artifact itself can be read and hashed against the exact candidate.
This command never commits, pushes, tags, or starts Actions.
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
from typing import Any

ROOT = Path(__file__).resolve().parents[2]
LEDGER = ROOT / "Data/pt601-v11-task-ledger.json"
EXTERNAL_KEYS = ("consumerMatrix", "archive", "runtime", "device")
TARGET_HINTS = {"consumerMatrix": "consumer", "archive": "archive", "runtime": "runtime", "device": "device"}
SHA256_RE = re.compile(r"^[0-9a-fA-F]{64}$")


def run(command: list[str]) -> tuple[int, str]:
    result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, check=False)
    return result.returncode, (result.stdout + result.stderr).strip()


def git_output(*args: str) -> str:
    result = subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True, check=False)
    return result.stdout.strip() if result.returncode == 0 else ""


def candidate_identity() -> tuple[str, str]:
    sha = git_output("rev-parse", "HEAD")
    tree = git_output("rev-parse", "HEAD^{tree}")
    if not sha or not tree:
        raise RuntimeError("cannot resolve exact Git candidate SHA/tree")
    return sha, tree


def source_digest() -> str:
    from pt601_provenance import source_inputs_digest
    return source_inputs_digest()


def hash_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def resolve_path(value: object) -> Path | None:
    if not isinstance(value, str) or not value.strip():
        return None
    path = Path(value).expanduser()
    if not path.is_absolute():
        path = ROOT / path
    try:
        resolved = path.resolve(strict=True)
    except OSError:
        return None
    return resolved if resolved.is_file() else None


def downloaded_hash(url: str) -> tuple[str, int] | None:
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


def validate_external_evidence(key: str, value: object, seen: set[tuple[str, str]]) -> tuple[str, str | None]:
    if not isinstance(value, dict):
        return "PENDING_JAX", None
    status = value.get("status")
    if status in {"PENDING_JAX", "NOT_RUN"}:
        return "PENDING_JAX", None
    if status == "BLOCKED_ENV":
        return "BLOCKED_ENV", "external evidence reports BLOCKED_ENV"
    if status != "PASS":
        return "INVALID", "status must be PASS, PENDING_JAX or BLOCKED_ENV"

    required = ("runID", "attempt", "sha256", "sdk", "configuration", "target", "capturedAt", "result", "matrix")
    missing = [name for name in required if not value.get(name)]
    if missing:
        return "INVALID", "missing fields: " + ", ".join(missing)
    if not isinstance(value.get("attempt"), int) or value["attempt"] < 1:
        return "INVALID", "attempt must be a positive integer"
    if value.get("result") != "PASS":
        return "INVALID", "result must be PASS"
    if not _timestamp_is_valid(value.get("capturedAt")):
        return "INVALID", "capturedAt must be an ISO-8601 timestamp"
    if not _matrix_is_valid(value.get("matrix")):
        return "INVALID", "matrix must contain named PASS entries"
    target = str(value.get("target", "")).lower()
    if TARGET_HINTS[key] not in target:
        return "INVALID", f"target does not describe {key}"
    if not SHA256_RE.fullmatch(str(value.get("sha256", ""))):
        return "INVALID", "sha256 must be a 64-character hexadecimal digest"

    artifact_path = resolve_path(value.get("artifactPath"))
    artifact_url = value.get("artifactURL")
    if artifact_path is not None:
        actual = hash_file(artifact_path)
        identity = ("path", str(artifact_path))
        if value["sha256"].lower() != actual:
            return "INVALID", "artifact sha256 does not match artifactPath"
        size = artifact_path.stat().st_size
    elif isinstance(artifact_url, str) and artifact_url:
        downloaded = downloaded_hash(artifact_url)
        if downloaded is None:
            return "INVALID", "artifactURL could not be downloaded and hashed"
        actual, size = downloaded
        identity = ("url", artifact_url)
        if value["sha256"].lower() != actual:
            return "INVALID", "artifact sha256 does not match artifactURL"
    else:
        return "INVALID", "a readable artifactPath or verifiable artifactURL is required"
    if size <= 0:
        return "INVALID", "artifact is empty"
    if identity in seen:
        return "INVALID", "the same artifact is reused by multiple evidence rows"
    seen.add(identity)

    log_path = resolve_path(value.get("logPath"))
    if log_path is None:
        return "INVALID", "a readable logPath is required"
    if log_path == artifact_path:
        return "INVALID", "artifact and log must be separate files"
    log_hash = value.get("logSha256")
    if log_hash is not None and (not SHA256_RE.fullmatch(str(log_hash)) or str(log_hash).lower() != hash_file(log_path)):
        return "INVALID", "logSha256 does not match logPath"
    return "PASS", None


def evidence_status(value: object, key: str = "runtime", seen: set[tuple[str, str]] | None = None) -> str:
    """Return a strict external evidence status for compatibility callers."""
    status, _ = validate_external_evidence(key, value, seen if seen is not None else set())
    return status


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--require-complete", action="store_true")
    parser.add_argument("--evidence", type=Path)
    parser.add_argument("--report-path", type=Path)
    args = parser.parse_args()

    failures: list[str] = []
    blocked: list[str] = []
    checks: list[dict[str, object]] = []
    commands = [
        ("v11-contract", [sys.executable, "Scripts/CI/validate_pt601_v11_contract.py"]),
        ("v10-contract-history", [sys.executable, "Scripts/CI/validate_pt601_v10_contract.py"]),
        ("v2-phase-b-semantic", [sys.executable, "Scripts/CI/validate_pt601_v2_phase_b.py"]),
        ("v3-phase-b", [sys.executable, "Scripts/CI/validate_pt601_v3_phase_b.py"]),
        ("spm-graph", [sys.executable, "Scripts/CI/validate_pt601_spm_graph.py"]),
        ("foundation-registry", [sys.executable, "Scripts/CI/validate_pt601_foundation_product_registry.py"]),
        ("demo-coverage", [sys.executable, "Scripts/Example/validate_demo_coverage.py", "--check", "--verify-only"]),
        ("v9-behavior-crosswalk", [sys.executable, "Scripts/CI/validate_pt601_v9_behavior_crosswalk.py"]),
        ("v10-semantic-evidence", [sys.executable, "Scripts/CI/validate_pt601_v10_semantic_evidence.py"]),
        ("v11-inspector-contract", [sys.executable, "Scripts/CI/validate_pt601_v11_inspector_contract.py"]),
        ("v11-phase-c-contract", [sys.executable, "Scripts/CI/validate_pt601_v11_phase_c_contract.py"]),
        ("v11-phase-d-contract", [sys.executable, "Scripts/CI/validate_pt601_v11_phase_d_contract.py"]),
        ("v11-phase-e-contract", [sys.executable, "Scripts/CI/validate_pt601_v11_phase_e_contract.py"]),
        ("v11-phase-f-contract", [sys.executable, "Scripts/CI/validate_pt601_v11_phase_f_contract.py"]),
        ("v11-source-owner-audit", [sys.executable, "Scripts/CI/validate_pt601_v11_source_owner_audit.py"]),
        ("api-diff-contract", [sys.executable, "Scripts/CI/validate_pt6_api_diff_contract.py"]),
        ("git-diff-check", ["git", "diff", "--check"]),
    ]
    for name, command in commands:
        code, output = run(command)
        status = "PASS" if code == 0 else ("BLOCKED_ENV" if code == 78 else "FAIL")
        checks.append({"name": name, "status": status, "exitCode": code, "output": output})
        if code == 78:
            blocked.append(name)
        elif code != 0:
            failures.append(name)

    try:
        candidate_sha, candidate_tree = candidate_identity()
        digest = source_digest()
    except (RuntimeError, OSError) as error:
        candidate_sha = candidate_tree = digest = "UNRESOLVED"
        failures.append(f"candidate identity/digest unavailable: {error}")
    worktree_entries = git_output("status", "--porcelain=v1", "--untracked-files=all")

    evidence: dict[str, Any] | None = None
    if args.evidence:
        path = args.evidence if args.evidence.is_absolute() else ROOT / args.evidence
        try:
            value = json.loads(path.read_text(encoding="utf-8"))
            if not isinstance(value, dict):
                raise ValueError("evidence root must be an object")
            evidence = value
        except (OSError, json.JSONDecodeError, ValueError) as error:
            failures.append(f"evidence unreadable: {error}")

    external = {key: "PENDING_JAX" for key in EXTERNAL_KEYS}
    evidence_errors: dict[str, str] = {}
    if evidence is not None:
        for name, expected in (("candidateSHA", candidate_sha), ("candidateTree", candidate_tree), ("sourceInputsDigest", digest)):
            if evidence.get(name) != expected:
                failures.append(f"evidence {name} mismatch")
        seen: set[tuple[str, str]] = set()
        for key in EXTERNAL_KEYS:
            status, error = validate_external_evidence(key, evidence.get(key), seen)
            external[key] = status
            if error:
                evidence_errors[key] = error
                failures.append(f"evidence {key}: {error}")

    try:
        ledger = json.loads(LEDGER.read_text(encoding="utf-8"))
        incomplete_tasks = [task["id"] for task in ledger.get("tasks", []) if task.get("sourceStatus") not in {"CODE_DONE", "NO_CHANGE_VERIFIED"}]
    except (OSError, json.JSONDecodeError):
        incomplete_tasks = ["UNREADABLE_V11_LEDGER"]
        failures.append("V11 ledger is unreadable")

    pending = [key for key, value in external.items() if value != "PASS"]
    if args.require_complete:
        if pending:
            failures.append("external evidence remains pending or invalid: " + ", ".join(pending))
        if worktree_entries:
            failures.append("working tree is dirty at release hand-off")
        if incomplete_tasks:
            failures.append("source tasks remain open: " + ", ".join(incomplete_tasks))

    if failures:
        result = "FAIL"
    elif blocked:
        result = "BLOCKED_ENV"
    elif pending or incomplete_tasks:
        result = "PENDING_JAX"
    else:
        result = "PASS"
    report = {
        "schema": "PT601-V11-Release-Gate/1",
        "plan": "PT601-V11-001..060",
        "version": "6.0.1",
        "candidateSHA": candidate_sha,
        "candidateTree": candidate_tree,
        "sourceInputsDigest": digest,
        "worktree": "DIRTY" if worktree_entries else "CLEAN",
        "sourceStatic": "PASS" if not failures and not blocked else ("BLOCKED_ENV" if blocked and not failures else "FAIL"),
        "externalEvidence": external,
        "evidenceErrors": evidence_errors,
        "incompleteSourceTasks": incomplete_tasks,
        "result": result,
        "checks": checks,
        "tagPolicy": "JAX_DECIDES",
        "notes": [
            "Verify-only mode never writes a tracked report unless --report-path is explicitly supplied.",
            "Consumer, Archive, runtime and device evidence remain PENDING_JAX until independently captured and hashed.",
        ],
    }
    if args.report_path:
        report_path = args.report_path if args.report_path.is_absolute() else ROOT / args.report_path
        report_path.parent.mkdir(parents=True, exist_ok=True)
        report_path.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, ensure_ascii=False, sort_keys=True))
    if failures:
        for failure in failures:
            print(f"FAIL [PT601_V11_RELEASE_GATE] {failure}", file=sys.stderr)
        return 1
    if blocked:
        print("BLOCKED_ENV [PT601_V11_RELEASE_GATE] " + ", ".join(blocked), file=sys.stderr)
        return 78
    print("PENDING [PT601_V11_RELEASE_GATE] external=" + ",".join(pending))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
