#!/usr/bin/env python3
"""Capture the live 6.0.1 V1 implementation baseline.

The baseline deliberately records source revision separately from the working
tree state.  Generated reports and device evidence are not treated as source
inputs and are never used to manufacture a clean release claim.
"""

from __future__ import annotations

import hashlib
import json
import os
import platform
import subprocess
import tempfile
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo


ROOT = Path(__file__).resolve().parents[2]
OUTPUT = ROOT / "Data/pt601-v1-baseline.json"


def command(*args: str) -> str:
    result = subprocess.run(args, cwd=ROOT, capture_output=True, text=True, check=False)
    return (result.stdout + result.stderr).strip()


def source_digest() -> str:
    # Include the working tree, not only the Git index.  PT601 is implemented
    # before its final commit, so a digest based solely on git ls-files would
    # silently omit new source, fixtures and validators.
    roots = ("PooTools", "PooToolsSource", "Scripts", "Tests", "docs")
    paths = {"VERSION", "Package.swift", "Package.resolved"}
    for root_name in roots:
        root = ROOT / root_name
        if root.is_dir():
            paths.update(
                str(path.relative_to(ROOT))
                for path in root.rglob("*")
                if path.is_file()
            )
    digest = hashlib.sha256()
    for relative in sorted(path for path in paths if path and not path.startswith(("report/", ".build/"))):
        path = ROOT / relative
        if not path.is_file():
            continue
        digest.update(relative.encode("utf-8"))
        digest.update(b"\0")
        digest.update(path.read_bytes())
        digest.update(b"\0")
    return digest.hexdigest()


def dump_package() -> dict:
    with tempfile.TemporaryDirectory(prefix="pt601-v1-", dir="/tmp") as temp:
        environment = os.environ.copy()
        environment["PT6_REPO_ROOT"] = str(ROOT)
        environment["PT6_SWIFTPM_ROOT"] = temp
        environment["PT6_SWIFTPM_DISABLE_SANDBOX"] = "1"
        result = subprocess.run(
            ["bash", "-lc", "source Scripts/CI/pt6_swiftpm_env.sh && pt6_swift_package dump-package"],
            cwd=ROOT,
            env=environment,
            capture_output=True,
            text=True,
            check=False,
        )
        if result.returncode != 0:
            raise RuntimeError(result.stdout + result.stderr)
        return json.loads(result.stdout)


def main() -> int:
    package = dump_package()
    revision = command("git", "rev-parse", "HEAD") or "working-tree"
    tag_revision = command("git", "rev-parse", "6.0.0^{commit}")
    status = command("git", "status", "--short")
    payload = {
        "schemaVersion": 1,
        "plan": "PT601-V1-001..128",
        "currentVersion": (ROOT / "VERSION").read_text(encoding="utf-8").strip(),
        "targetVersion": "6.0.1",
        "sourceRevision": revision,
        "protectedTag": "6.0.0",
        "protectedTagRevision": tag_revision,
        "sourceInputsDigest": source_digest(),
        "workingTree": "DIRTY" if status else "CLEAN",
        "generatedAt": datetime.now(ZoneInfo("Asia/Shanghai")).isoformat(timespec="seconds"),
        "host": {
            "platform": platform.platform(),
            "machine": platform.machine(),
            "xcode": command("xcodebuild", "-version"),
            "swift": command("swift", "--version"),
            "iosSimulatorSDK": command("xcrun", "--sdk", "iphonesimulator", "--show-sdk-version"),
        },
        "swiftpm": {
            "productCount": len(package.get("products", [])),
            "targetCount": len(package.get("targets", [])),
            "products": sorted(product.get("name", "") for product in package.get("products", [])),
            "targets": sorted(target.get("name", "") for target in package.get("targets", [])),
            "platforms": package.get("platforms", []),
        },
        "validationPolicy": {
            "static": "implementer",
            "unitAndConsumerBuild": "NOT_RUN unless explicitly executed",
            "deviceArchiveSigningPerformance": "PENDING_JAX",
            "publish": "requires separate authorization",
        },
    }
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"PASS [PT601_V1_BASELINE] revision={revision} products={payload['swiftpm']['productCount']} targets={payload['swiftpm']['targetCount']}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
