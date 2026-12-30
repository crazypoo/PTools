#!/usr/bin/env python3
"""Static Phase E gate for the Debug dashboard and 6.0.2 handoff."""

from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
BASELINE = ROOT / "Data/pt602-v1-baseline.json"
LEDGER = ROOT / "Data/pt602-v1-task-ledger.json"


def fail(message: str) -> None:
    print(f"FAIL [PT602_V1_PHASE_E] {message}")
    raise SystemExit(1)


def require(condition: bool, message: str) -> None:
    if not condition:
        fail(message)


def run(*args: str) -> str:
    return subprocess.check_output(args, cwd=ROOT, text=True).strip()


def read_json(path: Path, schema: str) -> dict:
    require(path.is_file(), f"missing {path.relative_to(ROOT)}")
    try:
        value = json.loads(path.read_text())
    except json.JSONDecodeError as error:
        fail(f"invalid JSON {path.name}: {error}")
    require(value.get("schema") == schema, f"unexpected schema in {path.name}")
    return value


def check_scope(baseline: dict) -> None:
    allowed = tuple(baseline["allowedChangePrefixes"])
    status = subprocess.check_output(("git", "status", "--porcelain=v1"), cwd=ROOT, text=True)
    changed: list[str] = []
    for line in status.splitlines():
        if not line:
            continue
        path = line[3:].strip()
        if " -> " in path:
            path = path.split(" -> ", 1)[1]
        changed.append(path)
    outside = [path for path in changed if not path.startswith(allowed)]
    require(not outside, f"out-of-scope changes: {', '.join(outside)}")


def check_markers() -> None:
    markers = {
        "PooToolsSource/PToolsDebugCore/PTDebugDashboardModels.swift": [
            "PTDebugCapabilityRegistry",
            "PTDebugDashboardSnapshot",
            "static func make(lifecycle:",
            "hasTimelineGap",
        ],
        "PooToolsSource/PToolsDebugCore/PTDebugDiagnosticPackage.swift": [
            "PTDebugDiagnosticPackageSelection",
            "PTDebugDiagnosticPackageWriter",
            "unredactedSection",
            "PTools.DebugDiagnosticPackage/1",
        ],
        "PooToolsSource/PToolsDebugCore/PTDebugEnvironmentSettings.swift": [
            "PTDebugEnvironmentSettingsStore",
            "stale UI row",
            "func rollback",
        ],
        "PooToolsSource/PToolsDebugCore/PTDebugPlatformDiagnostics.swift": [
            "PTDebugPlatformDiagnosticsSnapshot",
            "Read-only platform diagnostics",
        ],
        "PooToolsSource/Debug/PTDebugDashboardView.swift": [
            "PTDebugDashboardView",
            "PTDebugDashboardViewController",
            "ptools.debug.dashboard",
        ],
        "PooToolsSource/Debug/PTPlatformDiagnosticsViewController.swift": [
            "PTDebugPlatformDiagnosticsSnapshot",
            "titleKey.localized()",
        ],
        "PooToolsSource/Debug/PTDebugShareManager.swift": [
            "final file boundary",
            "prefix(2_000_000)",
        ],
        "PooToolsSource/LocalConsole/LocalConsole.swift": [
            "Debug Dashboard",
            "PTDebugDashboardViewController",
        ],
        "Tests/PToolsDebugCoreTests/PTDebugCoreTests.swift": [
            "testDashboardSnapshotBuildsDeterministicModuleAndTimelineProjection",
            "testEnvironmentSettingsRollbackUsesAnOptimisticFence",
            "testDiagnosticPackageWriterRequiresRedactedBoundedOwnedFiles",
        ],
        "docs/debug/PT602_V1_RELEASE_HANDOFF.md": [
            "PT602-V1-001～100",
            "本 handoff 不自动创建 tag",
        ],
    }
    for relative, required in markers.items():
        path = ROOT / relative
        require(path.is_file(), f"missing source {relative}")
        source = path.read_text()
        for marker in required:
            require(marker in source, f"missing marker {marker!r} in {relative}")


