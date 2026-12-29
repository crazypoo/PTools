#!/usr/bin/env python3
"""Static/source contract for PT601-V11 Phase F (055..060).

This validator deliberately does not build Xcode hosts or claim PhotoKit/NFC
device behavior. It checks the source fixes, demo/test registration, live
SwiftPM product fixture shape, privacy gates and final hand-off ledger.
"""

from __future__ import annotations

import json
import plistlib
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MATRIX = ROOT / "Data/pt601-v11-phase-f-regression-matrix.json"
LEDGER = ROOT / "Data/pt601-v11-task-ledger.json"
V10_LEDGER = ROOT / "Data/pt601-v10-task-ledger.json"


def read(relative: str) -> str:
    path = ROOT / relative
    if not path.is_file():
        raise FileNotFoundError(relative)
    return path.read_text(encoding="utf-8", errors="replace")


def require(text: str, needle: str, label: str, failures: list[str]) -> None:
    if needle not in text:
        failures.append(f"{label} missing {needle!r}")


def run_privacy_contract() -> str | None:
    result = subprocess.run(
        [sys.executable, "Scripts/CI/validate_pt6_privacy_contract.py"],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=False,
    )
    if result.returncode != 0:
        return (result.stdout + result.stderr).strip()
    return None


def live_manifest(failures: list[str]) -> dict | None:
    sys.path.insert(0, str(ROOT / "Scripts/CI"))
    try:
        from pt6_swiftpm import swift_package_command
    except Exception as error:  # pragma: no cover - environment failure path
        failures.append(f"cannot load SwiftPM command helper: {error}")
        return None
    result = subprocess.run(
        swift_package_command(ROOT, "dump-package"),
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=False,
    )
    if result.returncode != 0:
        print(
            "BLOCKED_ENV [PT601_V11_PHASE_F] live dump-package failed:\n"
            + (result.stderr or result.stdout).strip(),
            file=sys.stderr,
        )
        raise SystemExit(78)
    try:
        value = json.loads(result.stdout)
    except json.JSONDecodeError as error:
        failures.append(f"live dump-package returned invalid JSON: {error}")
        return None
    if not isinstance(value, dict):
        failures.append("live dump-package root is not an object")
        return None
    return value


