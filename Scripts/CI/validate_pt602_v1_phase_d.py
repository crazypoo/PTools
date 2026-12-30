#!/usr/bin/env python3
"""Static Phase D gate for Inspector, Studio and debug interaction work."""

from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
BASELINE = ROOT / "Data/pt602-v1-baseline.json"
LEDGER = ROOT / "Data/pt602-v1-task-ledger.json"


def fail(message: str) -> None:
    print(f"FAIL [PT602_V1_PHASE_D] {message}")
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
        "PooToolsSource/PToolsDebugInspectorCore/PTDebugInspectorSnapshotModels.swift": [
            "PTDebugInspectorSnapshotChunk",
            "diagnosticTags",
            "func chunked(maxNodesPerChunk",
        ],
        "PooToolsSource/Inspector/IconKit.swift": [
            "presenting Scene",
            "screen.scale ?? 1",
        ],
        "PooToolsSource/PToolsDebugInspectorRuntime/PTDebugInspectorRuntime.swift": [
            "mutationHistory",
            "undoLastMutation",
            "snapshotLatestChunks",
            "generation == snapshotGeneration",
            "replaceSnapshotMembership",
        ],
        "PooToolsSource/DebugStudioBridge/PTStudioBridge.swift": [
            "requiresResync",
            "generation expectedGeneration",
            "acceptedSequence == batch[batch.count - 1].sequence",
            "requestResync(clearPending",
            "enqueueSessionReset",
        ],
        "PooToolsSource/PToolsStudioProtocolCore/PTStudioDiagnosticProtocol.swift": [
            "sceneIdentifier: String?",
            "snapshotRevision: UInt64?",
        ],
        "PooToolsSource/DebugStudioBridge/PTStudioDiagnosticAgent.swift": [
            "Scene scope mismatch",
            "undoLastMutation",
        ],
        "PooToolsSource/DebugStudioBridge/PTStudioBonjourDiscovery.swift": [
            "suspendForBackground",
            "revokePairing",
            "didEnterBackgroundNotification",
        ],
        "PooToolsSource/DEBUGLocation/CLLocationManager+PTDebugEx.swift": [
            "swizzledStopLocation",
            "PTDebugLocationManagerSession",
        ],
        "PooToolsSource/Debug/PTDebugFunction.swift": [
            "hasMockLocationCoordinate",
        ],
        "PooToolsSource/DebugColor/PTColorPickPlugin.swift": [
            "maximumPixels",
            "maximumBytes",
            "windowLevel < .alert + 200",
        ],
        "PooToolsSource/DebugRuler/PTViewRulerPlugin.swift": [
            "enum Unit",
            "screenScale",
            "unitName",
        ],
        "PooToolsSource/DevMask/SpringMotionView-iOS.swift": [
            "override convenience init()",
            "motionTimeStep",
            "didEnterBackgroundNotification",
        ],
        "PooToolsSource/TouchInspector/TouchInspectorWindow.swift": [
            "removeAllAnimations",
            "removeFromSuperview",
        ],
        "PooToolsSource/WhereIsMyEye/PTEyeTrackingManager.swift": [
            "AVCaptureDevice.authorizationStatus",
            "originalIdleTimerDisabled",
            "applicationWillResignActive",
        ],
        "PooToolsSource/WhereIsMyEye/PTEyeTrackingSessionManager.swift": [
            "acceptsCallbacks",
            "generation &+= 1",
        ],
        "PooToolsSource/DebugLibs/PTLoadedImageTypes.swift": [
            "maximumObjectiveCClasses",
        ],
        "PooToolsSource/DebugLibs/PTLoadedLibraryInspector.swift": [
            "isInspectablePath",
            "let roots = [",
        ],
        "PooToolsSource/DebugLibs/PTLoadedLibrariesViewModel.swift": [
            "func classPage(for id",
        ],
        "Tests/PToolsDebugInspectorCoreTests/PTDebugInspectorCoreTests.swift": [
            "testSnapshotChunksKeepRevisionScopeAndBoundNodeCount",
            "testConstraintDiagnosticsAreDescriptiveAndReadOnly",
        ],
        "Tests/PToolsDebugStudioBridgeTests/PTStudioBridgeTests.swift": [
            "testDiagnosticProtocolCarriesOptionalSceneFence",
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
        ROOT / "PooToolsSource/PToolsDebugInspectorCore/PTDebugInspectorSnapshotModels.swift",
        ROOT / "PooToolsSource/Inspector/IconKit.swift",
        ROOT / "PooToolsSource/PToolsDebugInspectorRuntime/PTDebugInspectorRuntime.swift",
        ROOT / "PooToolsSource/PToolsStudioProtocolCore/PTStudioDiagnosticProtocol.swift",
        ROOT / "PooToolsSource/PToolsStudioProtocolCore/PTStudioDiagnosticPrivacy.swift",
        ROOT / "PooToolsSource/DebugStudioBridge/PTStudioBridge.swift",
        ROOT / "PooToolsSource/DebugStudioBridge/PTStudioDiagnosticAgent.swift",
        ROOT / "PooToolsSource/DebugStudioBridge/PTStudioBonjourDiscovery.swift",
        ROOT / "PooToolsSource/DEBUGLocation/CLLocationManager+PTDebugEx.swift",
        ROOT / "PooToolsSource/DEBUGLocation/PTDebugLocationKit.swift",
        ROOT / "PooToolsSource/Debug/PTDebugFunction.swift",
        ROOT / "PooToolsSource/DebugColor/PTColorPickPlugin.swift",
        ROOT / "PooToolsSource/DebugRuler/PTViewRulerPlugin.swift",
        ROOT / "PooToolsSource/DevMask/SpringMotionView-iOS.swift",
        ROOT / "PooToolsSource/DevMask/PTDevMaskView.swift",
        ROOT / "PooToolsSource/TouchInspector/TouchInspectorWindow.swift",
        ROOT / "PooToolsSource/TouchInspector/TouchOverlayView.swift",
        ROOT / "PooToolsSource/WhereIsMyEye/PTEyeTrackingManager.swift",
        ROOT / "PooToolsSource/WhereIsMyEye/PTEyeTrackingSessionManager.swift",
        ROOT / "PooToolsSource/WhereIsMyEye/PTEyeTrackingDataManager.swift",
        ROOT / "PooToolsSource/DebugLibs/PTLoadedImageTypes.swift",
        ROOT / "PooToolsSource/DebugLibs/PTLoadedLibrariesViewModel.swift",
        ROOT / "PooToolsSource/DebugLibs/PTLoadedLibraryInspector.swift",
        ROOT / "PooToolsSource/DebugLibs/PTObjCRuntimeImageInspector.swift",
    ]
    result = subprocess.run(
        ["swiftc", "-parse", "-enable-upcoming-feature", "StrictConcurrency", *map(str, sources)],
        cwd=ROOT,
        text=True,
        capture_output=True,
    )
    require(result.returncode == 0, result.stderr.strip() or "Phase D parser failed")


