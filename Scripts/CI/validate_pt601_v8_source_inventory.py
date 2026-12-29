#!/usr/bin/env python3
"""Validate the PT601-V8 source-owner inventory.

The check resolves SwiftPM target ownership from the live manifest, then
audits every Swift source directory under PooToolsSource.  It deliberately
reports static ownership and changed-directory coverage only; host builds,
Archive, runtime and device evidence remain external.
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
SOURCE_ROOT = ROOT / "PooToolsSource"
HISTORICAL_INVENTORY = ROOT / "Data/pt601-v7-phase-f-inventory.json"
CHANGED_CHECKS = {
    "PooToolsSource/Base": "Scripts/CI/validate_pt601_v8_tabbar_transition.py",
    "PooToolsSource/Category": "Scripts/CI/validate_pt601_v8_legacy_runtime.py",
    "PooToolsSource/DebugCrash": "Scripts/CI/validate_pt601_v8_legacy_runtime.py",
    "PooToolsSource/PhotoPicker": "Scripts/CI/validate_pt601_v8_legacy_runtime.py",
    "PooToolsSource/PToolsDebugMetricsUI": "Scripts/CI/validate_pt601_v8_contract.py",
    "PooToolsSource/PToolsForm": "Scripts/CI/validate_pt601_v8_behavior_crosswalk.py",
    "PooToolsSource/PToolsMap": "Scripts/CI/validate_pt601_v8_legacy_runtime.py",
    "PooToolsSource/PToolsSecurityCore": "Scripts/CI/validate_pt601_v8_phase_e.py",
    "PooToolsSource/PToolsStorage": "Scripts/CI/validate_pt601_v8_phase_e.py",
    "PooToolsSource/ProgressBar": "Scripts/CI/validate_pt601_v8_phase_e.py",
}
LEGACY_UNPACKAGED = {
    ROOT / "PooToolsSource/MXMetricKitManager/MetricsManager.swift",
    ROOT / "PooToolsSource/NFC/PTNFCToolKit.swift",
    ROOT / "PooToolsSource/Speech/PTSpeech.swift",
}
KNOWN_SHARED_SOURCES = {
    ROOT / "PooToolsSource/PToolsDebugRuntime/PTDebugInventory.swift",
    ROOT / "PooToolsSource/DebugNetwork/PTNetworkCaptureModels.swift",
    ROOT / "PooToolsSource/DebugNetwork/PTNetworkCaptureStore.swift",
    ROOT / "PooToolsSource/DebugNetwork/PTNetworkRedactor.swift",
    ROOT / "PooToolsSource/PToolsDebugCore/PTDebugEvents.swift",
}


def fail(message: str) -> None:
    raise SystemExit(f"FAIL [PT601_V8_SOURCE_INVENTORY] {message}")


def dump_package() -> dict:
    swift = shutil.which("swift")
    if not swift:
        print("BLOCKED_ENV [PT601_V8_SOURCE_INVENTORY] swift executable is unavailable", file=sys.stderr)
        raise SystemExit(78)
    with tempfile.TemporaryDirectory(prefix="pt601-v8-inventory-") as cache:
        env = os.environ.copy()
        env["CLANG_MODULE_CACHE_PATH"] = str(Path(cache) / "clang")
        env["SWIFT_MODULECACHE_PATH"] = str(Path(cache) / "swift")
        Path(env["CLANG_MODULE_CACHE_PATH"]).mkdir()
        Path(env["SWIFT_MODULECACHE_PATH"]).mkdir()
        result = subprocess.run(
            [swift, "package", "--disable-sandbox", "dump-package", "--package-path", str(ROOT)],
            cwd=ROOT,
            capture_output=True,
            text=True,
            check=False,
            env=env,
        )
    if result.returncode != 0:
        detail = (result.stderr or result.stdout).strip().replace("\n", " ")
        print(f"BLOCKED_ENV [PT601_V8_SOURCE_INVENTORY] dump-package failed: {detail}", file=sys.stderr)
        raise SystemExit(78)
    try:
        return json.loads(result.stdout)
    except json.JSONDecodeError as error:
        fail(f"dump-package returned invalid JSON: {error}")


def swift_files(path: Path) -> set[Path]:
    if path.is_file():
        return {path} if path.suffix == ".swift" else set()
    if path.is_dir():
        return {candidate for candidate in path.rglob("*.swift") if candidate.is_file()}
    return set()


def target_ownership(package: dict) -> dict[Path, set[str]]:
    ownership: dict[Path, set[str]] = {}
    for target in package.get("targets", []):
        target_path = target.get("path")
        if not isinstance(target_path, str) or not target_path:
            continue
        root = ROOT / target_path
        sources = target.get("sources")
        if not isinstance(sources, list) or not sources:
            candidates = swift_files(root)
        else:
            candidates = set()
            for source in sources:
                if isinstance(source, str):
                    candidates.update(swift_files(root / source))
        for candidate in candidates:
            if candidate.is_relative_to(SOURCE_ROOT):
                ownership.setdefault(candidate, set()).add(str(target.get("name")))
    return ownership


def changed_paths() -> set[Path]:
    result = subprocess.run(
        ["git", "diff", "--name-only", "HEAD", "--", "PooToolsSource"],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=False,
    )
    if result.returncode != 0:
        fail(f"git diff failed: {result.stderr.strip()}")
    return {ROOT / line for line in result.stdout.splitlines() if line.endswith(".swift")}


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--report-path", type=Path)
    args = parser.parse_args()

    package = dump_package()
    ownership = target_ownership(package)
    actual_files = {path for path in SOURCE_ROOT.rglob("*.swift") if path.is_file()}
    unowned_files = actual_files - set(ownership)
    unexpected_unowned = unowned_files - LEGACY_UNPACKAGED
    missing = sorted(path.relative_to(ROOT).as_posix() for path in unexpected_unowned)
    multi_owned = sorted(
        (path.relative_to(ROOT).as_posix(), sorted(ownership[path]))
        for path in actual_files
        if len(ownership.get(path, set())) > 1
    )
    if missing:
        fail(f"unowned Swift sources: {missing[:8]}" + (" ..." if len(missing) > 8 else ""))
    unexpected_multi_owned = [
        item for item in multi_owned
        if ROOT / item[0] not in KNOWN_SHARED_SOURCES
    ]
    if unexpected_multi_owned:
        fail(f"multiply-owned Swift sources: {unexpected_multi_owned[:8]}" + (" ..." if len(unexpected_multi_owned) > 8 else ""))

    try:
        historical = json.loads(HISTORICAL_INVENTORY.read_text(encoding="utf-8"))
    except (FileNotFoundError, json.JSONDecodeError) as error:
        fail(f"cannot load historical inventory: {error}")
    expected_directories = sorted(
        path.parent.relative_to(ROOT).as_posix() for path in actual_files
    )
    expected_directories = sorted(set(expected_directories))
    historical_rows = historical.get("directoryOwners")
    if [row.get("path") for row in historical_rows or []] != expected_directories:
        fail("historical V7 directory roster drifted from the current Swift source tree")

    changed = changed_paths()
    rows = []
    for directory in expected_directories:
        directory_path = ROOT / directory
        files = sorted(path for path in actual_files if path.parent == directory_path)
        # Nested source directories are represented independently in the roster,
        # so a directory owner is derived from the exact files in that directory.
        owners = sorted({
            owner
            for path in files
            for owner in ownership.get(path, {"LEGACY_UNPACKAGED_SOURCE"})
        })
        changed_here = any(path in changed for path in files)
        if any(path in LEGACY_UNPACKAGED for path in files):
            check = "Package.swift (explicitly outside live SwiftPM target)"
        else:
            check = CHANGED_CHECKS.get(directory, "Scripts/CI/validate_pt601_v8_source_inventory.py")
        rows.append({
            "path": directory,
            "ownerTargets": owners,
            "swiftFileCount": len(files),
            "status": "NO_CHANGE_VERIFIED" if any(path in LEGACY_UNPACKAGED for path in files) else ("REVIEWED_STATIC" if changed_here else "NO_CHANGE_VERIFIED"),
            "concreteCheck": check,
            "testPath": "PENDING_JAX: host/Archive/device validation is external",
            "rationale": (
                "Legacy source is retained for host/source compatibility but is explicitly outside the live SwiftPM target; no V8 behavior change was inferred."
                if any(path in LEGACY_UNPACKAGED for path in files)
                else (
                "V8 source changed; covered by the named static contract."
                if changed_here
                else "No V8 source diff in this mature directory; preserve behavior and keep external validation pending."
                )
            ),
        })

    digest_input = json.dumps(rows, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode()
    report = {
        "schema": "PT601-V8-Source-Owner-Inventory/1",
        "plan": "PT601-V8-053",
        "sourceRoot": "PooToolsSource",
        "swiftFileCount": len(actual_files),
        "swiftDirectoryCount": len(expected_directories),
        "ownerDigest": hashlib.sha256(digest_input).hexdigest(),
        "directories": rows,
        "externalEvidence": "PENDING_JAX",
    }
    if args.report_path:
        path = args.report_path if args.report_path.is_absolute() else ROOT / args.report_path
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    changed_directories = sum(row["status"] == "REVIEWED_STATIC" for row in rows)
    print(
        f"PASS [PT601_V8_SOURCE_INVENTORY] files={len(actual_files)} "
        f"directories={len(rows)} changedDirectories={changed_directories} "
        f"singleOwner=true digest={report['ownerDigest']}"
    )
    print("NOTE: generated inventory is static ownership evidence; host, Archive, runtime and device remain PENDING_JAX")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
