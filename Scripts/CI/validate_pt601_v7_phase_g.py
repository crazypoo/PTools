#!/usr/bin/env python3
"""Static contract for PT601-V7 Phase G (057..066).

This verifies the shared presentation boundary and its negative cases.  It
does not claim an Xcode build, visual match, runtime, Archive or device pass.
"""

from __future__ import annotations

import json
import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
FIXTURE = ROOT / "Data/pt601-v7-phase-g-fixtures.json"
EXPECTED_IDS = [f"PT601-V7-{number:03d}" for number in range(57, 67)]
MODES = [
    "standard",
    "expandingLabel",
    "floatingIsland",
    "elasticLine",
    "frostedLens",
    "flippingCard",
    "orbitCentered",
    "drawerBookmark",
    "spotlight",
    "splitIslands",
    "inkDrop",
]


def fail(message: str) -> None:
    raise SystemExit(f"FAIL [PT601_V7_PHASE_G] {message}")


def load(path: Path) -> dict:
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (FileNotFoundError, json.JSONDecodeError) as error:
        fail(f"cannot load {path.relative_to(ROOT)}: {error}")
    if not isinstance(value, dict):
        fail(f"{path.relative_to(ROOT)} root must be an object")
    return value


def read(relative: str) -> str:
    path = ROOT / relative
    if not path.is_file():
        fail(f"missing evidence: {relative}")
    return path.read_text(encoding="utf-8")


def require(text: str, needles: list[str], label: str) -> None:
    missing = [needle for needle in needles if needle not in text]
    if missing:
        fail(f"{label} missing {missing}")


def main() -> int:
    fixture = load(FIXTURE)
    if fixture.get("schema") != "PT601-V7-Phase-G-Fixture/1" or fixture.get("plan") != "PT601-V7-057..066":
        fail("fixture schema or plan mismatch")
    for key in ("runtimeEvidence", "consumerBuildEvidence", "archiveEvidence", "deviceEvidence"):
        if fixture.get(key) != "PENDING_JAX":
            fail(f"{key} must remain PENDING_JAX")
    rows = fixture.get("fixtures")
    if not isinstance(rows, list) or [row.get("id") for row in rows] != EXPECTED_IDS:
        fail("fixture IDs are not the ordered 057..066 range")
    for row in rows:
        if row.get("status") != "CODE_DONE" or row.get("staticStatus") != "STATIC_PASS":
            fail(f"{row.get('id')} is not statically complete")
        if not row.get("behaviorTest") or not row.get("negative") or not row.get("owner"):
            fail(f"{row.get('id')} lacks test/negative/owner evidence")
        for source in row.get("source", []):
            if not (ROOT / str(source)).is_file():
                fail(f"{row.get('id')} references missing source {source}")

    presentation = read("PooToolsSource/Base/PTTabBarPresentation.swift")
    mode_block = re.search(r"public enum PTTabBarPresentationMode.*?\n}\n", presentation, re.S)
    if not mode_block:
        fail("presentation mode enum is missing")
    cases = re.findall(r"^    case (\w+)$", mode_block.group(0), re.M)
    if cases != MODES:
        fail(f"presentation modes drifted: {cases}")
    require(
        presentation,
        [
            "public struct PTTabBarPresentationConfiguration: Codable, Equatable, Sendable",
            "public var resolved: PTTabBarPresentationConfiguration",
            "public init(from decoder: Decoder) throws",
            "Self(rawValue: $0) } ?? .standard",
            "public struct PTTabBarLayoutSnapshot: Equatable, Sendable",
            "public static func make(ids: [String]",
            "private static func uniqueIDs",
            "private static func centeredOrder",
            "public let hitFrame: CGRect",
            "minimum = minimumHitTarget.isFinite ? max(44, minimumHitTarget) : 44",
            "public struct PTTabBarInteractionClock: Sendable",
            "public mutating func frame(at timestamp: TimeInterval",
            "@MainActor\npublic final class PTTabBarPresentationLifecycle",
            "public func cancelInteraction()",
            "public func uninstall()",
        ],
        "presentation core",
    )
    config_region = presentation[presentation.index("public struct PTTabBarPresentationConfiguration") : presentation.index("/// UIKit-owned visual values")]
    if "UIColor" in config_region or "UIFont" in config_region:
        fail("Sendable/Codable presentation configuration contains UIKit appearance values")

    theme = read("PooToolsSource/DarkMode/PTThemeProvider.swift")
    require(theme, ["public var presentationConfiguration: PTTabBarPresentationConfiguration", "presentationConfiguration: PTTabBarPresentationConfiguration = .standard", "presentationConfiguration: config.tabBarPresentationConfiguration"], "theme snapshot")
    app_config = read("PooToolsSource/Base/PTAppBaseConfig.swift")
    require(app_config, ["tabBarPresentationConfiguration = PTTabBarPresentationConfiguration.standard"], "global tabbar config")

    view = read("PooToolsSource/Base/PTTabBarView.swift")
    require(view, ["private var localPresentationOverride", "public var presentationConfiguration: PTTabBarPresentationConfiguration", "public private(set) var effectivePresentationStyle", "public private(set) var presentationLayoutSnapshot", "private func refreshPresentationSnapshot()", "applyPresentationPolicy", "slot.hitFrame.contains(point) && !slot.modelFrame.contains(point)"], "tabbar host")
    selection = read("PooToolsSource/Base/PTTabBarSelectionCoordinator.swift")
    require(selection, ["refreshPresentationSnapshot()"], "selection transaction hand-off")
    item = read("PooToolsSource/Base/PTTabBarItemView.swift")
    require(item, ["private var presentationIconTitlePolicy", "func applyPresentationPolicy", ".selectedHorizontal", ".selectedVertical", ".normalVertical"], "item icon/title policy")

    lifecycle = read("PooToolsSource/Base/PTTabBarDynamicLifecycle.swift")
    require(lifecycle, ["generation", "completeMenu", "PTTabBarDynamicSelectionTransaction"], "existing dynamic lifecycle boundary")
    tests = read("Tests/PToolsUIFoundationTests/PTTabBarV7PresentationTests.swift")
    require(tests, ["testPresentationModesAndUnknownDecodeFallback", "testLayoutSnapshotUsesStableIDsAndNonOverlappingHitSlots", "testEffectiveStyleFallsBackWithoutLosingRequestedValue", "testInjectedClockClampsInvalidDeltaAndProgress", "testLifecycleRejectsStaleInteractionToken"], "V7 presentation tests")

    print(f"PASS [PT601_V7_PHASE_G] tasks=10 modes={len(cases)} source=shared-presentation-layout-lifecycle")
    print("NOTE: SwiftPM consumer build, visual/runtime, accessibility, performance, Archive and device evidence remain PENDING_JAX")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
