#!/usr/bin/env python3
"""Static contract for PT601-V7 Phase J (094..096)."""

from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
FIXTURE = ROOT / "Data/pt601-v7-phase-j-fixtures.json"
EXPECTED_IDS = [f"PT601-V7-{number:03d}" for number in range(94, 97)]


def fail(message: str) -> None:
    raise SystemExit(f"FAIL [PT601_V7_PHASE_J] {message}")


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
    if fixture.get("schema") != "PT601-V7-Phase-J-Fixture/1" or fixture.get("plan") != "PT601-V7-094..096":
        fail("fixture schema or plan mismatch")
    for key in ("runtimeEvidence", "consumerBuildEvidence", "archiveEvidence", "deviceEvidence"):
        if fixture.get(key) != "PENDING_JAX":
            fail(f"{key} must remain PENDING_JAX")
    rows = fixture.get("fixtures")
    if not isinstance(rows, list) or [row.get("id") for row in rows] != EXPECTED_IDS:
        fail("fixture IDs are not the ordered 094..096 range")
    for row in rows:
        if row.get("status") != "CODE_DONE" or row.get("staticStatus") != "STATIC_PASS":
            fail(f"{row.get('id')} is not statically complete")
        if not row.get("behaviorTest") or not row.get("negative") or not row.get("owner"):
            fail(f"{row.get('id')} lacks test/negative/owner evidence")
        for source in row.get("source", []):
            if not (ROOT / str(source)).is_file():
                fail(f"{row.get('id')} references missing source {source}")

    renderer = read("PooToolsSource/Base/PTTabBarPresentationRenderer.swift")
    require(renderer, [
        "public struct PTTabBarInkDropGeometry",
        "public static func make(source: CGRect",
        "case .inkDrop:",
        "private func inkDropPath(_ geometry: PTTabBarInkDropGeometry)",
        "if geometry.isMerged",
    ], "ink-drop renderer")
    selection = read("PooToolsSource/Base/PTTabBarSelectionCoordinator.swift")
    require(selection, ["static func bridgePath", "static func viscousPath", "static func advanceViscousEdge"], "legacy fluid owner")
    tests = read("Tests/PToolsUIFoundationTests/PTTabBarV7PresentationTests.swift")
    require(tests, ["testInkDropGeometryHasBoundedNeckAndCanonicalMerge"], "ink-drop tests")

    print("PASS [PT601_V7_PHASE_J] tasks=3 ink-drop=installed legacy-water-viscous=retained")
    print("NOTE: SwiftPM consumer build, visual/runtime, accessibility, performance, Archive and device evidence remain PENDING_JAX")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
