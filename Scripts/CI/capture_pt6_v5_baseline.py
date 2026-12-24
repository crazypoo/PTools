#!/usr/bin/env python3
"""Capture the reproducible PT6-V5 candidate baseline without building an app."""

from __future__ import annotations

import hashlib
import json
import platform
import subprocess
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo


ROOT = Path(__file__).resolve().parents[2]
OUTPUT = ROOT / "Data/pt6-v5-baseline.json"


def command(*args: str) -> str:
    try:
        result = subprocess.run(args, cwd=ROOT, capture_output=True, text=True, check=False)
    except OSError as error:
        return f"unavailable: {error}"
    return (result.stdout + result.stderr).strip()


def sha256(path: Path) -> str | None:
    if not path.is_file():
        return None
    return hashlib.sha256(path.read_bytes()).hexdigest()


def source_inputs_digest() -> str:
    digest = hashlib.sha256()
    for relative in ("VERSION", "Package.swift", "Package.resolved", "Podfile", "Podfile.lock"):
        digest.update(relative.encode())
        digest.update(b"\0")
        path = ROOT / relative
        if path.is_file():
            digest.update(path.read_bytes())
    return digest.hexdigest()


def main() -> int:
    status = command("git", "status", "--short")
    payload = {
        "schemaVersion": 1,
        "plan": "PT6-V5-001..144",
        "version": (ROOT / "VERSION").read_text(encoding="utf-8").strip(),
        "capturedAt": datetime.now(ZoneInfo("Asia/Shanghai")).isoformat(timespec="seconds"),
        "sourceRevision": command("git", "rev-parse", "HEAD") or "working-tree",
        "branch": command("git", "branch", "--show-current") or "DETACHED",
        "workingTree": "CLEAN" if not status else "DIRTY",
        "workingTreeStatus": status.splitlines(),
        "sourceInputsDigest": source_inputs_digest(),
        "inputs": {
            relative: {"sha256": sha256(ROOT / relative)}
            for relative in ("VERSION", "Package.swift", "Package.resolved", "Podfile", "Podfile.lock")
        },
        "toolchain": {
            "xcode": command("xcodebuild", "-version"),
            "swift": command("swift", "--version"),
            "iosSimulatorSDK": command("xcrun", "--sdk", "iphonesimulator", "--show-sdk-version"),
            "developerDir": command("xcode-select", "-p"),
            "host": platform.platform(),
        },
        "deviceValidation": "PENDING_JAX",
        "archiveValidation": "PENDING_JAX",
        "releaseAction": "NO_TAG_OR_RELEASE_BY_CODEX",
    }
    OUTPUT.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({"sourceRevision": payload["sourceRevision"], "workingTree": payload["workingTree"], "sourceInputsDigest": payload["sourceInputsDigest"]}, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
