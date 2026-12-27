#!/usr/bin/env python3
"""Static contract for PT601-V7-097..106 integration and release hand-off."""

from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
FIXTURE = ROOT / "Data/pt601-v7-phase-k-fixtures.json"


def fail(message: str) -> None:
    raise SystemExit(f"FAIL [PT601_V7_PHASE_K] {message}")


def require(path: str, needles: tuple[str, ...] = ()) -> None:
    target = ROOT / path
    if not target.is_file():
        fail(f"missing {path}")
    text = target.read_text(encoding="utf-8")
    for needle in needles:
        if needle not in text:
            fail(f"{path} is missing {needle!r}")


def main() -> int:
    try:
        fixture = json.loads(FIXTURE.read_text(encoding="utf-8"))
    except (FileNotFoundError, json.JSONDecodeError) as error:
        fail(f"cannot load fixture: {error}")
    if fixture.get("schema") != "PT601-V7-Phase-K-Fixture/1":
        fail("schema mismatch")
    if fixture.get("plan") != "PT601-V7-097..106":
        fail("plan mismatch")
    expected = [f"PT601-V7-{number:03d}" for number in range(97, 107)]
    rows = fixture.get("fixtures")
    if not isinstance(rows, list) or [row.get("id") for row in rows] != expected:
        fail("fixture IDs are not ordered 097..106")
    for key in ("runtimeEvidence", "consumerBuildEvidence", "archiveEvidence", "deviceEvidence"):
        if fixture.get(key) != "PENDING_JAX":
            fail(f"{key} must remain PENDING_JAX")
    for row in rows:
        if row.get("status") != "CODE_DONE" or row.get("staticStatus") != "STATIC_PASS":
            fail(f"{row.get('id')} must be CODE_DONE/STATIC_PASS")
        for source in row.get("source", []):
            require(source)
        for key in ("behaviorTest", "negative", "owner"):
            if not str(row.get(key, "")).strip():
                fail(f"{row.get('id')} has no {key}")

    require("PooTools/PTDemoCatalog.swift", (
        "ui.tabbar-presentation-gallery",
        "PTTabBarPresentationGalleryViewController",
        "PTTabBarPresentationMode.allCases",
    ))
    require("Tests/PToolsUIFoundationTests/PTTabBarV7IntegrationTests.swift", (
        "testAllModesKeepCommittedSelectionAndControllerCount",
        "testTwoPresentationLifecyclesRejectCrossInstanceAndStaleTokens",
        "testFixedProgressTraceIsDeterministicForAllModes",
        "testAccessibilityAndRTLValueContractsRemainLogical",
    ))
    require("Tests/SPMConsumerFixtures/TabBarPublicAPISmoke.swift", (
        "import ptools",
        "PTTabBarPresentationMode.allCases",
        "JSONEncoder",
    ))
    require("docs/guides/PT_TABBAR_ADAPTIVE_001_100.md", (
        "PT601-V7 presentation modes",
        "case .inkDrop",
        "effectivePresentationStyle",
    ))
    require("docs/guides/PT_TABBAR_DRAG_MEDIA_001_080.md", (
        "PT601-V7 presentation/physics boundary",
        "Water",
        "Viscous",
    ))
    require("Scripts/CI/test_tabbar_dynamic.sh", (
        "PTTabBarV7IntegrationTests",
        "BLOCKED",
        "PENDING_DEVICE",
    ))
    require("Scripts/CI/validate_pt601_release_gate.py", (
        "validate_pt601_v7_contract.py",
        "PENDING_JAX",
        "JAX_DECIDES",
    ))
    print("PASS [PT601_V7_PHASE_K] tasks=10 gallery=registered smoke=registered release-gate=single")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
