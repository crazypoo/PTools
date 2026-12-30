#!/usr/bin/env python3
"""Validate the PT602 V5 Debug closure ledger and source contracts.

This gate is deliberately source/static only. SwiftPM/Xcode consumer builds,
Archive, runtime, device and performance evidence remain PENDING_JAX.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path

from validate_pt602_v3_phase import debug_catalog_errors


ROOT = Path(__file__).resolve().parents[2]
LEDGER = ROOT / "Data/pt602-v5-task-ledger.json"
V4_LEDGER = ROOT / "Data/pt602-v4-task-ledger.json"
BASELINE_COMMIT = "7ab088a49d7cb92186266a5241202f49164c12ea"
BASELINE_TREE = "bf4e094bdb2457b9dbe5c5a76418cb58ab37246a"


def fail(message: str) -> int:
    print(f"FAIL [PT602_V5_LEDGER] {message}")
    return 1


def source_without_comments(relative: str) -> str:
    path = ROOT / relative
    lines = []
    for line in path.read_text(encoding="utf-8").splitlines():
        if line.lstrip().startswith("//"):
            continue
        lines.append(line)
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--ledger", default=str(LEDGER))
    parser.add_argument("--require-complete", action="store_true")
    args = parser.parse_args()

    try:
        ledger = json.loads(Path(args.ledger).read_text(encoding="utf-8"))
        v4 = json.loads(V4_LEDGER.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        return fail(f"ledger unreadable: {error}")

    errors: list[str] = []
    if ledger.get("schema") != "PT602-V5-Debug-Final-Task-Ledger/1":
        errors.append("unexpected V5 ledger schema")
    if ledger.get("plan") != "PT602-V5-001..007" or ledger.get("version") != "6.0.2":
        errors.append("V5 ledger has the wrong plan or version")
    if ledger.get("baseline", {}).get("commit") != BASELINE_COMMIT or \
            ledger.get("baseline", {}).get("tree") != BASELINE_TREE:
        errors.append("V5 baseline must remain the frozen V4 candidate commit/tree")

    tasks = ledger.get("tasks")
    expected_ids = [f"PT602-V5-{index:03d}" for index in range(1, 8)]
    if not isinstance(tasks, list) or [task.get("id") for task in tasks] != expected_ids:
        errors.append("task ids are not exactly PT602-V5-001..007")
        tasks = tasks if isinstance(tasks, list) else []

    if sum(task.get("priority") == "P0" for task in tasks) != 6 or \
            sum(task.get("priority") == "P1" for task in tasks) != 1:
        errors.append("task priorities must be exactly P0=6 and P1=1")
    if [task.get("phase") for task in tasks] != ["A", "A", "B", "B", "B", "C", "C"]:
        errors.append("task phases must be A,A,B,B,B,C,C")

    allowed_code = {"DONE", "NO_CHANGE_VERIFIED", "IN_PROGRESS", "BLOCKED"}
    allowed_static = {"PASS", "FAIL", "BLOCKED_ENV"}
    allowed_unit = {"PASS", "FAIL", "NOT_RUN"}
    allowed_external = {"PENDING_JAX", "PASS", "FAIL"}
    for task in tasks:
        task_id = task.get("id", "<unknown>")
        if task.get("codeStatus") not in allowed_code:
            errors.append(f"{task_id}: invalid codeStatus")
        if task.get("staticStatus") not in allowed_static:
            errors.append(f"{task_id}: invalid staticStatus")
        if task.get("unitStatus") not in allowed_unit:
            errors.append(f"{task_id}: invalid unitStatus")
        for key in ("consumerStatus", "archiveStatus", "runtimeStatus", "deviceStatus", "performanceStatus"):
            if task.get(key) not in allowed_external:
                errors.append(f"{task_id}: invalid {key}")
        if task.get("codeStatus") == "DONE" and task.get("staticStatus") != "PASS":
            errors.append(f"{task_id}: DONE requires static PASS")
        if args.require_complete and task.get("codeStatus") not in {"DONE", "NO_CHANGE_VERIFIED"}:
            errors.append(f"{task_id}: code is not complete")
        evidence = task.get("evidencePaths")
        if not isinstance(evidence, list) or not evidence:
            errors.append(f"{task_id}: missing evidence paths")
        else:
            for relative in evidence:
                path = ROOT / relative
                if not isinstance(relative, str) or not path.exists():
                    errors.append(f"{task_id}: missing evidence path {relative}")

    if v4.get("schema") != "PT602-V4-Debug-Minimal-Task-Ledger/1":
        errors.append("V4 closure ledger schema changed")
    v4_tasks = v4.get("tasks", [])
    expected_v4_ids = [f"PT602-V4-{index:03d}" for index in range(1, 9)]
    if [task.get("id") for task in v4_tasks] != expected_v4_ids:
        errors.append("V4 closure must contain exactly PT602-V4-001..008")
    if any(task.get("codeStatus") not in {"DONE", "NO_CHANGE_VERIFIED"} or
           task.get("staticStatus") != "PASS" for task in v4_tasks):
        errors.append("V4 closure contains incomplete code/static rows")

    contracts = {
        "PT602-V5-001": [
            ("PooToolsSource/DebugNetwork/PTCustomHTTPProtocol.swift", "admittedGeneration"),
            ("PooToolsSource/DebugNetwork/PTCustomHTTPProtocol.swift", "URLSessionConfiguration.default"),
            ("PooToolsSource/DebugNetwork/PTCustomHTTPProtocol.swift", "httpBodyStream"),
        ],
        "PT602-V5-002": [
            ("PooToolsSource/DebugNetwork/PTNetworkCaptureStore.swift", "insertIfCurrent"),
            ("PooToolsSource/DebugNetwork/PTNetworkCaptureStore.swift", "captureGeneration"),
            ("PooToolsSource/DebugNetwork/PTNetworkCaptureStore.swift", "return insert(record)"),
        ],
        "PT602-V5-003": [
            ("PooToolsSource/PToolsDebugCore/PTDebugEnvironmentSettings.swift", "beforePolicy"),
            ("PooToolsSource/PToolsDebugCore/PTDebugEnvironmentSettings.swift", "synchronize(_ settings"),
            ("PooToolsSource/DebugNetwork/PTNetworkCaptureStore.swift", "revision: UInt64"),
        ],
        "PT602-V5-004": [
            ("PooToolsSource/Debug/PTDebugLogFileWriter.swift", "budgetRevision"),
            ("PooToolsSource/Debug/PTDebugLogFileWriter.swift", "currentFileLimit"),
            ("PooToolsSource/Debug/PTDebugLogFileWriter.swift", "trimRotations"),
        ],
        "PT602-V5-005": [
            ("PooToolsSource/PToolsDebugCore/PTDebugDiagnosticPackage.swift", "PTDebugDiagnosticPackageArtifact"),
            ("PooToolsSource/PToolsDebugCore/PTDebugDiagnosticPackage.swift", "missingMetadata"),
            ("PooToolsSource/Debug/PTDebugShareManager.swift", "shareDiagnosticPackage(_ artifact"),
            ("PooToolsSource/Debug/PTDebugDashboardView.swift", "exportableEventKind"),
        ],
        "PT602-V5-006": [
            ("PooToolsSource/PToolsDebugCore/PTDebugEvents.swift", "public let epoch"),
            ("PooToolsSource/Debug/PTDebugDashboardView.swift", "liveUpdateGeneration"),
            ("PooToolsSource/Debug/PTDebugDashboardView.swift", "catchUpPagesRemaining"),
            ("PooToolsSource/PToolsLocalization/Resources/Localizable.xcstrings", "debug.common.cancel"),
        ],
        "PT602-V5-007": [
            ("Data/pt602-v5-task-ledger.json", "PT602-V5-001..007"),
            ("Scripts/CI/validate_pt602_v5_phase.py", "PT602_V5_LEDGER"),
            ("README.md", "PT602-V5-001～007"),
            (".github/workflows/pt602-v5-safety.yml", "validate_pt602_v5_phase.py"),
        ],
    }
    for task_id, markers in contracts.items():
        for relative, marker in markers:
            try:
                text = source_without_comments(relative)
            except OSError as error:
                errors.append(f"{task_id}: cannot read {relative}: {error}")
                continue
            if marker not in text:
                errors.append(f"{task_id}: missing non-comment contract marker {marker!r} in {relative}")

    if "authorizedDiagnosticPackage" in source_without_comments("PooToolsSource/Debug/PTDebugShareManager.swift"):
        errors.append("arbitrary authorizedDiagnosticPackage path remains")
    if "_ = remove(id: inserted.id)" in source_without_comments("PooToolsSource/DebugNetwork/PTNetworkCaptureStore.swift"):
        errors.append("generation commit still uses compensating removal")

    errors.extend(debug_catalog_errors())
    closure = ledger.get("v4Closure")
    if not isinstance(closure, list) or [item.get("id") for item in closure] != expected_v4_ids:
        errors.append("V4 closure cross-reference must contain exactly PT602-V4-001..008")

    if errors:
        return fail("; ".join(errors))

    done = sum(task.get("codeStatus") in {"DONE", "NO_CHANGE_VERIFIED"} for task in tasks)
    pending = sum(any(task.get(key) == "PENDING_JAX" for key in (
        "consumerStatus", "archiveStatus", "runtimeStatus", "deviceStatus", "performanceStatus"
    )) for task in tasks)
    print(f"PASS [PT602_V5_LEDGER] tasks=7 code={done}/7 static=pass v4_closure=8 pending_external_rows={pending}")
    if pending:
        print("PENDING_JAX [PT602_V5_LEDGER] consumer/Archive/runtime/device/performance evidence")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
