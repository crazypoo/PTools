#!/usr/bin/env python3
"""Static Phase C gate for PT602-V1 performance, leak and launch work."""

from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
BASELINE = ROOT / "Data/pt602-v1-baseline.json"
LEDGER = ROOT / "Data/pt602-v1-task-ledger.json"


def fail(message: str) -> None:
    print(f"FAIL [PT602_V1_PHASE_C] {message}")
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
        "PooToolsSource/PToolsDebugRuntime/PTInstruments.swift": [
            "mach_port_deallocate",
            "vm_deallocate",
            "recordSamplerCost",
            "monotonicNanoseconds",
            "startedAtMonotonicNanoseconds",
            "footprintMB",
            "samplingPolicy",
            "generation: UUID",
            "stop(generation expectedGeneration",
        ],
        "PooToolsSource/PToolsDebugMetricsCore/PTDebugRingBuffer.swift": [
            "maxBytes",
            "estimatedBytes",
            "estimatedByteCount",
            "droppedCount",
        ],
        "PooToolsSource/DebugPerformance/PTDebugPerformanceToolKit.swift": [
            "PTInstrumentRecorder.shared.start",
            "latestSamples(for:",
            "didEnterBackgroundNotification",
        ],
        "PooToolsSource/DebugPerformance/PTFPSTool.swift": [
            "lastTime = 0",
            "dp.isPaused = true",
        ],
        "PooToolsSource/DebugPerformance/PTPerformanceChartView.swift": [
            "private func downsample",
            "guard !measurements.isEmpty",
            "max(maxValue, 1)",
        ],
        "PooToolsSource/Debug/PTInstrumentsUI.swift": [
            "downsample(track.samples",
        ],
        "PooToolsSource/DebugPerformance/PTPerformanceLeakDetector.swift": [
            "detectionGeneration",
            "isCurrent(_ generation",
            "guard PTPerformanceLeakDetector.isCurrent(generation)",
            "classification",
            "identityStrength",
        ],
        "PooToolsSource/LaunchTimeProfiler/PTLaunchProfiler.swift": [
            "enum LaunchKind",
            "struct LaunchSpan",
            "fetchProcessStartTime() -> TimeInterval?",
            "processStartKnown",
            '"unknown"',
        ],
        "Tests/PToolsDebugCoreTests/PTDebugCoreTests.swift": [
            "testRingBufferEnforcesEstimatedBytesAndCountsDrops",
        ],
        "Tests/PToolsDebugTests/PTInstrumentLatestSampleTests.swift": [
            "testSessionAddsMonotonicIdentityAndPersistsSamplingPolicy",
            "testTraceTokenRecordsMonotonicSpanAndOnlyOnce",
        ],
    }
    for relative, required in markers.items():
        path = ROOT / relative
        require(path.is_file(), f"missing source {relative}")
        source = path.read_text()
        for marker in required:
            require(marker in source, f"missing marker {marker!r} in {relative}")

    toolkit = (ROOT / "PooToolsSource/DebugPerformance/PTDebugPerformanceToolKit.swift").read_text()
    require("task_threads" not in toolkit, "legacy performance toolkit still owns task_threads")


def check_parser() -> None:
    sources = [
        ROOT / "PooToolsSource/PToolsDebugMetricsCore/PTDebugRingBuffer.swift",
        ROOT / "PooToolsSource/PToolsDebugRuntime/PTInstruments.swift",
        ROOT / "PooToolsSource/DebugPerformance/PTDebugPerformanceToolKit.swift",
        ROOT / "PooToolsSource/DebugPerformance/PTFPSTool.swift",
        ROOT / "PooToolsSource/DebugPerformance/PTPerformanceChartView.swift",
        ROOT / "PooToolsSource/DebugPerformance/PTPerformanceLeakDetector.swift",
        ROOT / "PooToolsSource/Debug/PTInstrumentsUI.swift",
        ROOT / "PooToolsSource/LaunchTimeProfiler/PTLaunchProfiler.swift",
    ]
    result = subprocess.run(
        ["swiftc", "-parse", "-enable-upcoming-feature", "StrictConcurrency", *map(str, sources)],
        cwd=ROOT,
        text=True,
        capture_output=True,
    )
    require(result.returncode == 0, result.stderr.strip() or "Phase C parser failed")


def check_tasks(ledger: dict) -> None:
    tasks = [task for task in ledger["tasks"] if task["phase"] == "C"]
    require(len(tasks) == 18, "Phase C task count is not 18")
    require([task["number"] for task in tasks] == list(range(47, 65)), "Phase C task range is not 047..064")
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

    phase_b = subprocess.run(
        [sys.executable, str(ROOT / "Scripts/CI/validate_pt602_v1_phase_b.py")],
        cwd=ROOT,
        text=True,
        capture_output=True,
    )
    require(phase_b.returncode == 0, phase_b.stdout + phase_b.stderr)
    print("PASS [PT602_V1_PHASE_C] tasks=18/18 scope=pass contracts=pass parser=pass phaseB=pass")
    print("PENDING_JAX [PT602_V1_PHASE_C] XCTest/consumer/Archive/runtime/device evidence")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
