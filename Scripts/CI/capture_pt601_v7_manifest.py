#!/usr/bin/env python3
"""Capture the live SwiftPM graph for the current PT601-V7 candidate.

The old report/spm/onepass snapshot is historical input only. This command
never rewrites it and never fabricates a graph when SwiftPM is unavailable.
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
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def digest_inputs() -> str:
    hasher = hashlib.sha256()
    for relative in ("Package.swift", "Package.resolved", "PooTools.xcodeproj/project.pbxproj"):
        path = ROOT / relative
        if path.is_file():
            hasher.update(relative.encode())
            hasher.update(path.read_bytes())
    return hasher.hexdigest()


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", default="report/pt601-v7/manifest.json")
    parser.add_argument("--provenance-output", default="report/pt601-v7/manifest.provenance.json")
    parser.add_argument("--plan", default="PT601-V7-001..106")
    args = parser.parse_args()

    swift = shutil.which("swift")
    if not swift:
        print("BLOCKED_ENV [PT601_V7_MANIFEST] swift executable is unavailable", file=sys.stderr)
        return 78

    command = [swift, "package", "--disable-sandbox", "dump-package", "--package-path", str(ROOT)]
    with tempfile.TemporaryDirectory(prefix="pt601-manifest-") as cache:
        env = os.environ.copy()
        env["CLANG_MODULE_CACHE_PATH"] = str(Path(cache) / "clang")
        env["SWIFT_MODULECACHE_PATH"] = str(Path(cache) / "swift")
        Path(env["CLANG_MODULE_CACHE_PATH"]).mkdir()
        Path(env["SWIFT_MODULECACHE_PATH"]).mkdir()
        completed = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, check=False, env=env)
    if completed.returncode != 0:
        detail = (completed.stderr or completed.stdout).strip()
        print(f"BLOCKED_ENV [PT601_V7_MANIFEST] dump-package failed: {detail}", file=sys.stderr)
        return 78

    try:
        manifest = json.loads(completed.stdout)
    except json.JSONDecodeError as error:
        print(f"FAIL [PT601_V7_MANIFEST] dump-package returned invalid JSON: {error}", file=sys.stderr)
        return 1
    if not isinstance(manifest, dict):
        print("FAIL [PT601_V7_MANIFEST] manifest root must be an object", file=sys.stderr)
        return 1

    products = manifest.get("products", [])
    targets = manifest.get("targets", [])
    if not isinstance(products, list) or not isinstance(targets, list):
        print("FAIL [PT601_V7_MANIFEST] manifest products/targets must be arrays", file=sys.stderr)
        return 1

    output = ROOT / args.output
    provenance_output = ROOT / args.provenance_output
    output.parent.mkdir(parents=True, exist_ok=True)
    provenance_output.parent.mkdir(parents=True, exist_ok=True)
    payload = json.dumps(manifest, ensure_ascii=False, indent=2, sort_keys=True) + "\n"
    output.write_text(payload, encoding="utf-8")
    revision = subprocess.run(["git", "rev-parse", "HEAD"], cwd=ROOT, capture_output=True, text=True, check=False).stdout.strip()
    working_tree = bool(subprocess.run(["git", "status", "--porcelain"], cwd=ROOT, capture_output=True, text=True, check=False).stdout)
    tree = subprocess.run(["git", "write-tree"], cwd=ROOT, capture_output=True, text=True, check=False).stdout.strip()
    provenance = {
        "schema": "PT601-Live-Manifest-Provenance/2",
        "plan": args.plan,
        "generator": "swift package dump-package",
        "candidateRevision": revision,
        "candidateRevisionKind": "WORKTREE_SNAPSHOT" if working_tree else "COMMIT",
        "candidateTree": tree,
        "sourceInputsDigest": digest_inputs(),
        "manifestSHA256": hashlib.sha256(payload.encode()).hexdigest(),
        "productCount": len(products),
        "targetCount": len(targets),
        "workingTree": "DIRTY" if working_tree else "CLEAN",
    }
    provenance_output.write_text(json.dumps(provenance, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"PASS [PT601_V7_MANIFEST] products={len(products)} targets={len(targets)} revision={revision or 'UNKNOWN'}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
