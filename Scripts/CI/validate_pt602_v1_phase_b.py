#!/usr/bin/env python3
"""Static Phase B gate for PT602-V1 Console/Network/Crash/Storage work."""

from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
BASELINE = ROOT / "Data/pt602-v1-baseline.json"
LEDGER = ROOT / "Data/pt602-v1-task-ledger.json"


def fail(message: str) -> None:
    print(f"FAIL [PT602_V1_PHASE_B] {message}")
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
        "PooToolsSource/Debug/PTDebugLogFileWriter.swift": [
            "class PTDebugLogFileWriter",
            "maximumRetainedBytes",
            "class PTDebugOutputMirror",
        ],
        "PooToolsSource/Debug/StdoutCapture.swift": [
            "readQueue",
            "dup2(descriptor",
            "outputMirror.write",
            "PTDebugLogFileWriter.shared",
        ],
        "PooToolsSource/Debug/StderrCapture.swift": [
            "readQueue",
            "outputMirror.write",
            "dup2(descriptor",
        ],
        "PooToolsSource/LocalConsole/LocalConsole.swift": [
            "memoryLogGeneration",
            "memoryLogCursor",
            "maxBytes",
            "clearSharedMemoryLogs",
            "PTDebugShareManager.redactedText",
        ],
        "PooToolsSource/DebugNetwork/PTCustomHTTPProtocol.swift": [
            "captureID",
            "captureState != .finalized",
            "X-PTStudio-Internal",
        ],
        "PooToolsSource/DebugNetwork/PTNetworkCaptureModels.swift": [
            "PTNetworkCaptureOwnedFileRegistry",
            "safeAbsoluteLimit",
            "register(fileURL)",
        ],
        "PooToolsSource/DebugNetwork/PTNetworkCaptureStore.swift": [
            "ownedFilesByRecordID",
            "currentDroppedRecordCount",
            "guard let candidateID = order.first",
            "resyncRequired",
        ],
        "PooToolsSource/DebugNetwork/PTNetworkRedactor.swift": [
            "redactedBinaryMarker",
            "guard let mimeType else { return Self.redactedBinaryMarker }",
            "safe export value",
        ],
        "PooToolsSource/DebugCrash/PTCrashManager.swift": [
            "appendBestEffortJournal",
            "maximumBytes",
            "writeAtomically",
            "PTools/DebugCrash",
        ],
        "PooToolsSource/DebugCrash/PTCrashHandler.swift": [
            "appendBestEffortJournal",
            "Persist a Foundation-only journal",
        ],
        "PooToolsSource/DebugCrash/PTCallStackParser.swift": [
            "fallback(for:",
            "Unresolved symbol",
        ],
        "PooToolsSource/DebugUserDefault/PTUserDefaultKeysAndValues.swift": [
            "Browsing must be read-only",
        ],
        "PooToolsSource/DebugFile/PTFileBrowser.swift": [
            "validatedURL",
            "childURL",
            "isSymbolicLinkKey",
        ],
        "PooToolsSource/Debug/PTDebugShareManager.swift": [
            "redactedText",
            "completionWithItemsHandler",
            "PTools/DebugShare",
        ],
        "Tests/PToolsDebugNetworkCoreTests/PTDebugNetworkCoreTests.swift": [
            "testPrivacyRedactionFailsClosedForUnknownBodyAndFilePath",
            "testPendingRecordsParticipateInStoreBudget",
            "testStoreDoesNotDeleteUnclaimedExternalBodyFile",
        ],
    }
    for relative, required in markers.items():
        path = ROOT / relative
        require(path.is_file(), f"missing source {relative}")
        source = path.read_text()
        for marker in required:
            require(marker in source, f"missing marker {marker!r} in {relative}")

    stdout = (ROOT / "PooToolsSource/Debug/StdoutCapture.swift").read_text()
    require("identifierForVendor" not in stdout, "stdout capture still writes IDFV")
    defaults = (ROOT / "PooToolsSource/DebugUserDefault/PTUserDefaultKeysAndValues.swift").read_text()
    require("removeObject" not in defaults, "defaults enumeration still mutates UserDefaults")
    view = (ROOT / "PooToolsSource/DebugUserDefault/PTUserDefultsViewController.swift").read_text()
    require("removePersistentDomain" not in view, "defaults UI still deletes the entire persistent domain")


def check_parser() -> None:
    sources = [
        ROOT / "PooToolsSource/PToolsDebugCore/PTDebugCapabilityContracts.swift",
        ROOT / "PooToolsSource/PToolsDebugCore/PTDebugSessionOwnerLedger.swift",
        ROOT / "PooToolsSource/PToolsDebugCore/PTDebugEvents.swift",
        ROOT / "PooToolsSource/DebugNetwork/PTNetworkCaptureModels.swift",
        ROOT / "PooToolsSource/DebugNetwork/PTNetworkCaptureStore.swift",
        ROOT / "PooToolsSource/DebugNetwork/PTNetworkRedactor.swift",
        ROOT / "PooToolsSource/Debug/PTDebugLogFileWriter.swift",
    ]
    result = subprocess.run(
        ["swiftc", "-parse", "-enable-upcoming-feature", "StrictConcurrency", *map(str, sources)],
        cwd=ROOT,
        text=True,
        capture_output=True,
    )
    require(result.returncode == 0, result.stderr.strip() or "Foundation parser failed")


def check_tasks(ledger: dict) -> None:
    tasks = [task for task in ledger["tasks"] if task["phase"] == "B"]
    require(len(tasks) == 26, "Phase B task count is not 26")
    require([task["number"] for task in tasks] == list(range(21, 47)), "Phase B task range is not 021..046")
    for task in tasks:
        require(task["sourceStatus"] == "CODE_DONE", f"{task['id']} source status is incomplete")
        require(task["staticStatus"] == "PASS", f"{task['id']} static status is incomplete")
        require(task["unitStatus"] == "NOT_RUN", f"{task['id']} incorrectly claims unit evidence")
        require(task["deviceStatus"] == "PENDING_JAX", f"{task['id']} incorrectly claims device evidence")


def main() -> int:
    baseline = read_json(BASELINE, "PT602-V1-Debug-Baseline/1")
    ledger = read_json(LEDGER, "PT602-V1-Task-Ledger/1")
    require(run("git", "rev-parse", "HEAD") == baseline["commit"], "baseline commit changed")
    require(run("git", "rev-parse", "HEAD^{tree}") == baseline["tree"], "baseline tree changed")
    check_scope(baseline)
    check_markers()
    check_parser()
    check_tasks(ledger)
    phase_a = subprocess.run(
        [sys.executable, str(ROOT / "Scripts/CI/validate_pt602_v1_phase_a.py")],
        cwd=ROOT,
        text=True,
        capture_output=True,
    )
    require(phase_a.returncode == 0, phase_a.stdout + phase_a.stderr)
    print("PASS [PT602_V1_PHASE_B] tasks=26/26 scope=pass contracts=pass parser=pass phaseA=pass")
    print("PENDING_JAX [PT602_V1_PHASE_B] XCTest/consumer/Archive/runtime/device evidence")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
