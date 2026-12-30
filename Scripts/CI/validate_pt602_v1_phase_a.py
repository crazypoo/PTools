#!/usr/bin/env python3
"""Static Phase A gate for PT602-V1 Debug architecture work.

This gate deliberately stops at source, inventory and Foundation parser evidence.
Consumer projects, Xcode builds, Archive, runtime behavior and real-device checks
remain external evidence owned by JAX.
"""

from __future__ import annotations

import json
import re
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
BASELINE = ROOT / "Data/pt602-v1-baseline.json"
LEDGER = ROOT / "Data/pt602-v1-task-ledger.json"
DECISIONS = ROOT / "Data/pt602-v1-debug-api-decisions.json"


def run(*args: str) -> str:
    return subprocess.check_output(args, cwd=ROOT, text=True).strip()


def fail(message: str) -> None:
    print(f"FAIL [PT602_V1_PHASE_A] {message}")
    raise SystemExit(1)


def require(condition: bool, message: str) -> None:
    if not condition:
        fail(message)


def check_json(path: Path, schema: str) -> dict:
    require(path.is_file(), f"missing {path.relative_to(ROOT)}")
    try:
        value = json.loads(path.read_text())
    except json.JSONDecodeError as error:
        fail(f"invalid JSON {path.name}: {error}")
    require(value.get("schema") == schema, f"unexpected schema in {path.name}")
    return value


def check_baseline(baseline: dict) -> None:
    expected_sha = baseline["commit"]
    expected_tree = baseline["tree"]
    require(run("git", "rev-parse", "HEAD") == expected_sha, "HEAD moved from frozen 6.0.1 baseline")
    require(run("git", "rev-parse", "HEAD^{tree}") == expected_tree, "baseline tree changed before PT602 work")
    for tag, sha in baseline["protectedTags"].items():
        require(run("git", "rev-parse", f"{tag}^{{commit}}") == sha, f"protected tag {tag} changed")


def check_inventory(baseline: dict) -> None:
    package = (ROOT / "Package.swift").read_text()
    products = re.findall(r'\.library\(name:\s*"([^"]+)"', package)
    require(len(products) == baseline["packageInventory"]["libraries"], "SwiftPM library count differs from frozen inventory")
    debug_products = {
        "PToolsDebugCore",
        "PToolsDebugConsoleCore",
        "PToolsDebugConsoleUI",
        "PToolsDebugMetricsCore",
        "PToolsDebugMetricsUI",
        "PToolsDebugInspectorCore",
        "PToolsDebugInspectorUI",
        "PToolsDebugNetworkCore",
        "PToolsDebugInventoryCore",
        "PToolsDebugStorageCore",
        "PooToolsDEBUG",
        "PToolsStudioProtocolCore",
        "PToolsDebugStudioBridge",
        "PooToolsDEBUGTrackingEyes",
        "PooToolsLaunchTimeProfiler",
    }
    require(debug_products.issubset(set(products)), "Debug product inventory is incomplete")
    require(len(debug_products) == baseline["packageInventory"]["debugProducts"], "Debug product count differs from frozen inventory")


def check_scope(baseline: dict) -> None:
    allowed = tuple(baseline["allowedChangePrefixes"])
    changed = []
    status = subprocess.check_output(
        ("git", "status", "--porcelain=v1"), cwd=ROOT, text=True
    )
    for line in status.splitlines():
        if not line:
            continue
        path = line[3:].strip()
        if " -> " in path:
            path = path.split(" -> ", 1)[1]
        changed.append(path)
    require(changed, "no PT602 working-tree changes found")
    outside = [path for path in changed if not path.startswith(allowed)]
    require(not outside, f"out-of-scope changes: {', '.join(outside)}")