def check_tasks(ledger: dict) -> None:
    tasks = [task for task in ledger["tasks"] if task["phase"] == "D"]
    require(len(tasks) == 22, "Phase D task count is not 22")
    require([task["number"] for task in tasks] == list(range(65, 87)), "Phase D task range is not 065..086")
    for task in tasks:
        require(task["sourceStatus"] == "CODE_DONE", f"{task['id']} source status is incomplete")
        require(task["staticStatus"] == "PASS", f"{task['id']} static status is incomplete")
        require(task["unitStatus"] == "NOT_RUN", f"{task['id']} incorrectly claims unit evidence")
        require(task["deviceStatus"] == "PENDING_JAX", f"{task['id']} incorrectly claims device evidence")
        require(task["sourceEvidence"], f"{task['id']} has no source evidence")
        require(task["testEvidence"], f"{task['id']} has no test evidence")


def main() -> int:
    baseline = read_json(BASELINE, "PT602-V1-Debug-Baseline/1")
    ledger = read_json(LEDGER, "PT602-V1-Task-Ledger/1")
    require(run("git", "rev-parse", "HEAD") == baseline["commit"], "baseline commit changed")
    require(run("git", "rev-parse", "HEAD^{tree}") == baseline["tree"], "baseline tree changed")
    check_scope(baseline)
    check_markers()
    check_parser()
    check_tasks(ledger)

    phase_c = subprocess.run(
        [sys.executable, str(ROOT / "Scripts/CI/validate_pt602_v1_phase_c.py")],
        cwd=ROOT,
        text=True,
        capture_output=True,
    )
    require(phase_c.returncode == 0, phase_c.stdout + phase_c.stderr)
    print("PASS [PT602_V1_PHASE_D] tasks=22/22 scope=pass contracts=pass parser=pass phaseC=pass")
    print("PENDING_JAX [PT602_V1_PHASE_D] XCTest/consumer/Archive/runtime/device evidence")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
