#!/usr/bin/env python3
"""Static gate for PT601-V2 phase C layout, picker and scene ownership work."""

from __future__ import annotations

import json
import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
FIXTURE = ROOT / "Data/pt601-v2-phase-c-fixtures.json"
TREE_PICKER_SAMPLE_CAP = 256


def fail(message: str) -> None:
    raise SystemExit(f"FAIL [PT601_V2_PHASE_C] {message}")


def read(relative: str) -> str:
    return (ROOT / relative).read_text(encoding="utf-8")


def require(text: str, needle: str, owner: str) -> None:
    if needle not in text:
        fail(f"missing {needle!r} in {owner}")


def main() -> None:
    fixture = json.loads(FIXTURE.read_text(encoding="utf-8"))
    entries = fixture.get("fixtures")
    expected_ids = [f"PT601-V2-{number:03d}" for number in range(34, 48)]
    if fixture.get("schema") != "PT601-V2-Phase-C-Fixture/1" or [item.get("id") for item in entries] != expected_ids:
        fail("fixture matrix is not the ordered 034-047 range")
    if fixture.get("runtimeEvidence") != "PENDING_JAX" or fixture.get("snapKitComparison") != "PENDING_JAX":
        fail("runtime and SnapKit evidence must remain explicitly PENDING_JAX")

    core = read("PooToolsSource/PToolsConstraintLayout/PTLayoutCore.swift")
    engine = read("PooToolsSource/PToolsConstraintLayout/PTLayoutEngine.swift")
    grouping = read("PooToolsSource/PToolsConstraintLayout/PTLayoutGrouping.swift")
    performance = read("PooToolsSource/PToolsConstraintLayout/PTLayoutPerformance.swift")
    layout = "\n".join((core, engine, grouping, performance))
    for needle in (
        "static func activateAtomically",
        "let priorActiveStates = nativeConstraints.map(\\.isActive)",
        "let priorMaskStates = maskStates(for: plan.entries)",
        "private static func applyResolvedUpdates",
        "handleValidationIssue(handle)",
        "static func switchGroups(new newGroup",
        "matchingEntries(for signature",
        "installedConstraintCount",
        "duration.isFinite, duration >= 0",
    ):
        require(layout, needle, "ConstraintLayout sources")

    picker = read("PooToolsSource/Picker/PTBasePickerView.swift")
    metrics = read("PooToolsSource/Picker/PTTreePickerLayoutMetrics.swift")
    picker_tests = read("Tests/PToolsPickerTests/PTTreePickerLayoutMetricsTests.swift")
    sample_limit_match = re.search(
        r"let safeSampleLimit = min\(max\(1, pickerStyle\.treePickerMetricSampleLimit\), (\d+)\)",
        picker,
    )
    if not sample_limit_match:
        fail("TreePicker has no bounded safeSampleLimit policy")
    if int(sample_limit_match.group(1)) != TREE_PICKER_SAMPLE_CAP:
        fail(f"TreePicker sample cap must be {TREE_PICKER_SAMPLE_CAP}")
    for needle in (
        "availableHeight: calculatedRowHeight",
        "return prioritized.map { column[$0].pickerDisplayText }",
        "let usableWidth = max(0, width - horizontalInset * 2)",
        "currentResults.enumerated().contains",
    ):
        require(picker, needle, "PTBasePickerView.swift")
    for needle in ("private static func fitToBudget", "return Array(repeating: 0, count: preferredWidths.count)", "availableHeight: CGFloat? = nil"):
        require(metrics, needle, "PTTreePickerLayoutMetrics.swift")
    require(picker_tests, "testColumnAllocatorReconcilesFloatingPointBudget", "PTTreePickerLayoutMetricsTests.swift")

    resolver = read("PooToolsSource/PToolsUIFoundation/PTUIKitSceneResolver.swift")
    rich_text = read("PooToolsSource/PToolsUIFoundation/PTRichTextCache.swift")
    require(resolver, "public static func displayScale(for view: UIView? = nil", "PTUIKitSceneResolver.swift")
    require(resolver, "let viewWindow = (view as? UIWindow) ?? view?.window", "PTUIKitSceneResolver.swift")
    for needle in ("displayScale: Int64", "contentSizeCategory: String", "PTUIKitSceneResolver.displayScale()"):
        require(rich_text, needle, "PTRichTextCache.swift")

    selected_scale_sources = (
        "PooToolsSource/ActionsheetAndAlert/PTCustomerAlertBackgroundView.swift",
        "PooToolsSource/SignView/PTEasySignatureView.swift",
        "PooToolsSource/Inspector/InspectorAppearance.swift",
        "PooToolsSource/Inspector/ElementNameView.swift",
        "PooToolsSource/Inspector/InspectorHighlightView.swift",
        "PooToolsSource/Inspector/SeparatorView.swift",
        "PooToolsSource/Inspector/HierarchyInspectorSearchView.swift",
        "PooToolsSource/DebugColor/PTColorPickPlugin.swift",
    )
    for relative in selected_scale_sources:
        text = read(relative)
        require(text, "PTUIKitSceneResolver.displayScale", relative)

    for path in (ROOT / "PooToolsSource/PToolsCore").rglob("*.swift"):
        text = path.read_text(encoding="utf-8")
        if re.search(r"^\s*(?:#if.*)?import UIKit", text, re.MULTILINE):
            fail(f"UIKit leaked into Foundation-only core: {path.relative_to(ROOT)}")

    print(
        "PASS [PT601_V2_PHASE_C] items=14 layout=atomic-and-indexed "
        f"picker=selected-first-and-budgeted cap={TREE_PICKER_SAMPLE_CAP} scene=explicit-scale "
        "foundation-core=UIKit-free"
    )
    print("NOTE: Xcode consumer builds, SnapKit differential, device and visual/runtime evidence remain PENDING_JAX")


if __name__ == "__main__":
    main()
