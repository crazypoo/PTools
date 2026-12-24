#!/usr/bin/env python3
"""Run the PT6-P0 static gates and retain complete, diagnosable evidence."""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import subprocess
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo


ROOT = Path(__file__).resolve().parents[2]
REPORT_DIR = ROOT / "report/pt6-p0/gates"
ENV_FAILURE = re.compile(
    r"(?:BLOCKED_ENV|No such file|not available|unable to load standard library|sandbox|Operation not permitted|"
    r"permission denied|developer directory|Xcode mismatch|no simulator runtime|SDK .* not found)",
    re.IGNORECASE,
)

GATES: list[tuple[str, list[str]]] = [
    ("docs_path_migration", ["python3", "Scripts/CI/generate_pt6_docs_path_migration.py"]),
    ("docs_audit", ["python3", "Scripts/Docs/audit_docs.py", "--check"]),
    ("docs_path_case", ["python3", "Scripts/CI/validate_pt6_docs_path_case.py"]),
    ("documentation", ["python3", "Scripts/CI/validate_pt6_documentation_gate.py"]),
    ("privacy", ["python3", "Scripts/CI/validate_pt6_privacy_contract.py"]),
    ("api_diff", ["python3", "Scripts/CI/validate_pt6_api_diff_contract.py"]),
    ("api_diff_evidence", ["python3", "Scripts/CI/generate_pt6_api_diff_evidence.py"]),
    ("host_packet", ["python3", "Scripts/CI/validate_pt6_host_migration_packet.py"]),
    ("high_frequency", ["python3", "Scripts/CI/validate_pt6_high_frequency.py"]),
    ("demo_direct_dependencies", ["python3", "Scripts/CI/validate_pt6_demo_direct_dependencies.py"]),
    ("consumer_negative_contract", ["python3", "Scripts/CI/validate_pt6_consumer_negative_contract.py"]),
    ("p0_contract", ["python3", "Scripts/CI/validate_pt6_p0_contract.py"]),
    ("consumer_release", ["python3", "Scripts/CI/validate_pt6_consumer_release_contract.py"]),
    ("v3_contract", ["python3", "Scripts/CI/validate_pt6_v3_contract.py", "--manifest-json", "report/spm/onepass/manifest.json"]),
    ("governance", ["bash", "Scripts/CI/check_repository_governance.sh"]),
    ("git_diff_check", ["bash", "-lc", "git diff --check"]),
    (
        "security_typecheck",
        [
            "bash", "-lc",
            "sdk=\"$(xcrun --sdk macosx --show-sdk-path)\" && "
            "CLANG_MODULE_CACHE_PATH=/tmp/pt6-clang-module-cache "
            "SWIFT_MODULECACHE_PATH=/tmp/pt6-swift-module-cache "
            "xcrun swiftc -typecheck -sdk \"$sdk\" -module-name PooToolsSecurity "
            "PooToolsSource/Security/PTSecurity.swift",
        ],
    ),
    (
        "security_tests",
        ["swift", "test", "--filter", "PTSecurityTests", "--enable-xctest", "--disable-swift-testing", "--no-parallel"],
    ),
]


def now() -> str:
    return datetime.now(ZoneInfo("Asia/Shanghai")).isoformat(timespec="seconds")


def digest_inputs() -> str:
    digest = hashlib.sha256()
    for relative in ("VERSION", "Package.swift", "Package.resolved", "Podfile.lock"):
        path = ROOT / relative
        digest.update(relative.encode())
        digest.update(b"\0")
        if path.is_file():
            digest.update(path.read_bytes())
    return digest.hexdigest()


def environment() -> dict[str, str]:
    def command(*args: str) -> str:
        try:
            result = subprocess.run(args, cwd=ROOT, capture_output=True, text=True, timeout=30)
            return (result.stdout + result.stderr).strip().replace("\n", " ")
        except (OSError, subprocess.TimeoutExpired) as error:
            return f"unavailable: {error}"

    revision = command("git", "rev-parse", "HEAD") or "working-tree"
    return {
        "revision": revision,
        "branch": command("git", "branch", "--show-current") or "DETACHED",
        "version": (ROOT / "VERSION").read_text(encoding="utf-8").strip(),
        "swift": command("swift", "--version"),
        "xcode": command("xcodebuild", "-version"),
        "iosSimulatorSDK": command("xcrun", "--sdk", "iphonesimulator", "--show-sdk-version"),
        "dependencyInputsDigest": digest_inputs(),
        "sourceHash": hashlib.sha256(
            subprocess.run(["git", "diff", "--no-ext-diff", "--binary"], cwd=ROOT, capture_output=True).stdout
        ).hexdigest(),
    }


def run_gate(gate_id: str, command: list[str], metadata: dict[str, str]) -> dict[str, object]:
    started = now()
    try:
        result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, timeout=900)
        output = result.stdout + result.stderr
        exit_code = result.returncode
    except subprocess.TimeoutExpired as error:
        output = (error.stdout or "") + (error.stderr or "") + "\nTIMEOUT after 900 seconds\n"
        exit_code = 124
    except OSError as error:
        output = f"{type(error).__name__}: {error}\n"
        exit_code = 127
    ended = now()
    status = "pass" if exit_code == 0 else ("blocked_env" if ENV_FAILURE.search(output) else "fail")
    log_path = REPORT_DIR / f"{gate_id}.log"
    log_path.write_text(output, encoding="utf-8", errors="replace")
    return {
        "id": gate_id,
        "command": command,
        "startedAt": started,
        "endedAt": ended,
        "exitCode": exit_code,
        "status": status,
        "log": str(log_path.relative_to(ROOT)),
        "revision": metadata["revision"],
        "dependencyInputsDigest": metadata["dependencyInputsDigest"],
        "sourceHash": metadata["sourceHash"],
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--gate", action="append", dest="selected", help="run only this gate ID; repeatable")
    args = parser.parse_args()
    selected = set(args.selected or [])
    unknown = selected - {gate_id for gate_id, _ in GATES}
    if unknown:
        parser.error("unknown gate(s): " + ", ".join(sorted(unknown)))

    REPORT_DIR.mkdir(parents=True, exist_ok=True)
    metadata = environment()
    results = []
    for gate_id, command in GATES:
        if selected and gate_id not in selected:
            continue
        print(f"[PT6-P0][{gate_id}] {command}", flush=True)
        result = run_gate(gate_id, command, metadata)
        results.append(result)
        print(f"[PT6-P0][{gate_id}] {result['status']} exit={result['exitCode']}", flush=True)

    payload = {
        "schemaVersion": 1,
        "plan": "PT6-P0-001..040",
        "generatedAt": now(),
        "environment": metadata,
        "gates": results,
        "summary": {
            status: sum(item["status"] == status for item in results)
            for status in ("pass", "fail", "blocked_env")
        },
    }
    (REPORT_DIR / "index.json").write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    overall = all(item["status"] == "pass" for item in results)
    print(f"PT6-P0 gates pass={payload['summary']['pass']} fail={payload['summary']['fail']} blocked_env={payload['summary']['blocked_env']}")
    return 0 if overall else 1


if __name__ == "__main__":
    raise SystemExit(main())
