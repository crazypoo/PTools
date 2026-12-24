#!/usr/bin/env python3
"""Run PT6-P1 static, deterministic test, and environment-sensitive gates."""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import subprocess
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo


ROOT = Path(__file__).resolve().parents[2]
REPORT_DIR = ROOT / "report/pt6-p1/gates"
ENV_FAILURE = re.compile(
    r"(?:BLOCKED_ENV|No such file|not available|unable to load standard library|sandbox|Operation not permitted|"
    r"permission denied|developer directory|Xcode mismatch|no simulator runtime|SDK .* not found|"
    r"failed to spawn|could not load|module cache)",
    re.IGNORECASE,
)

GATES: list[tuple[str, list[str]]] = [
    ("p1_contract", ["python3", "Scripts/CI/validate_pt6_p1_contract.py"]),
    ("p1_boundaries", ["bash", "Scripts/validate_p1_legacy_and_release_boundaries.sh"]),
    ("architecture_closure", ["bash", "Scripts/validate_p1_architecture_closure.sh"]),
    ("standalone_modules", ["bash", "Scripts/validate_p1_standalone_modules.sh"]),
    ("dependency_supply_chain", ["bash", "Scripts/validate_p1_dependency_supply_chain.sh"]),
    ("performance_registry", ["bash", "Scripts/validate_p1_performance_registry.sh"]),
    ("public_api_intent", ["bash", "Scripts/validate_p1_public_api_intent.sh"]),
    ("architecture_evidence", ["python3", "Scripts/CI/generate_pt6_p1_architecture_evidence.py"]),
    ("package_dump", ["bash", "-lc", "source Scripts/CI/pt6_swiftpm_env.sh && pt6_swift_package dump-package >/dev/null"]),
    ("ios_target_builds", ["bash", "Scripts/CI/validate_p1_ios_targets.sh"]),
    ("network_tests", ["bash", "-lc", "source Scripts/CI/pt6_swiftpm_env.sh && swift test --scratch-path \"$PT6_SWIFTPM_SCRATCH\" --disable-sandbox --filter PTNetworkQualityTests --enable-xctest --disable-swift-testing --no-parallel"]),
    ("security_tests", ["bash", "Scripts/CI/run_pt6_p1_security_xctest.sh"]),
    ("photo_picker_tests", ["bash", "-lc", "source Scripts/CI/pt6_swiftpm_env.sh && swift test --scratch-path \"$PT6_SWIFTPM_SCRATCH\" --disable-sandbox --filter PTMediaPickerOutcomeContractTests --enable-xctest --disable-swift-testing --no-parallel"]),
    ("git_diff_check", ["bash", "-lc", "git diff --check"]),
]


def now() -> str:
    return datetime.now(ZoneInfo("Asia/Shanghai")).isoformat(timespec="seconds")


def input_digest() -> str:
    value = hashlib.sha256()
    for relative in ("VERSION", "Package.swift", "Package.resolved", "Podfile", "Podfile.lock"):
        path = ROOT / relative
        value.update(relative.encode())
        value.update(b"\0")
        if path.is_file():
            value.update(path.read_bytes())
    return value.hexdigest()


def command(*args: str) -> str:
    try:
        result = subprocess.run(args, cwd=ROOT, capture_output=True, text=True, timeout=30)
        return (result.stdout + result.stderr).strip().replace("\n", " ")
    except (OSError, subprocess.TimeoutExpired) as error:
        return f"unavailable: {error}"


def run_gate(gate_id: str, args: list[str], metadata: dict[str, str]) -> dict[str, object]:
    started = now()
    try:
        result = subprocess.run(args, cwd=ROOT, capture_output=True, text=True, timeout=1800)
        output = result.stdout + result.stderr
        exit_code = result.returncode
    except subprocess.TimeoutExpired as error:
        output = (error.stdout or "") + (error.stderr or "") + "\nTIMEOUT after 1800 seconds\n"
        exit_code = 124
    except OSError as error:
        output = f"{type(error).__name__}: {error}\n"
        exit_code = 127
    ended = now()
    status = "pass" if exit_code == 0 else ("blocked_env" if ENV_FAILURE.search(output) else "fail")
    log = REPORT_DIR / f"{gate_id}.log"
    log.write_text(output, encoding="utf-8", errors="replace")
    return {
        "id": gate_id,
        "command": args,
        "startedAt": started,
        "endedAt": ended,
        "exitCode": exit_code,
        "status": status,
        "log": str(log.relative_to(ROOT)),
        "sourceRevision": metadata["sourceRevision"],
        "sourceInputsDigest": metadata["sourceInputsDigest"],
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--gate", action="append", dest="selected")
    args = parser.parse_args()
    selected = set(args.selected or [])
    known = {gate_id for gate_id, _ in GATES}
    unknown = selected - known
    if unknown:
        parser.error("unknown gate(s): " + ", ".join(sorted(unknown)))

    REPORT_DIR.mkdir(parents=True, exist_ok=True)
    metadata = {
        "sourceRevision": command("git", "rev-parse", "HEAD") or "working-tree",
        "branch": command("git", "branch", "--show-current") or "DETACHED",
        "version": (ROOT / "VERSION").read_text(encoding="utf-8").strip(),
        "swift": command("swift", "--version"),
        "xcode": command("xcodebuild", "-version"),
        "iosSimulatorSDK": command("xcrun", "--sdk", "iphonesimulator", "--show-sdk-version"),
        "sourceInputsDigest": input_digest(),
    }
    previous: dict[str, dict] = {}
    index = REPORT_DIR / "index.json"
    if index.is_file():
        try:
            prior_payload = json.loads(index.read_text(encoding="utf-8"))
            previous = {
                item["id"]: item
                for item in prior_payload.get("gates", [])
                if isinstance(item, dict) and item.get("id")
            }
        except (OSError, json.JSONDecodeError):
            previous = {}

    results_by_id = dict(previous)
    for gate_id, gate_args in GATES:
        if selected and gate_id not in selected:
            continue
        print(f"[PT6-P1][{gate_id}] {gate_args}", flush=True)
        result = run_gate(gate_id, gate_args, metadata)
        results_by_id[gate_id] = result
        print(f"[PT6-P1][{gate_id}] {result['status']} exit={result['exitCode']}", flush=True)

    results = [results_by_id[gate_id] for gate_id, _ in GATES if gate_id in results_by_id]

    payload = {
        "schemaVersion": 1,
        "plan": "PT6-P1-001..060",
        "generatedAt": now(),
        "environment": metadata,
        "gates": results,
        "summary": {status: sum(item["status"] == status for item in results) for status in ("pass", "fail", "blocked_env")},
    }
    (REPORT_DIR / "index.json").write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(
        f"PT6-P1 gates pass={payload['summary']['pass']} fail={payload['summary']['fail']} "
        f"blocked_env={payload['summary']['blocked_env']}"
    )
    return 0 if all(item["status"] == "pass" for item in results) else 1


if __name__ == "__main__":
    raise SystemExit(main())
