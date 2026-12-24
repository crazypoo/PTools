#!/usr/bin/env python3
"""Capture the immutable inputs used by the PT6 V6 implementation ledger."""

from __future__ import annotations

import hashlib
import json
import platform
import subprocess
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo


ROOT = Path(__file__).resolve().parents[2]
OUTPUT = ROOT / "Data/pt6-v6-baseline.json"


def command(*args: str) -> str:
    result = subprocess.run(args, cwd=ROOT, capture_output=True, text=True, check=False)
    return (result.stdout + result.stderr).strip()


def digest() -> str:
    value = hashlib.sha256()
    for relative in ("VERSION", "Package.swift", "Package.resolved", "Podfile", "Podfile.lock"):
        value.update(relative.encode())
        value.update(b"\0")
        path = ROOT / relative
        if path.is_file():
            value.update(path.read_bytes())
    return value.hexdigest()


def main() -> int:
    tracked_docs = command("git", "ls-files", "Docs/*").splitlines()
    canonical_docs = command("git", "ls-files", "docs/*").splitlines()
    payload = {
        "schemaVersion": 1,
        "plan": "PT6-V6-001..088",
        "version": (ROOT / "VERSION").read_text(encoding="utf-8").strip(),
        "sourceRevision": command("git", "rev-parse", "HEAD") or "working-tree",
        "sourceInputsDigest": digest(),
        "workingTree": "DIRTY" if command("git", "status", "--short") else "CLEAN",
        "generatedAt": datetime.now(ZoneInfo("Asia/Shanghai")).isoformat(timespec="seconds"),
        "host": {
            "platform": platform.platform(),
            "machine": platform.machine(),
            "xcode": command("xcodebuild", "-version"),
            "swift": command("swift", "--version").splitlines()[0] if command("swift", "--version") else "",
            "iosSimulatorSDK": command("xcrun", "--sdk", "iphonesimulator", "--show-sdk-version"),
        },
        "documentation": {
            "canonicalRoot": "docs/",
            "trackedLegacyDocsCount": len(tracked_docs),
            "trackedCanonicalDocsCount": len(canonical_docs),
            "caseOnlyRenameRequired": bool(tracked_docs),
        },
        "validationPolicy": {
            "static": "implementer",
            "unitAndConsumerBuild": "NOT_RUN unless explicitly executed",
            "deviceArchiveSigning": "PENDING_JAX",
            "publish": "requires separate authorization",
        },
    }
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"PASS [PT6_V6_BASELINE] revision={payload['sourceRevision']} docs_legacy={len(tracked_docs)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
