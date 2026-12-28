#!/usr/bin/env python3
"""Static contract for the PT601-V8 TabBar transition owner.

This check deliberately verifies ownership boundaries and source wiring only;
UIKit runtime rendering remains part of Jax's device validation.
"""

from __future__ import annotations

from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
PRESENTATION = ROOT / "PooToolsSource/Base/PTTabBarPresentation.swift"
VIEW = ROOT / "PooToolsSource/Base/PTTabBarView.swift"
RENDERER = ROOT / "PooToolsSource/Base/PTTabBarPresentationRenderer.swift"
ITEM = ROOT / "PooToolsSource/Base/PTTabBarItemView.swift"


def fail(message: str) -> None:
    raise SystemExit(f"FAIL [PT601_V8_TABBAR] {message}")


def contains(path: Path, needle: str) -> None:
    if needle not in path.read_text(encoding="utf-8"):
        fail(f"{path.name} missing {needle}")


def main() -> int:
    for path in (PRESENTATION, VIEW, RENDERER, ITEM):
        if not path.exists():
            fail(f"missing source {path}")

    contains(PRESENTATION, "public struct PTTabBarPresentationTransitionFrame")
    contains(VIEW, "private func actualPresentationSnapshot")
    contains(VIEW, "itemIDs: ids")
    contains(VIEW, "slot.hitFrame.contains(point)")
    contains(ITEM, "visualSelected: Bool? = nil")
    contains(RENDERER, "transition: PTTabBarPresentationTransitionFrame? = nil")
    contains(RENDERER, "startTransitionDisplayLink()")
    contains(RENDERER, "applyItemTransitionProgress")
    contains(RENDERER, "applyFlipTransforms")
    contains(RENDERER, "applyOrbitTransforms")
    contains(RENDERER, "applyDrawerTransforms")
    contains(RENDERER, "applySplitTransforms")
    contains(RENDERER, "window?.screen.scale")
    contains(RENDERER, "UIAccessibility.isReduceTransparencyEnabled")

    modes = (
        "expandingLabel", "floatingIsland", "elasticLine", "frostedLens",
        "flippingCard", "orbitCentered", "drawerBookmark", "spotlight",
        "splitIslands", "inkDrop",
    )
    renderer = RENDERER.read_text(encoding="utf-8")
    missing = [mode for mode in modes if f"case .{mode}:" not in renderer]
    if missing:
        fail("renderer modes missing: " + ", ".join(missing))
    print("PASS [PT601_V8_TABBAR] transitionOwner=true actualFrames=true modes=10 scale=scene")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
