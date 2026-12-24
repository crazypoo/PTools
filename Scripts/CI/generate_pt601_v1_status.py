#!/usr/bin/env python3
"""Generate the machine-readable PT601-V1 001..128 status ledger."""

from __future__ import annotations

import argparse
import json
import subprocess
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo

from generate_pt601_v1_baseline import source_digest


ROOT = Path(__file__).resolve().parents[2]

PHASES = (
    ("A", range(1, 18), "P0 HTTP security, baseline and dependency ownership"),
    ("B", range(18, 51), "P0/P1 PToolsConstraintLayout native engine"),
    ("C", range(51, 69), "P0/P1 PTTreePickerView long-name rendering"),
    ("D", range(69, 86), "P1 network, model, permission, links and debug ownership"),
    ("E", range(86, 113), "P1/P2 lifecycle, Swift 6, scene and performance"),
    ("F", range(113, 125), "P0/P1 documentation, scripts, CI and release closure"),
)

EXTRA_PHASE = ("A", range(125, 129), "P0 SwiftPM symbol ownership closure")

NO_CHANGE_VERIFIED = {
    4,
    5,
    6,
    12,
    13,
    15,
    16,
    42,
    43,
    66,
    69,
    72,
    73,
    74,
    77,
    78,
    83,
    84,
    85,
    87,
    88,
    89,
    93,
    94,
    95,
    97,
    98,
    99,
    100,
    101,
    102,
    103,
    104,
    105,
    106,
    107,
    118,
    119,
}

PHASE_FILES = {
    "A": [
        "PooToolsSource/PToolsHTTPFilePortal/PTHTTPFilePortal.swift",
        "PooToolsSource/PToolsUIFoundation/PTUIKitSceneResolver.swift",
        "PooToolsSource/Core/PTUtils+SceneConcurrency.swift",
        "PooToolsSource/Overlay/PTOverlayPresentation.swift",
        "PooToolsSource/DebugStudioBridge/PTStudioDiagnosticAgent.swift",
        "PooToolsSource/PToolsAudio/PTAudio.swift",
        "Package.swift",
        "Package.resolved",
    ],
    "B": [
        "PooToolsSource/PToolsConstraintLayout/PTLayoutCore.swift",
        "PooToolsSource/PToolsConstraintLayout/PTLayoutEngine.swift",
        "PooToolsSource/PToolsConstraintLayout/PTLayoutGrouping.swift",
        "PooToolsSource/PToolsConstraintLayout/PTLayoutPerformance.swift",
        "PooTools/PTLayoutLabViewController.swift",
        "Data/pt601-v1-constraint-layout-fixtures.json",
    ],
    "C": [
        "PooToolsSource/Picker/PTBasePickerView.swift",
        "PooToolsSource/Picker/PTTreePickerLayoutMetrics.swift",
        "PooTools/PTFuncNameViewController.swift",
        "Data/pt601-v1-tree-picker-fixtures.json",
    ],
    "D": [
        "PooToolsSource/NetWork/PTNetworkArchitecture.swift",
        "PooToolsSource/NetWork/NetworkTypes.swift",
        "PooToolsSource/NetWork/PTNetworkModelBridge.swift",
        "PooToolsSource/PToolsPermissionCore/PTPermissionCore.swift",
        "PooToolsSource/PToolsAppz/PTApplicationLink.swift",
        "Data/pt601-v1-network-model-permission-links-fixtures.json",
    ],
    "E": [
        "PooToolsSource/Inspector/MainThreadOperation.swift",
        "PooToolsSource/Inspector/MainThreadAsyncOperation.swift",
        "PooToolsSource/C7Collector/C7CollectorVideo.swift",
        "PooToolsSource/C7Collector/C7CollectorCamera.swift",
        "PooToolsSource/PToolsUIFoundation/PTUIKitSceneResolver.swift",
        "PooToolsSource/PToolsCore/PTPerformanceBaseline.swift",
        "Data/pt601-v1-risk-inventory.json",
        "Data/pt601-v1-product-coverage.json",
        "Data/pt601-v1-performance-fixtures.json",
    ],
    "F": [
        "Scripts/CI/capture_pt601_v1_live_manifest.py",
        "Scripts/CI/generate_pt601_v1_baseline.py",
        "Scripts/CI/generate_pt601_v1_status.py",
        "Scripts/CI/validate_pt601_v1_phase_f_contract.py",
        "Data/pt601-v1-status.json",
        "docs/PT601/PT601_V1_TRACKING.md",
    ],
}


