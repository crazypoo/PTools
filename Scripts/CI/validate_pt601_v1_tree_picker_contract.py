#!/usr/bin/env python3
"""Static contract for PT601-V1 TreePicker tasks 051-068.

This gate intentionally does not claim UIKit runtime, Xcode, or device evidence.
Those fields remain explicit PENDING_JAX in the fixture.
"""

from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
FIXTURE = ROOT / "Data/pt601-v1-tree-picker-fixtures.json"
SOURCE = ROOT / "PooToolsSource/Picker/PTBasePickerView.swift"
METRICS = ROOT / "PooToolsSource/Picker/PTTreePickerLayoutMetrics.swift"
TESTS = ROOT / "Tests/PToolsPickerTests/PTTreePickerLayoutMetricsTests.swift"


def fail(message: str) -> None:
    raise SystemExit(f"FAIL [PT601_V1_TREE_PICKER] {message}")


def require(text: str, needle: str, owner: str) -> None:
    if needle not in text:
        fail(f"missing {needle!r} in {owner}")


def main() -> None:
    fixture = json.loads(FIXTURE.read_text(encoding="utf-8"))
    entries = fixture.get("fixtures")
    if fixture.get("schema") != "PT601-V1-TreePickerFixture/1":
        fail("fixture schema mismatch")
    if fixture.get("runtimeEvidence") != "PENDING_JAX":
        fail("runtime evidence must remain PENDING_JAX")
    if fixture.get("snapKitRegression") != "PENDING_JAX":
        fail("SnapKit regression evidence must remain PENDING_JAX")
    if not isinstance(entries, list) or len(entries) != 18:
        fail(f"expected 18 fixtures, got {len(entries) if isinstance(entries, list) else 'invalid'}")
    expected_ids = [f"PT601-V1-{number:03d}" for number in range(51, 69)]
    actual_ids = [entry.get("id") for entry in entries]
    if actual_ids != expected_ids:
        fail("fixture IDs are not the ordered 051-068 range")

    source = SOURCE.read_text(encoding="utf-8")
    metrics = METRICS.read_text(encoding="utf-8")
    tests = TESTS.read_text(encoding="utf-8")
    for needle in (
        "enum PTTreePickerTextOverflowPolicy",
        "treePickerMaximumLines",
        "treePickerMinimumReadableFontScale",
        "treePickerHorizontalInset",
        "treePickerMaximumRowHeight",
        "treePickerMaximumDepth",
        "treePickerMetricSampleLimit",
        "class PTTreePickerRowView",
        "byCharWrapping",
        "reloadPickerKeepingSelection",
        "onFullNameRequested",
        "treePickerFullNameButtonTitle",
        "treePickerFullNameAlertTitle",
        "treePickerCloseButtonTitle",
        "widthForComponent",
        "originalModel",
        "pickerChildren",
        "currentResults",
    ):
        require(source, needle, "PTBasePickerView.swift")
    for needle in (
        "enum PTTreePickerColumnAllocator",
        "enum PTTreePickerTextMetrics",
        "sampleLimit",
        "requiresExpansion",
    ):
        require(metrics, needle, "PTTreePickerLayoutMetrics.swift")
    for needle in (
        "testColumnAllocatorUsesAvailableWidthWithoutOverflow",
        "testColumnAllocatorHandlesFourColumnsAndZeroWidth",
        "testTextMetricsBoundLongTextAndRequestExpansion",
    ):
        require(tests, needle, "PTTreePickerLayoutMetricsTests.swift")

    # Ordinary/date picker behavior remains on the legacy renderer.
    require(source, "return pickerLabel(reusing: view, text: text)", "PTBasePickerView.swift")
    require(source, "return pickerStyle.pickerRowHeight", "PTBasePickerView.swift")
    print(
        "PASS [PT601_V1_TREE_PICKER] "
        "fixtures=18 overflow=bounded columns=allocated reuse=reset "
        "ordinary-picker=legacy runtime=PENDING_JAX snapkit=PENDING_JAX"
    )


if __name__ == "__main__":
    main()