def check_parser() -> None:
    sources = [
        ROOT / "PooToolsSource/PToolsDebugCore/PTDebugDashboardModels.swift",
        ROOT / "PooToolsSource/PToolsDebugCore/PTDebugDiagnosticPackage.swift",
        ROOT / "PooToolsSource/PToolsDebugCore/PTDebugEnvironmentSettings.swift",
        ROOT / "PooToolsSource/PToolsDebugCore/PTDebugPlatformDiagnostics.swift",
        ROOT / "PooToolsSource/Debug/PTDebugDashboardView.swift",
        ROOT / "PooToolsSource/Debug/PTPlatformDiagnosticsViewController.swift",
        ROOT / "PooToolsSource/Debug/PTDebugShareManager.swift",
        ROOT / "PooToolsSource/LocalConsole/LocalConsole.swift",
        ROOT / "Tests/PToolsDebugCoreTests/PTDebugCoreTests.swift",
    ]
    result = subprocess.run(
        ["swiftc", "-parse", "-enable-upcoming-feature", "StrictConcurrency", *map(str, sources)],
        cwd=ROOT,
        text=True,
        capture_output=True,
    )
    require(result.returncode == 0, result.stderr.strip() or "Phase E parser failed")


def check_tasks(ledger: dict) -> None:
    tasks = [task for task in ledger["tasks"] if task["phase"] == "E"]
    require(len(tasks) == 14, "Phase E task count is not 14")
    require([task["number"] for task in tasks] == list(range(87, 101)), "Phase E task range is not 087..100")
    for task in tasks:
        require(task["sourceStatus"] == "CODE_DONE", f"{task['id']} source status is incomplete")
        require(task["staticStatus"] == "PASS", f"{task['id']} static status is incomplete")
        require(task["unitStatus"] == "NOT_RUN", f"{task['id']} incorrectly claims unit evidence")
        require(task["deviceStatus"] == "PENDING_JAX", f"{task['id']} incorrectly claims device evidence")
        require(task["sourceEvidence"], f"{task['id']} has no source evidence")
        require(task["testEvidence"], f"{task['id']} has no test evidence")


def check_release(baseline: dict) -> None:
    require((ROOT / "VERSION").read_text().strip() == "6.0.2", "VERSION is not 6.0.2")
    require(run("git", "rev-parse", "refs/tags/6.0.1^{}") == baseline["protectedTags"]["6.0.1"],
            "protected 6.0.1 tag moved")
    package = (ROOT / "Package.swift").read_text()
    require('name: "PToolsDebugCore"' in package, "Debug Core target missing")
    require('path: "PooToolsSource/PToolsDebugCore"' in package, "Debug Core path missing")


def main() -> int:
    baseline = read_json(BASELINE, "PT602-V1-Debug-Baseline/1")
    ledger = read_json(LEDGER, "PT602-V1-Task-Ledger/1")
    require(run("git", "rev-parse", "HEAD") == baseline["commit"], "baseline commit changed")
    require(run("git", "rev-parse", "HEAD^{tree}") == baseline["tree"], "baseline tree changed")
    check_scope(baseline)
    check_markers()
    check_parser()
    check_tasks(ledger)
    check_release(baseline)

    phase_d = subprocess.run(
        [sys.executable, str(ROOT / "Scripts/CI/validate_pt602_v1_phase_d.py")],
        cwd=ROOT,
        text=True,
        capture_output=True,
    )
    require(phase_d.returncode == 0, phase_d.stdout + phase_d.stderr)
    print("PASS [PT602_V1_PHASE_E] tasks=14/14 scope=pass contracts=pass parser=pass phaseD=pass")
    print("PENDING_JAX [PT602_V1_PHASE_E] XCTest/consumer/Archive/runtime/device/performance evidence")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