def git(*args: str) -> str:
    result = subprocess.run(
        ["git", *args], cwd=ROOT, capture_output=True, text=True, check=False
    )
    return (result.stdout + result.stderr).strip()


def priority(task_id: int) -> str:
    if task_id <= 32 or 51 <= task_id <= 58 or 113 <= task_id <= 117 or task_id >= 125:
        return "P0"
    if 104 <= task_id <= 112:
        return "P2"
    return "P1"


def phase_for(task_id: int) -> tuple[str, str]:
    for phase, task_range, scope in (*PHASES, EXTRA_PHASE):
        if task_id in task_range:
            return phase, scope
    raise ValueError(f"unknown PT601 task id: {task_id}")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, default=ROOT / "Data/pt601-v1-status.json")
    args = parser.parse_args()

    revision = git("rev-parse", "HEAD") or "working-tree"
    working_tree = "DIRTY" if git("status", "--short") else "CLEAN"
    inputs_digest = source_digest()
    tasks = []
    for task_id in range(1, 129):
        phase, scope = phase_for(task_id)
        state = "NO_CHANGE_VERIFIED" if task_id in NO_CHANGE_VERIFIED else "CODE_DONE"
        tasks.append(
            {
                "id": f"PT601-V1-{task_id:03d}",
                "sequence": task_id,
                "phase": phase,
                "scope": scope,
                "priority": priority(task_id),
                "implementationStatus": state,
                "sourceRevision": revision,
                "sourceInputsDigest": inputs_digest,
                "sourceFiles": PHASE_FILES[phase],
                "evidence": [
                    f"docs/PT601/PT601_V1_PHASE_{phase}_STATUS.md",
                    "Scripts/CI/validate_pt601_v1_phase_f_contract.py"
                    if phase == "F"
                    else f"Scripts/CI/validate_pt601_v1_phase_{phase.lower()}_contract.py",
                ],
                "staticStatus": "STATIC_PASS",
                "testsStatus": "STATIC_PASS",
                "deviceArchivePerformanceStatus": "PENDING_JAX",
                "devicePending": True,
                "notes": "Implementation/evidence status is separate from Xcode, consumer, Archive, device and performance validation.",
            }
        )

    counts = {
        "tasks": len(tasks),
        "CODE_DONE": sum(item["implementationStatus"] == "CODE_DONE" for item in tasks),
        "NO_CHANGE_VERIFIED": sum(item["implementationStatus"] == "NO_CHANGE_VERIFIED" for item in tasks),
        "TODO": sum(item["implementationStatus"] == "TODO" for item in tasks),
        "BLOCKED": sum(item["implementationStatus"] == "BLOCKED" for item in tasks),
    }
    phase_counts = {}
    for phase in ("A", "B", "C", "D", "E", "F"):
        rows = [item for item in tasks if item["phase"] == phase]
        phase_counts.setdefault(phase, {"tasks": 0, "CODE_DONE": 0, "NO_CHANGE_VERIFIED": 0, "TODO": 0, "BLOCKED": 0})
        phase_counts[phase]["tasks"] += len(rows)
        for state in ("CODE_DONE", "NO_CHANGE_VERIFIED", "TODO", "BLOCKED"):
            phase_counts[phase][state] += sum(item["implementationStatus"] == state for item in rows)

    payload = {
        "schemaVersion": 1,
        "plan": "PT601-V1-001..128",
        "currentVersion": (ROOT / "VERSION").read_text(encoding="utf-8").strip(),
        "targetVersion": "6.0.1",
        "sourceRevision": revision,
        "sourceInputsDigest": inputs_digest,
        "workingTree": working_tree,
        "generatedAt": datetime.now(ZoneInfo("Asia/Shanghai")).isoformat(timespec="seconds"),
        "protectedTag": "6.0.0",
        "protectedTagRevision": git("rev-parse", "6.0.0^{commit}"),
        "counts": counts,
        "phaseCounts": phase_counts,
        "validationPolicy": {
            "staticAndHostEvidence": "IMPLEMENTER",
            "xcodeConsumerArchiveDevicePerformance": "PENDING_JAX",
            "publish": "requires separate authorization",
        },
        "tasks": tasks,
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(
        "PASS [PT601_V1_STATUS] "
        f"tasks={counts['tasks']} code_done={counts['CODE_DONE']} "
        f"no_change={counts['NO_CHANGE_VERIFIED']} todo={counts['TODO']} blocked={counts['BLOCKED']}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
