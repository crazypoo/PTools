#!/usr/bin/env python3
"""Validate the source artifacts and release invariants for PT6-P1-001..060."""

from __future__ import annotations

import re
import json
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def run(command: list[str]) -> tuple[int, str]:
    result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True)
    return result.returncode, (result.stdout + result.stderr).strip()


def main() -> int:
    failures: list[str] = []
    version = (ROOT / "VERSION").read_text(encoding="utf-8").strip()
    package = (ROOT / "Package.swift").read_text(encoding="utf-8", errors="replace")
    podfile = (ROOT / "Podfile").read_text(encoding="utf-8", errors="replace")

    if version != "6.0.0":
        failures.append(f"VERSION changed unexpectedly: {version}")
    if "PToolsSecurityCore" not in package:
        failures.append("PToolsSecurityCore is missing from Package.swift")
    if "PTNetworkLegacyAdapters" in package or (ROOT / "PooToolsSource/NetWork/PTNetworkLegacyAdapters.swift").exists():
        failures.append("retired PTNetworkLegacyAdapters boundary remains")
    if re.search(r'name: "PToolsNetworkModelCore"[\s\S]{0,260}PToolsModelLegacy', package):
        failures.append("PToolsNetworkModelCore still depends on a legacy model adapter")
    for pod in ("FLEX", "InAppViewDebugger", "LookinServer"):
        if not re.search(rf"pod ['\"]{re.escape(pod)}['\"],\s*:configurations\s*=>\s*\['Debug'\]", podfile):
            failures.append(f"{pod} is not Debug-only")

    required = (
        "PooToolsSource/PToolsSecurityCore/PTSecurityKeychainQuery.swift",
        "PooToolsSource/NetWork/PTNetworkModelBridge.swift",
        "docs/PT6/PT6_P1_DEBUG_RELEASE_POLICY.md",
        "docs/PT6/PT6_P1_001_060_IMPLEMENTATION_STATUS.md",
        "Data/pt6-p1-status.json",
        "Tests/PToolsNetworkTests/PTNetworkQualityTests.swift",
        "Tests/PToolsPhotoPickerTests/PTMediaPickerRemainingPlanTests.swift",
        "Tests/PToolsSecurityTests/PTSecurityTests.swift",
        "Scripts/validate_p1_legacy_and_release_boundaries.sh",
        "Scripts/CI/run_pt6_p1_gates.py",
        "Scripts/CI/generate_pt6_p1_status.py",
        "Scripts/CI/validate_p1_ios_targets.sh",
    )
    failures.extend(f"missing P1 artifact: {path}" for path in required if not (ROOT / path).is_file())

    status_path = ROOT / "Data/pt6-p1-status.json"
    if status_path.is_file():
        try:
            status = json.loads(status_path.read_text(encoding="utf-8"))
            task_ids = [task.get("taskID") for task in status.get("tasks", [])]
            expected_ids = [f"PT6-P1-{index:03d}" for index in range(1, 61)]
            if status.get("plan") != "PT6-P1-001..060":
                failures.append("P1 status ledger has an unexpected plan identifier")
            if task_ids != expected_ids:
                failures.append("P1 status ledger must contain PT6-P1-001 through PT6-P1-060 in order")
        except (OSError, json.JSONDecodeError) as error:
            failures.append(f"P1 status ledger is not valid JSON: {error}")

    code, output = run(["bash", "Scripts/validate_p1_legacy_and_release_boundaries.sh"])
    if code != 0:
        failures.append(output or "P1 boundary validator failed")

    if failures:
        for failure in failures:
            print(f"FAIL [PT6_P1_CONTRACT] {failure}", file=sys.stderr)
        return 1

    print("PASS [PT6_P1_CONTRACT] version=6.0.0 typed-network-core=isolated legacy-network-adapters=removed photo-picker=instance-scoped security=shared-query-core debug-pods=Debug-only")
    print("NOTE: simulator, Archive, permission prompts and real-device validation remain with Jax")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
