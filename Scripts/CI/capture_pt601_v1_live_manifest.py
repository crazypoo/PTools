#!/usr/bin/env python3
"""Capture and compare the live SwiftPM manifest for PT601-V1.

The committed report is only a comparison snapshot.  The gate always invokes
the repository's SwiftPM wrapper first, then compares products, targets and
platform declarations against that snapshot.  A stale snapshot is a failure;
the script never turns a missing or blocked live invocation into a pass.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo


ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "Scripts/CI"))

from pt601_manifest_normalizer import normalize, semantic_differences, semantic_hash


class ManifestEnvironmentError(RuntimeError):
    """The live manifest cannot run because the host toolchain is unavailable."""


def is_environment_failure(detail: str) -> bool:
    normalized = detail.lower()
    markers = (
        "swift: command not found",
        "pt6_swift_package: command not found",
        "xcrun: error: active developer path",
        "xcrun: error: unable to find utility",
        "developer directory",
        "unable to find utility",
    )
    return any(marker in normalized for marker in markers)


def classify_live_manifest_failure(detail: str) -> int:
    """Return 78 only for a confirmed environment block; command errors are 1."""
    return 78 if is_environment_failure(detail) else 1


def parse_manifest_output(payload: str) -> dict:
    try:
        value = json.loads(payload)
    except json.JSONDecodeError as error:
        raise RuntimeError(f"live SwiftPM manifest is not valid JSON: {error}") from error
    if not isinstance(value, dict):
        raise RuntimeError("live SwiftPM manifest root is not an object")
    return value


def git(*args: str) -> str:
    result = subprocess.run(
        ["git", *args], cwd=ROOT, capture_output=True, text=True, check=False
    )
    return (result.stdout + result.stderr).strip()


def source_digest() -> str:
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
    for relative in sorted(
        path for path in paths if path and not path.startswith(("report/", ".build/"))
    ):
        path = ROOT / relative
        if not path.is_file():
            continue
        digest.update(relative.encode("utf-8"))
        digest.update(b"\0")
        digest.update(path.read_bytes())
        digest.update(b"\0")
    return digest.hexdigest()


def canonical(value: object) -> object:
    # Keep this compatibility name for V2 callers, but use one shared
    # checkout-path normalizer.  Array order is semantic and is preserved.
    return normalize(value)


def run_live_manifest() -> dict:
    if shutil.which("swift") is None:
        raise ManifestEnvironmentError("swift executable is unavailable")
    with tempfile.TemporaryDirectory(prefix="pt601-v1-manifest-", dir="/tmp") as temp:
        environment = os.environ.copy()
        environment["PT6_REPO_ROOT"] = str(ROOT)
        environment["PT6_SWIFTPM_ROOT"] = temp
        environment["PT6_SWIFTPM_DISABLE_SANDBOX"] = "1"
        result = subprocess.run(
            [
                "bash",
                "-lc",
                "source Scripts/CI/pt6_swiftpm_env.sh && pt6_swift_package dump-package",
            ],
            cwd=ROOT,
            env=environment,
            capture_output=True,
            text=True,
            check=False,
        )
    if result.returncode != 0:
        message = (result.stdout + result.stderr).strip()
        if classify_live_manifest_failure(message) == 78:
            raise ManifestEnvironmentError(f"live SwiftPM manifest blocked by environment: {message}")
        raise RuntimeError(f"live SwiftPM manifest command failed: {message}")
    return parse_manifest_output(result.stdout)


def compare(live: dict, snapshot: dict) -> list[str]:
    failures: list[str] = []
    live_normalized = canonical(live)
    snapshot_normalized = canonical(snapshot)
    if live_normalized != snapshot_normalized:
        live_products = {item.get("name") for item in live.get("products", [])}
        snapshot_products = {item.get("name") for item in snapshot.get("products", [])}
        live_targets = {item.get("name") for item in live.get("targets", [])}
        snapshot_targets = {item.get("name") for item in snapshot.get("targets", [])}
        missing_products = sorted(snapshot_products - live_products)
        extra_products = sorted(live_products - snapshot_products)
        missing_targets = sorted(snapshot_targets - live_targets)
        extra_targets = sorted(live_targets - snapshot_targets)
        if missing_products or extra_products:
            failures.append(
                "product mismatch: "
                f"missing={missing_products} extra={extra_products}"
            )
        if missing_targets or extra_targets:
            failures.append(
                "target mismatch: " f"missing={missing_targets} extra={extra_targets}"
            )
        failures.extend(semantic_differences(live, snapshot))
        if not failures:
            failures.append("live manifest differs from committed snapshot")
    return failures


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--snapshot",
        type=Path,
        default=ROOT / "report/spm/onepass/manifest.json",
        help="Committed manifest snapshot to compare against",
    )
    parser.add_argument(
        "--output",
        type=Path,
        help="Optional JSON evidence output; omitted output is not written",
    )
    parser.add_argument(
        "--refresh-snapshot",
        action="store_true",
        help="Replace the committed snapshot with the just-captured live manifest",
    )
    args = parser.parse_args()

    if not args.snapshot.is_file():
        print(f"FAIL [PT601_V1_LIVE_MANIFEST] missing snapshot: {args.snapshot}")
        return 1

    try:
        live = run_live_manifest()
    except ManifestEnvironmentError as error:
        print(f"BLOCKED_ENV [PT601_V1_LIVE_MANIFEST] {error}")
        return 78
    except RuntimeError as error:
        print(f"FAIL [PT601_V1_LIVE_MANIFEST] {error}")
        return 1

    snapshot = json.loads(args.snapshot.read_text(encoding="utf-8"))
    failures = compare(live, snapshot)
    if failures and args.refresh_snapshot:
        args.snapshot.write_text(
            json.dumps(live, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
        )
        snapshot = live
        failures = []
    status = "PASS" if not failures else "FAIL"
    evidence = {
        "schemaVersion": 1,
        "plan": "PT601-V1-116",
        "generatedFrom": "swift package dump-package via Scripts/CI/pt6_swiftpm_env.sh",
        "sourceRevision": git("rev-parse", "HEAD") or "working-tree",
        "sourceInputsDigest": source_digest(),
        "workingTree": "DIRTY" if git("status", "--short") else "CLEAN",
        "generatedAt": datetime.now(ZoneInfo("Asia/Shanghai")).isoformat(timespec="seconds"),
        "snapshot": str(args.snapshot.relative_to(ROOT)) if args.snapshot.is_relative_to(ROOT) else str(args.snapshot),
        "manifestSha256": semantic_hash(live),
        "productCount": len(live.get("products", [])),
        "targetCount": len(live.get("targets", [])),
        "comparison": "match" if not failures else failures,
        "manifest": live,
    }
    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(json.dumps(evidence, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    if failures:
        for failure in failures:
            print(f"FAIL [PT601_V1_LIVE_MANIFEST] {failure}")
        return 1
    print(
        "PASS [PT601_V1_LIVE_MANIFEST] "
        f"products={len(live.get('products', []))} targets={len(live.get('targets', []))} "
        "snapshot=match"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
