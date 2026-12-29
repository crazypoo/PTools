#!/usr/bin/env python3
"""Static gate for PT601-V13 Phase B (Inspector resources and decoupling)."""

from __future__ import annotations

import re
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
INSPECTOR = ROOT / "PooToolsSource/Inspector"
ASSET_OWNER = INSPECTOR / "Resources/ElementLibrary.xcassets"
OLD_ASSET_OWNER = ROOT / "PooToolsSource/Resource/ElementLibrary.xcassets"
PACKAGE = ROOT / "Package.swift"


def fail(message: str) -> None:
    print(f"FAIL [PT601_V13_PHASE_B] {message}", file=sys.stderr)
    raise SystemExit(1)


def main() -> int:
    if not ASSET_OWNER.is_dir():
        fail(f"Inspector asset owner is missing: {ASSET_OWNER.relative_to(ROOT)}")
    if OLD_ASSET_OWNER.exists():
        fail("legacy shared Resource/ElementLibrary.xcassets still exists")

    asset_sets = sorted(ASSET_OWNER.rglob("*.imageset"))
    if len(asset_sets) < 24:
        fail(f"expected at least 24 Inspector image sets, found {len(asset_sets)}")

    swift_sources = sorted(INSPECTOR.rglob("*.swift"))
    source_text = "\n".join(path.read_text(encoding="utf-8") for path in swift_sources)
    if re.search(r"\.icon\([^\n]*\)!", source_text):
        fail("force-unwrapped Inspector icon lookup remains")
    if re.search(r"^\s*import\s+ptools\s*$", source_text, re.MULTILINE | re.IGNORECASE):
        fail("Inspector still imports the umbrella ptools target")
    if "PTDebugInspectorPixelBudget.fitting" not in source_text:
        fail("Inspector local renderer does not use the shared physical pixel budget")

    package = PACKAGE.read_text(encoding="utf-8")
    target_match = re.search(
        r'\.target\(\s*\n\s*name:\s*"PToolsDebugInspectorUI"(?P<body>.*?)(?=\n\s*\.target\(|\n\s*\.testTarget\(|\Z)',
        package,
        re.DOTALL,
    )
    if not target_match:
        fail("PToolsDebugInspectorUI target declaration not found")
    target_body = target_match.group("body")
    if re.search(r'"ptools"', target_body):
        fail("PToolsDebugInspectorUI still depends on the umbrella ptools target")
    if 'resources: [.process("Resources")]' not in target_body:
        fail("PToolsDebugInspectorUI does not process its own Resources directory")

    print(
        "PASS [PT601_V13_PHASE_B] "
        f"assetSets={len(asset_sets)} safeIcons=verified sharedPixelBudget=verified "
        "inspectorDependency=decoupled"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
