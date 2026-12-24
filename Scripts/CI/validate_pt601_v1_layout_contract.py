#!/usr/bin/env python3
"""Static contract gate for PT601-V1 ConstraintLayout work.

This gate deliberately does not claim UIKit, Xcode, SnapKit, simulator, device,
or performance evidence. Those remain explicit Jax-owned validation gates.
"""

from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
CORE = (ROOT / "PooToolsSource/PToolsConstraintLayout/PTLayoutCore.swift").read_text()
ENGINE = (ROOT / "PooToolsSource/PToolsConstraintLayout/PTLayoutEngine.swift").read_text()
GROUPING = (ROOT / "PooToolsSource/PToolsConstraintLayout/PTLayoutGrouping.swift").read_text()
PERFORMANCE = (ROOT / "PooToolsSource/PToolsConstraintLayout/PTLayoutPerformance.swift").read_text()
LAYOUT = CORE + "\n" + ENGINE
LAB = (ROOT / "PooTools/PTLayoutLabViewController.swift").read_text()
FIXTURE = json.loads((ROOT / "Data/pt601-v1-constraint-layout-fixtures.json").read_text())


def require(text: str, needle: str, label: str) -> None:
    if needle not in text:
        raise SystemExit(f"FAIL [PT601_V1_LAYOUT] missing {label}: {needle}")


def forbid(text: str, needle: str, label: str) -> None:
    if needle in text:
        raise SystemExit(f"FAIL [PT601_V1_LAYOUT] stale {label}: {needle}")


require(LAYOUT, "case invalidHandle = \"PTL010\"", "invalid-handle issue code")
require(LAYOUT, "case invalidValue = \"PTL011\"", "invalid-value issue code")
require(LAYOUT, "case duplicateGroup = \"PTL012\"", "duplicate-group issue code")
require(LAYOUT, "case partialMatch = \"PTL013\"", "partial-match issue code")
require(LAYOUT, "private struct GroupKey: Hashable", "owner-scoped group key")
require(LAYOUT, "matchingEntries(for signature", "signature index lookup")
require(LAYOUT, "handleValidationIssue(handle)", "handle lifecycle validation")
require(LAYOUT, "let priorActiveStates = nativeConstraints.map(\\.isActive)", "activation snapshot")
require(LAYOUT, "let priorMaskStates = maskStates(for: plan.entries)", "mask snapshot")
require(LAYOUT, "store.handles(for: transaction.owner).isEmpty", "owner-scoped empty check")
forbid(LAYOUT, "if store.allHandles().isEmpty", "cross-owner update empty check")
forbid(LAYOUT, "groups[name] = group", "unscoped named-group overwrite")
forbid(LAYOUT, "lastIssue(for:", "stale diagnostic fallback")
require(LAYOUT, "draft.first.reference.owningView == nil", "orphan first guide check")
require(LAYOUT, "PTLayoutProfiler.record(operation: .update", "update profiler event")
require(GROUPING, "duration.isFinite, duration >= 0", "animation duration validation")
require(GROUPING, "validateBatch(file: file, line: line, spacing: spacing)", "batch spacing validation")
require(GROUPING, "批量布局不能重复使用同一个 View", "duplicate view rejection")
require(GROUPING, "祖先与后代 View 混排", "ancestor/descendant rejection")
require(PERFORMANCE, "installedConstraintCount", "profiler installed count")
for entry in (
    "ui.layout.inactive-priority",
    "ui.layout.orphan-guide",
    "ui.layout.same-group-isolation",
    "ui.layout.invalid-handle",
    "ui.layout.atomic-rollback",
):
    require(LAB, entry, f"Demo Lab case {entry}")

if len(FIXTURE["fixtures"]) != 19:
    raise SystemExit("FAIL [PT601_V1_LAYOUT] fixture matrix count changed")
if any("PENDING_JAX" not in FIXTURE[key] for key in ("runtimeEvidence", "snapKitComparison")):
    raise SystemExit("FAIL [PT601_V1_LAYOUT] runtime evidence must remain explicitly pending")

print(
    "PASS [PT601_V1_LAYOUT] "
    f"fixtures={len(FIXTURE['fixtures'])} "
    "transactions=atomic handles=typed group-ownership=scoped "
    "runtime= PENDING_JAX snapkit= PENDING_JAX"
)
