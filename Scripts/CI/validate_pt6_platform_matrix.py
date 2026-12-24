#!/usr/bin/env python3
"""Validate platform declarations from a live SwiftPM dump.

This is a contract check, not a substitute for compiling every Apple SDK. It
classifies each target from imports and records unsupported host builds as
explicitly blocked instead of claiming cross-platform support.
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
PLATFORMS = {"iOS", "macOS", "tvOS", "watchOS", "visionOS"}


def load_manifest(path: Path | None) -> dict:
    if path:
        return json.loads(path.read_text(encoding="utf-8"))
    command = ["bash", "-lc", "source Scripts/CI/pt6_swiftpm_env.sh && pt6_swift_package dump-package"]
    result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, check=False)
    if result.returncode:
        raise RuntimeError(result.stderr or result.stdout)
    return json.loads(result.stdout)


def imports(path: Path) -> set[str]:
    if not path.is_dir():
        return set()
    values: set[str] = set()
    for source in path.rglob("*.swift"):
        values.update(re.findall(r"^\s*import\s+([A-Za-z][A-Za-z0-9_]*)", source.read_text(encoding="utf-8", errors="replace"), re.MULTILINE))
    return values


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--manifest-json", type=Path)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    try:
        manifest = load_manifest(args.manifest_json)
    except (OSError, ValueError, RuntimeError) as error:
        print(f"BLOCKED_ENV: unable to load live manifest: {error}")
        return 78

    name_map = {"ios": "iOS", "macos": "macOS", "tvos": "tvOS", "watchos": "watchOS", "visionos": "visionOS"}
    declared = {
        name_map.get(str(item.get("platformName", item.get("name", ""))).lower(), str(item.get("name", ""))): item.get("version", "")
        for item in manifest.get("platforms", [])
    }
    missing = sorted(PLATFORMS - set(declared))
    rows = []
    for target in manifest.get("targets", []):
        name = target.get("name", "")
        source_path = ROOT / str(target.get("path", ""))
        modules = imports(source_path)
        ui_only = bool(modules & {"UIKit", "SwiftUI", "WatchKit", "AppKit", "MapKit", "AVFoundation", "CoreBluetooth"})
        status = "REVIEW_UI_PLATFORM_MATRIX" if ui_only else "FOUNDATION_DECLARATION_OK"
        rows.append({"target": name, "path": target.get("path", ""), "imports": sorted(modules), "classification": status, "declaredPlatforms": declared})
    payload = {"schemaVersion": 1, "source": "swift package dump-package", "platforms": declared, "missingDeclarations": missing, "targets": rows}
    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    if missing:
        print("FAIL: missing platform declarations: " + ", ".join(missing))
        return 1
    print(f"PASS: platform declarations={len(declared)} targets={len(rows)}; UI targets require per-platform build evidence")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
