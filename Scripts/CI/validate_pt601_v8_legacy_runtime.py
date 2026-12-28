#!/usr/bin/env python3
"""Static contracts for PT601-V8-D (legacy runtime integrity).

The checks cover ownership, bounds and stale-result guards. UIKit, camera,
MapKit and signal behavior still require Jax's device/runtime validation.
"""

from __future__ import annotations

from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def fail(message: str) -> None:
    raise SystemExit(f"FAIL [PT601_V8_RUNTIME] {message}")


def read(relative: str) -> str:
    path = ROOT / relative
    if not path.exists():
        fail(f"missing source {relative}")
    return path.read_text(encoding="utf-8")


def require(text: str, needle: str, owner: str) -> None:
    if needle not in text:
        fail(f"{owner} missing {needle}")


def forbid(text: str, needle: str, owner: str) -> None:
    if needle in text:
        fail(f"{owner} still contains {needle}")


def main() -> int:
    scan = read("PooToolsSource/QRCodeScan/PTScanQRController.swift")
    require(scan, "private final class PTScanSessionResources", "PTScanQRController")
    require(scan, "func configureAndStart(generation: UInt64)", "PTScanQRController")
    require(scan, "private final class PTScanQRRefreshTimerProxy", "PTScanQRController")
    require(scan, "pendingImageScanTask", "PTScanQRController")
    require(scan, "sessionResources.setGeneration(generation)", "PTScanQRController")
    forbid(scan, "Task { @MainActor [weak self] in\n                guard let self, self.scanGeneration == generation else { return }\n                self.session.startRunning()", "PTScanQRController")

    refresh = read("PooToolsSource/Category/UIScrollView+PTRefreshEX.swift")
    require(refresh, "fileprivate func safeDimension", "UIScrollView+PTRefreshEX")
    require(refresh, "let safePercent = percent.isFinite ? min(max(percent, 0), 1) : 0", "UIScrollView+PTRefreshEX")
    require(refresh, "Int(scaledIndex.rounded(.down))", "UIScrollView+PTRefreshEX")
    for config in ("header.dimension", "footer.dimension", "trailer.dimension", "leftHeader.dimension"):
        require(refresh, f"safeDimension(customDimension, fallback: PTRefreshConfig.shared.{config})", "UIScrollView+PTRefreshEX")

    pages = read("PooToolsSource/SegmentControl/PTPageContainer.swift")
    require(pages, "let quotient = scrollView.contentOffset.x / bounds.width", "PTPageContainer")
    require(pages, "let boundedQuotient = min(upperBound, max(0, quotient))", "PTPageContainer")
    require(pages, "pendingAnimatedSelectionID", "PTPageContainer")
    require(pages, "descriptors[rawIndex].id != expectedID", "PTPageContainer")

    generator = read("PooToolsSource/VideoEditor/PTVideoEditorVideoTimeLineGenerator.swift")
    trim = read("PooToolsSource/VideoEditor/PTVideoEditorToolsTrimControl.swift")
    editor = read("PooToolsSource/VideoEditor/PTVideoEditorToolsViewController.swift")
    require(generator, "enum PTVideoTimelineRequestBudget", "PTVideoTimelineService")
    require(generator, "maximumFrameCount = 240", "PTVideoTimelineService")
    require(generator, "maximumPixelCount: CGFloat = 16_777_216", "PTVideoTimelineService")
    require(trim, "timelineGeneration", "PTVideoEditorToolsTrimControl")
    require(trim, "PTVideoTimelineRequestBudget.maximumSize", "PTVideoEditorToolsTrimControl")
    require(editor, "private func cancelTimelineTask()", "PTVideoEditorToolsViewController")
    require(editor, "PTVideoTimelineRequestBudget.frameCount", "PTVideoEditorToolsViewController")
    require(editor, "PTVideoTimelineRequestBudget.maximumSize", "PTVideoEditorToolsViewController")

    rich = read("PooToolsSource/PToolsUIFoundation/PTRichTextMedia.swift")
    controller = read("PooToolsSource/PToolsUIFoundation/PTRichTextMediaController.swift")
    require(rich, "ptRichTextMaximumPixelCount", "PTRichTextMedia")
    require(rich, "ptRichTextPixelCount", "PTRichTextMedia")
    require(rich, "sourceDigest: String? = nil", "PTRichTextMedia")
    require(rich, r"traits:\(traitKey)", "PTRichTextMedia")
    require(controller, "ptRichTextMediaSourceDigest(media.source)", "PTRichTextMediaController")
    require(controller, "PTRichTextMediaPlaceholder.image", "PTRichTextMediaController")

    speed = read("PooToolsSource/SpeedPanel/PTSpeedPanel.swift")
    require(speed, "tickValue.isFinite", "PTSpeedPanel")
    forbid(speed, "Int((viewConfig.maxValue", "PTSpeedPanel")

    map = read("PooToolsSource/PToolsMap/PTMap.swift")
    require(map, "private var requestGeneration: UInt64 = 0", "PTMap")
    require(map, "private func beginMapRequest() -> UInt64", "PTMap")
    require(map, "geocoder.cancelGeocode()", "PTMap")
    require(map, "directions.cancel()", "PTMap")
    require(map, "activationState == .foregroundActive", "PTMap")
    require(map, "try Task.checkCancellation()", "PTMap")

    crash = read("PooToolsSource/DebugCrash/PTCrashHandler.swift")
    require(crash, "private var ownerCount = 0", "PTCrashHandler")
    require(crash, "@MainActor public func restore()", "PTCrashHandler")
    require(crash, "Darwin.signal(signal, SIG_DFL)", "PTCrashHandler")
    require(crash, "Darwin.raise(signal)", "PTCrashHandler")
    forbid(crash, "DispatchQueue.main.sync", "PTCrashHandler")

    print("PASS [PT601_V8_RUNTIME] scan=serial refresh=bounded paging=stale-safe video=budgeted richtext=bounded map=generation crash=restorable")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