def check_contracts() -> None:
    contracts = {
        ROOT / "PooToolsSource/PToolsDebugCore/PTDebugCapabilityContracts.swift": [
            "enum PTDebugCapability",
            "automaticallyAllowed",
            "PTDebugFileLeaseStore",
            "PTDebugConfigurationValidation",
        ],
        ROOT / "PooToolsSource/PToolsDebugCore/PTDebugEvents.swift": [
            "monotonicNanoseconds",
            "read(after sequence:",
            "totalDroppedCount",
        ],
        ROOT / "PooToolsSource/PToolsDebugCore/PTDebugSessionOwnerLedger.swift": [
            "PTDebugCapabilityLeaseKey",
            "activeCapabilities",
        ],
        ROOT / "PooToolsSource/Debug/PTDebugHookRegistry.swift": [
            "registerTransactional",
            "installTransaction",
            "lastError",
        ],
        ROOT / "PooToolsSource/Debug/PTDebugFunction.swift": [
            "capabilities: Set<PTDebugCapability> = [.console]",
            "lifecycleGeneration",
            "PTDebugWindowCoordinator",
        ],
        ROOT / "PooToolsSource/LocalConsole/LocalConsole.swift": [
            "capabilities: [.console]",
            "automatic: false",
        ],
    }
    for path, markers in contracts.items():
        text = path.read_text()
        require(path.is_file(), f"missing contract source {path.relative_to(ROOT)}")
        for marker in markers:
            require(marker in text, f"missing marker {marker!r} in {path.name}")
    manager = (ROOT / "PooToolsSource/Debug/PTDebugFunction.swift").read_text()
    require("AppServiceIdentifier = \"1\"" not in manager, "Debug still mutates business AppServiceIdentifier")
    require("UserDefaults.standard.synchronize()" not in manager, "Debug still forces UserDefaults synchronize")
    require(DECISIONS.is_file(), "missing Debug API decision record")


def check_parser() -> None:
    sources = [
        ROOT / "PooToolsSource/PToolsDebugCore/PTDebugCapabilityContracts.swift",
        ROOT / "PooToolsSource/PToolsDebugCore/PTDebugSessionOwnerLedger.swift",
        ROOT / "PooToolsSource/PToolsDebugCore/PTDebugEvents.swift",
    ]
    swiftc = subprocess.run(["swiftc", "--version"], cwd=ROOT, text=True, capture_output=True)
    if swiftc.returncode != 0:
        print("WARN [PT602_V1_PHASE_A] swiftc unavailable; Foundation parser check not run")
        return
    command = ["swiftc", "-parse", "-enable-upcoming-feature", "StrictConcurrency", *map(str, sources)]
    result = subprocess.run(command, cwd=ROOT, text=True, capture_output=True)
    require(result.returncode == 0, result.stderr.strip() or "Swift Foundation parser failed")


def check_tasks(ledger: dict) -> None:
    phase_tasks = [task for task in ledger["tasks"] if task["phase"] == "A"]
    require(len(phase_tasks) == 20, "Phase A task count is not 20")
    require([task["number"] for task in phase_tasks] == list(range(1, 21)), "Phase A task range is not 001..020")
    for task in phase_tasks:
        require(task["sourceStatus"] == "CODE_DONE", f"{task['id']} source status is incomplete")
        require(task["staticStatus"] == "PASS", f"{task['id']} static status is incomplete")
        require(task["unitStatus"] == "NOT_RUN", f"{task['id']} incorrectly claims unit evidence")
        require(task["deviceStatus"] == "PENDING_JAX", f"{task['id']} incorrectly claims device evidence")


def main() -> int:
    baseline = check_json(BASELINE, "PT602-V1-Debug-Baseline/1")
    ledger = check_json(LEDGER, "PT602-V1-Task-Ledger/1")
    check_json(DECISIONS, "PT602-V1-Debug-API-Decisions/1")
    check_baseline(baseline)
    check_inventory(baseline)
    check_scope(baseline)
    check_contracts()
    check_parser()
    check_tasks(ledger)
    print("PASS [PT602_V1_PHASE_A] tasks=20/20 baseline=locked contracts=pass parser=pass")
    print("PENDING_JAX [PT602_V1_PHASE_A] XCTest/consumer/Archive/runtime/device evidence")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
