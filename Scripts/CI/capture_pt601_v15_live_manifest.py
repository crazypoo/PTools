#!/usr/bin/env python3
"""Capture the real PT601-V15 SwiftPM manifest and compare its freeze.

The committed one-pass report remains a generated snapshot.  This command
always invokes ``swift package dump-package`` through the repository wrapper,
checks the frozen product/target identity and verifies the independent
consumer product fixtures.  It never turns a missing toolchain into PASS.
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
FREEZE = ROOT / "Data/pt601-v15-manifest-freeze.json"
sys.path.insert(0, str(ROOT / "Scripts/CI"))

from pt601_manifest_normalizer import semantic_hash


def blocked(message: str) -> int:
    print(f"BLOCKED_ENV [PT601_V15_MANIFEST] {message}", file=sys.stderr)
    return 78


def fail(message: str) -> int:
    print(f"FAIL [PT601_V15_MANIFEST] {message}", file=sys.stderr)
    return 1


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


def parse_manifest_output(payload: str) -> dict[str, object]:
    try:
        value = json.loads(payload)
    except json.JSONDecodeError as error:
        raise RuntimeError(f"dump-package returned invalid JSON: {error}") from error
    if not isinstance(value, dict):
        raise RuntimeError("dump-package root is not an object")
    return value


def canonical_hash(value: object) -> str:
    return semantic_hash(value)


def target_names_hash(manifest: dict[str, object]) -> str:
    names = sorted(
        str(item.get("name"))
        for item in manifest.get("targets", [])
        if isinstance(item, dict) and item.get("name")
    )
    return hashlib.sha256(json.dumps(names, ensure_ascii=False).encode("utf-8")).hexdigest()


def run_live_manifest() -> tuple[int, dict[str, object] | None, str]:
    if shutil.which("swift") is None:
        return 78, None, "swift executable is unavailable"
    with tempfile.TemporaryDirectory(prefix="pt601-v15-manifest-", dir="/tmp") as temporary:
        environment = os.environ.copy()
        environment["PT6_REPO_ROOT"] = str(ROOT)
        environment["PT6_SWIFTPM_ROOT"] = temporary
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
        detail = (result.stderr or result.stdout).strip()
        return classify_live_manifest_failure(detail), None, detail
    try:
        return 0, parse_manifest_output(result.stdout), ""
    except RuntimeError as error:
        return 1, None, str(error)


def compare_fixtures(manifest: dict[str, object]) -> list[str]:
    failures: list[str] = []
    library_names = {
        str(item.get("name"))
        for item in manifest.get("products", [])
        if isinstance(item, dict) and "library" in (item.get("type") or {})
    }
    for relative, key in (
        ("Tests/SPMConsumerFixtures/Generated/ProductIndex.json", "index"),
        ("Tests/SPMConsumerFixtures/ProductImportMatrix.json", "matrix"),
    ):
        path = ROOT / relative
        try:
            value = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as error:
            failures.append(f"{key} fixture unreadable: {error}")
            continue
        if key == "index":
            names = {
                str(item.get("product"))
                for item in value
                if isinstance(item, dict) and item.get("kind") == "library"
            }
        else:
            names = {
                str(item.get("product"))
                for item in value.get("products", [])
                if isinstance(item, dict) and item.get("kind") == "library"
            }
        if names != library_names:
            failures.append(f"{key} library products do not match live dump-package")
    return failures


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    try:
        freeze = json.loads(FREEZE.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        return fail(f"manifest freeze unreadable: {error}")
    if freeze.get("schema") != "PT601-V15-SPM-Manifest-Freeze/1":
        return fail("manifest freeze schema mismatch")

    code, manifest, detail = run_live_manifest()
    if code == 78:
        return blocked(detail)
    if code:
        return fail(detail)
    assert manifest is not None
    products = manifest.get("products", [])
    targets = manifest.get("targets", [])
    libraries = {
        str(item.get("name"))
        for item in products
        if isinstance(item, dict) and "library" in (item.get("type") or {})
    }
    product_names = {
        str(item.get("name"))
        for item in products
        if isinstance(item, dict) and item.get("name")
    }
    checks = {
        "manifestSHA256": canonical_hash(manifest),
        "targetNamesSHA256": target_names_hash(manifest),
        "productCount": len(products),
        "libraryProductCount": len(libraries),
        "targetCount": len(targets),
    }
    failures = [
        f"{key} drifted: expected {freeze.get(key)!r}, actual {value!r}"
        for key, value in checks.items()
        if freeze.get(key) != value
    ]
    for required in freeze.get("requiredLibraryProducts", []):
        if required not in libraries:
            failures.append(f"required library product is missing: {required}")
    for forbidden in freeze.get("forbiddenProducts", []):
        if forbidden in product_names:
            failures.append(f"forbidden product remains live: {forbidden}")
    failures.extend(compare_fixtures(manifest))
    evidence = {
        "schema": "PT601-V15-Live-Manifest-Evidence/1",
        "generatedFrom": "swift package dump-package via Scripts/CI/pt6_swiftpm_env.sh",
        "status": "PASS" if not failures else "FAIL",
        "freeze": str(FREEZE.relative_to(ROOT)),
        "checks": checks,
        "comparison": "match" if not failures else failures,
    }
    if args.output:
        destination = args.output if args.output.is_absolute() else ROOT / args.output
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_text(json.dumps(evidence, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    if failures:
        for failure in failures:
            print(f"FAIL [PT601_V15_MANIFEST] {failure}", file=sys.stderr)
        return 1
    print(
        "PASS [PT601_V15_MANIFEST] "
        f"products={checks['productCount']} libraries={checks['libraryProductCount']} "
        f"targets={checks['targetCount']} snapshot=match"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
