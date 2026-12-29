#!/usr/bin/env python3
"""Static gate for PT601-V13 Phase D (consumer/demo/audit closure)."""

from __future__ import annotations

import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def fail(message: str) -> None:
    print(f"FAIL [PT601_V13_PHASE_D] {message}", file=sys.stderr)
    raise SystemExit(1)


def run(script: str) -> None:
    result = subprocess.run([sys.executable, str(ROOT / script)], cwd=ROOT, text=True, capture_output=True)
    if result.returncode:
        fail(result.stderr.strip() or f"{script} failed")


def main() -> int:
    run("Scripts/CI/pt601_v13_inventory.py")
    run("Scripts/CI/pt601_v13_localization_audit.py")

    package = (ROOT / "Package.swift").read_text(encoding="utf-8")
    if 'name: "PToolsLocalizationTests"' not in package or 'dependencies: ["PToolsLocalization"]' not in package:
        fail("independent PToolsLocalizationTests consumer target is missing")
    tests = (ROOT / "Tests/PToolsLocalizationTests/PTLocalizationTests.swift").read_text(encoding="utf-8")
    for marker in ("PTLocalizationService", "testServiceKeepsRevisionStableForSameLanguage", "localizedPlural"):
        if marker not in tests:
            fail(f"consumer tests missing {marker}")

    demo = (ROOT / "PooTools/PTDemoCatalog.swift").read_text(encoding="utf-8")
    for marker in ("theme.localization-catalog", "PTLocalizationCatalogDemoViewController", "PToolsLocalization"):
        if marker not in demo:
            fail(f"Demo localization entry missing {marker}")

    print("PASS [PT601_V13_PHASE_D] independentConsumer=present demoEntry=present translationAudit=reviewOnly inventory=clean")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