def validate_fixture_against_manifest(manifest: dict, failures: list[str]) -> tuple[int, int]:
    products = manifest.get("products", [])
    library_names = {item.get("name") for item in products if "library" in item.get("type", {})}
    index_path = ROOT / "Tests/SPMConsumerFixtures/Generated/ProductIndex.json"
    matrix_path = ROOT / "Tests/SPMConsumerFixtures/ProductImportMatrix.json"
    if not index_path.is_file() or not matrix_path.is_file():
        failures.append("SPM consumer fixtures are not materialized; run the fixture generator")
        return len(products), len(library_names)
    try:
        index = json.loads(index_path.read_text(encoding="utf-8"))
        matrix = json.loads(matrix_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        failures.append(f"SPM consumer fixture JSON unreadable: {error}")
        return len(products), len(library_names)
    fixture_names = {item.get("product") for item in index if item.get("kind") == "library"}
    matrix_names = {item.get("product") for item in matrix.get("products", []) if item.get("kind") == "library"}
    if fixture_names != library_names:
        failures.append("generated ProductIndex library products do not match live dump-package")
    if matrix_names != library_names:
        failures.append("ProductImportMatrix library products do not match live dump-package")
    generated = ROOT / "Tests/SPMConsumerFixtures/Generated"
    schemes = ROOT / "Tests/SPMConsumerHost/SPMConsumerHost.xcodeproj/xcshareddata/xcschemes"
    for name in sorted(library_names):
        safe = re.sub(r"[^A-Za-z0-9_]", "_", name)
        if not (generated / safe / "ImportSmoke.swift").is_file():
            failures.append(f"missing generated import smoke source: {name}")
        if not (schemes / f"SPMConsumer_{safe}.xcscheme").is_file():
            failures.append(f"missing independent consumer scheme: {name}")
    return len(products), len(library_names)


def validate() -> int:
    failures: list[str] = []
    try:
        matrix = json.loads(MATRIX.read_text(encoding="utf-8"))
        ledger = json.loads(LEDGER.read_text(encoding="utf-8"))
        v10 = json.loads(V10_LEDGER.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        print(f"FAIL [PT601_V11_PHASE_F] input unreadable: {error}", file=sys.stderr)
        return 1

    if matrix.get("schema") != "PT601-V11-Phase-F-Regression-Matrix/1":
        failures.append("phase F matrix schema mismatch")
    rows = matrix.get("rows", [])
    expected_phase_ids = [f"PT601-V11-{number:03d}" for number in range(55, 61)]
    if [row.get("id") for row in rows] != expected_phase_ids:
        failures.append("phase F matrix must contain PT601-V11-055..060 in order")
    if matrix.get("v10Crosswalk", {}).get("expectedTaskCount") != 64:
        failures.append("phase F matrix must bind the 64-item V10 crosswalk")
    if len(v10.get("tasks", [])) != 64:
        failures.append("historical V10 ledger must contain 64 tasks")

    phase_tasks = [task for task in ledger.get("tasks", []) if 55 <= task.get("number", 0) <= 60]
    if [task.get("id") for task in phase_tasks] != expected_phase_ids:
        failures.append("V11 ledger phase F IDs are incomplete or out of order")
    for task in phase_tasks:
        if task.get("sourceStatus") not in {"CODE_DONE", "NO_CHANGE_VERIFIED"}:
            failures.append(f"phase F source task remains open: {task.get('id')}")
        if task.get("staticStatus") != "PASS":
            failures.append(f"phase F static task is not PASS: {task.get('id')}")
        if task.get("unitStatus") != "NOT_RUN" or task.get("consumerStatus") != "NOT_RUN":
            failures.append(f"phase F external execution status was inferred: {task.get('id')}")
        if task.get("archiveStatus") != "PENDING_JAX" or task.get("deviceStatus") != "PENDING_JAX":
            failures.append(f"phase F archive/device status must remain PENDING_JAX: {task.get('id')}")

    calendar = read("PooToolsSource/Calendar/PTEventOnCalendar.swift")
    nfc = read("PooToolsSource/NFC/PTNFCToolKit.swift")
    ping = read("PooToolsSource/Ping/PTPingTool.swift")
    phasset = read("PooToolsSource/Category/PHAsset+PTEX.swift")
    time_interval = read("PooToolsSource/Category/TimeInterval+PTEX.swift")
    require(calendar, "requestFullAccessToReminders", "Calendar", failures)
    require(calendar, "resultMain(parameter: false, eventsClosure: eventsClosure)", "Calendar refusal", failures)
    require(nfc, "sessionGeneration", "NFC generation", failures)
    require(nfc, "beginSession()", "NFC session start", failures)
    require(nfc, "private func finish(_ session: NFCTagReaderSession", "NFC terminal gate", failures)
    require(ping, "ProcessInfo.processInfo.systemUptime", "Ping monotonic clock", failures)
    require(ping, "lifecycleGeneration", "Ping generation", failures)
    require(ping, "timeout.second", "Ping timeout", failures)
    require(phasset, "PHImageResultIsDegradedKey", "PhotoKit degraded handling", failures)
    require(phasset, "guard !isDegraded else { return }", "PhotoKit degraded suppression", failures)
    require(phasset, "let completionGate = PTCompletionGate()", "PhotoKit callback gate", failures)
    require(phasset, "PTPHAssetExportOperation", "PhotoKit export operation", failures)
    require(time_interval, "guard isFinite else { return nil }", "TimeInterval finite boundary", failures)
    require(time_interval, "ptSafeWholeSeconds", "TimeInterval integer boundary", failures)
    require(time_interval, "seconds.isFinite ? seconds : 0", "TimeInterval millisecond boundary", failures)

    catalog = read("PooTools/PTDemoCatalog.swift")
    presentation = read("PooToolsSource/Base/PTTabBarPresentation.swift")
    tab_state = read("PooToolsSource/Base/PTTabBarState.swift")
    pan = read("PooToolsSource/Base/PTTabBarDynamicPanDriver.swift")
    layout = read("PooToolsSource/PToolsConstraintLayout/PTLayoutEngine.swift")
    tree_metrics = read("PooToolsSource/Picker/PTTreePickerLayoutMetrics.swift")
    require(catalog, '"ui.tabbar-insets"', "TabBar Insets demo", failures)
    require(catalog, '"ui.tabbar-presentation-gallery"', "TabBar Gallery demo", failures)
    require(catalog, "private final class PTTabBarPresentationGalleryViewController", "TabBar Gallery controller", failures)
    require(catalog, "private func makeScrollableSegmentControl", "TabBar scrollable controls", failures)
    require(catalog, '"Water", "Viscous"', "TabBar motion choices", failures)
    require(presentation, "enum PTTabBarPresentationMode", "TabBar presentation modes", failures)
    if len(re.findall(r"^    case ", presentation, re.MULTILINE)) < 11:
        failures.append("TabBar presentation enum has fewer than 11 modes")
    tabbar_tests = " ".join(read(path) for path in [
        "Tests/PToolsUIFoundationTests/PTTabBarSelectionIntegrationTests.swift",
        "Tests/PToolsUIFoundationTests/PTTabBarAndGradientTests.swift",
        "Tests/PToolsUIFoundationTests/PTTabBarV7PresentationTests.swift",
    ])
    tabbar_text = (catalog + presentation + tab_state + pan + tabbar_tests).lower()
    interaction_markers = {
        "drag": "drag",
        "veto": "veto",
        "cancel": "cancel",
        "water": "water",
        "viscous": "viscous",
        "reduce-motion": "reducemotion",
    }
    for label, marker in interaction_markers.items():
        if marker not in tabbar_text:
            failures.append(f"TabBar interaction coverage marker missing: {label}")
    require(layout, "resolvedByID", "ConstraintLayout duplicate ID preflight", failures)
    require(layout, "duplicate", "ConstraintLayout duplicate diagnostic", failures)
    require(tree_metrics, "safeAvailable", "TreePicker bounded metrics", failures)

    package = read("Package.swift")
    podfile = read("Podfile")
    project = read("PooTools.xcodeproj/project.pbxproj")
    if re.search(r"^\s*pod\s+[\"'](?:PTools|PooTools)", podfile, re.MULTILINE | re.IGNORECASE):
        failures.append("root Podfile still declares an overlapping PTools/PooTools pod")
    if len(re.findall(r"\.package\(url:\s*\"https://github\.com/(?:Alamofire/Alamofire|SnapKit/SnapKit)\.git\"", package)) != 2:
        failures.append("Alamofire/SnapKit must each have one SwiftPM declaration")
    require(project, "XCLocalSwiftPackageReference \"PTools\"", "Example local PTools package", failures)
    manifest = live_manifest(failures)
    product_count = library_count = 0
    if manifest is not None:
        product_count, library_count = validate_fixture_against_manifest(manifest, failures)

    privacy_error = run_privacy_contract()
    if privacy_error:
        failures.append("privacy contract failed: " + privacy_error.replace("\n", " | "))
    privacy_gate = read("PooToolsSource/DebugStudioBridge/PTStudioPrivacyGate.swift")
    bridge = read("PooToolsSource/DebugStudioBridge/PTStudioBridge.swift")
    bonjour = read("PooToolsSource/DebugStudioBridge/PTStudioBonjourDiscovery.swift")
    https = read("PooToolsSource/DebugStudioBridge/PTStudioDiagnosticHTTPSClient.swift")
    require(privacy_gate, "safeHeaders", "Studio privacy headers", failures)
    require(privacy_gate, "safeBody", "Studio privacy body", failures)
    require(bridge, "#if !DEBUG", "Studio release disable", failures)
    require(bonjour, "#if !DEBUG", "Bonjour release disable", failures)
    require(https, "#if os(iOS) && DEBUG", "Diagnostic HTTPS debug boundary", failures)

    version = read("VERSION").strip()
    if version != "6.0.1":
        failures.append(f"VERSION must remain 6.0.1, got {version}")
    docs = read("docs/PT601/PT601_V11_IMPLEMENTATION_STATUS.md")
    require(docs, "Phase F", "V11 status document", failures)
    require(docs, "PENDING_JAX", "V11 external hand-off", failures)
    tag = subprocess.run(["git", "rev-parse", "6.0.0^{}"], cwd=ROOT, capture_output=True, text=True, check=False)
    if tag.returncode != 0 or not tag.stdout.strip():
        failures.append("protected 6.0.0 tag cannot be resolved")

    if failures:
        for failure in failures:
            print(f"FAIL [PT601_V11_PHASE_F] {failure}", file=sys.stderr)
        return 1
    print(
        "PASS [PT601_V11_PHASE_F] regression=calendar-nfc-ping-livephoto-time-boundaries "
        f"tabbar-modes=11 live-products={product_count} live-library-products={library_count} "
        "consumer-fixtures=identity-checked privacy=checked handoff=PENDING_JAX"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(validate())
