#!/usr/bin/env python3
"""Fail-closed static gate for PT601-V2 phase E UI/media/lifecycle work."""

from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
FIXTURE = ROOT / "Data/pt601-v2-phase-e-fixtures.json"


def fail(message: str) -> None:
    raise SystemExit(f"FAIL [PT601_V2_PHASE_E] {message}")


def read(relative: str) -> str:
    path = ROOT / relative
    if not path.exists():
        fail(f"missing source {relative}")
    if path.is_dir():
        return "\n".join(
            child.read_text(encoding="utf-8")
            for child in sorted(path.rglob("*.swift"))
        )
    return path.read_text(encoding="utf-8")


def require(text: str, needle: str, owner: str) -> None:
    if needle not in text:
        fail(f"missing {needle!r} in {owner}")


def require_absent(text: str, needle: str, owner: str) -> None:
    if needle in text:
        fail(f"forbidden {needle!r} remains in {owner}")


def inventory() -> dict[str, int]:
    swift_files = sorted((ROOT / "PooToolsSource").rglob("*.swift"))
    corpus = "\n".join(path.read_text(encoding="utf-8") for path in swift_files)
    return {
        "swiftFiles": len(swift_files),
        "uncheckedSendable": corpus.count("@unchecked Sendable"),
        "taskDetached": corpus.count("Task.detached"),
        "checkedContinuations": corpus.count("withCheckedContinuation")
        + corpus.count("withCheckedThrowingContinuation"),
        "notificationObservers": corpus.count("NotificationCenter.default.addObserver"),
        "displayLinks": corpus.count("CADisplayLink"),
        "timers": corpus.count("Timer"),
    }


def main() -> None:
    fixture = json.loads(FIXTURE.read_text(encoding="utf-8"))
    entries = fixture.get("fixtures", [])
    expected_ids = [f"PT601-V2-{number:03d}" for number in range(63, 83)]
    actual_ids = [item.get("id") for item in entries]
    if fixture.get("schema") != "PT601-V2-Phase-E-Fixture/1" or actual_ids != expected_ids:
        fail("fixture matrix is not the ordered 063-082 range")
    if len(actual_ids) != len(set(actual_ids)):
        fail("fixture IDs are duplicated")
    for evidence_key in ("runtimeEvidence", "consumerBuildEvidence", "deviceEvidence", "performanceEvidence"):
        if fixture.get(evidence_key) != "PENDING_JAX":
            fail(f"{evidence_key} must remain explicitly PENDING_JAX")
    for item in entries:
        if item.get("status") not in {"CODE_DONE", "NO_CHANGE_VERIFIED"}:
            fail(f"unsupported status for {item.get('id')}")
        for source in item.get("source", []):
            if not (ROOT / source).exists():
                fail(f"{item.get('id')} references missing source {source}")

    label = read("PooToolsSource/Category/UILabel+PTEX.swift")
    for needle in ("PTUILabelCountDisplayLinkProxy", "countGeneration", "cancelCountAnimation", "value.isFinite"):
        require(label, needle, "UILabel+PTEX.swift")
    require_absent(label, "CADisplayLink(target: self", "UILabel+PTEX.swift")

    gif = read("PooToolsSource/Core/PTGifManager.swift")
    for needle in ("PTGifDisplayLinkProxy", "createdTimer", "CVDisplayLinkCreateWithActiveCGDisplays", "if let timer"):
        require(gif, needle, "PTGifManager.swift")
    for needle in ("timer!", "SwiftyGifManager", "unsafeBitCast"):
        require_absent(gif, needle, "PTGifManager.swift")

    progress = read("PooToolsSource/ProgressBar/PTProgressBar.swift")
    for needle in ("PTProgressBarDisplayLinkProxy", "animationGeneration", "safeProgressValue", "guard self.animationGeneration == generation"):
        require(progress, needle, "PTProgressBar.swift")
    hud = read("PooToolsSource/HUD/PTProgressHUD.swift")
    for needle in ("storedProgress", "newValue.isFinite", "presentationGeneration &+= 1", "graceTime.isFinite"):
        require(hud, needle, "PTProgressHUD.swift")
    loading = read("PooToolsSource/Loading/PTHudView.swift")
    for needle in ("PTLoadingHudDisplayLinkProxy", "UIAccessibility.isReduceMotionEnabled", "deinit", "didMoveToWindow"):
        require(loading, needle, "PTHudView.swift")
    tips = read("PooToolsSource/TipsView/PTTipsView.swift")
    require(tips, "duration.isFinite", "PTTipsView.swift")

    inspector = read("PooToolsSource/Inspector/LiveViewHierarchyElementThumbnailView.swift")
    for needle in ("PTLiveViewHierarchyDisplayLinkProxy", "#if !DEBUG", "stopLiveUpdatingSnapshot()"):
        require(inspector, needle, "LiveViewHierarchyElementThumbnailView.swift")

    collection = read("PooToolsSource/Base/PTCollectionView.swift")
    update_coordinator = read("PooToolsSource/Base/PTCollectionUpdateCoordinator.swift")
    skeleton = read("PooToolsSource/Base/PTCollectionSkeletonLayoutResolver.swift")
    for needle in ("PTCollectionUpdateCoordinator", "layoutSize != .zero", "preservesVisibleRowOnUpdates"):
        require(collection, needle, "PTCollectionView.swift")
    require(update_coordinator, "pendingOperationCount", "PTCollectionUpdateCoordinator.swift")
    require(skeleton, "rect.width > 0, rect.height > 0", "PTCollectionSkeletonLayoutResolver.swift")

    tabbar = read("PooToolsSource/Base/PTTabBarSelectionCoordinator.swift")
    navigation = read("PooToolsSource/Base/PTNavigationBarManager+Components.swift")
    for needle in ("PTTabBarDragDisplayProxy", "cancelSelectionPreview", "UIAccessibility.isReduceMotionEnabled"):
        require(tabbar, needle, "PTTabBarSelectionCoordinator.swift")
    for needle in ("PTNavigationBarDisplayLinkProxy", "stopDisplayLink", "completeReducedMotionTransitions"):
        require(navigation, needle, "PTNavigationBarManager+Components.swift")

    banner_model = read("PooToolsSource/ScrollBanner/PTBannerModel.swift")
    banner_adapter = read("PooToolsSource/ScrollBanner/PTBannerCollectionAdapter.swift")
    banner_view = read("PooToolsSource/ScrollBanner/PTBannerView.swift")
    for needle in ("init(identifier: String", "normalizedIdentifier"):
        require(banner_model, needle, "PTBannerModel.swift")
    for needle in ("seenIdentifiers", "diffIdentifier", "preservesVisibleRowOnUpdates"):
        require(banner_adapter, needle, "PTBannerCollectionAdapter.swift")
    for needle in ("restartTimerIfNeeded", "UIAccessibility.isReduceMotionEnabled", "reloadGeneration"):
        require(banner_view, needle, "PTBannerView.swift")

    form = read("PooToolsSource/PToolsForm/PTForm.swift")
    search = read("PooToolsSource/SearchBar/PTSearchBar.swift")
    for needle in ("validationTasks", "generations", "cancel"):
        require(form, needle, "PTForm.swift")
    for needle in ("searchGeneration", "searchTask?.cancel()"):
        require(search, needle, "PTSearchBar.swift")

    image_picker = read("PooToolsSource/ImagePicker/PTImagePicker.swift")
    submission = read("PooToolsSource/PhotoPicker/PTMediaSubmissionCoordinator.swift")
    for needle in ("PTSystemMediaPickerCancellationBox", "withTaskCancellationHandler", "didFinish", "cancel()"):
        require(image_picker, needle, "PTImagePicker.swift")
    for needle in ("withTaskCancellationHandler", "didFinish", "PHImageManager.default().cancelImageRequest", "cancelAll"):
        require(submission, needle, "PTMediaSubmissionCoordinator.swift")

    video = read("PooToolsSource/VideoEditor/VideoConverter.swift")
    live_photo = read("PooToolsSource/LivePhoto/PTLivePhoto.swift")
    for needle in ("assetDuration.isNumeric", "duration.isNumeric", "Double(exportSession.progress)", "progress.isFinite"):
        require(video, needle, "VideoConverter.swift")
    for needle in ("estimatedValue.isFinite", "estimatedValue <= Double(Int.max)", "duration.isNumeric"):
        require(live_photo, needle, "PTLivePhoto.swift")

    media = read("PooToolsSource/MediaViewer/PTMediaBrowserController.swift")
    voice = read("PooToolsSource/MessageKit/PTChatVoiceCell.swift")
    message_state = read("PooToolsSource/MessageKit/PTChatStateTransaction.swift")
    for needle in ("@unchecked Sendable", "pageTabCallback", "commitCurrentPage"):
        require(media, needle, "PTMediaBrowserController.swift")
    for needle in ("progressTask?.cancel()", "audioGeneration", "player.duration.isFinite"):
        require(voice, needle, "PTChatVoiceCell.swift")
    for needle in ("PTChatReadReceipt", "receiptBatch", "authoritative"):
        require(message_state, needle, "PTChatStateTransaction.swift")

    snapshot = read("PooToolsSource/Screenshot/PTSnapShotKitProtocol.swift")
    web_snapshot = read("PooToolsSource/Screenshot/WKWebView+PTSnapShot.swift")
    for needle in ("maximumPixelCount", "pixelCount.isFinite", "withCheckedContinuation"):
        require(snapshot, needle, "PTSnapShotKitProtocol.swift")
    for needle in ("Task.isCancelled", "try await Task.sleep"):
        require(web_snapshot, needle, "WKWebView+PTSnapShot.swift")

    motion = read("PooToolsSource/Motion/PTDeviceMotionSession.swift")
    location = read("PooToolsSource/Location/PTGetGPSData.swift")
    bluetooth = read("PooToolsSource/PToolsBluetooth/PTBluetooth.swift")
    nfc = read("PooToolsSource/NFC/PTNFCToolKit.swift")
    for needle in ("generation", "removeObserver", "samplingTask?.cancel()"):
        require(motion, needle, "PTDeviceMotionSession.swift")
    require(location, "sessionGeneration", "PTGetGPSData.swift")
    for needle in ("generations", "Task.isCancelled", "continuation.onTermination"):
        require(bluetooth, needle, "PTBluetooth.swift")
    for needle in ("PTNFCSessionSendableBox", "Task { @MainActor", "clear()"):
        require(nfc, needle, "PTNFCToolKit.swift")

    vision = read("PooToolsSource/Vision/PTVision.swift")
    qr = read("PooToolsSource/QRCodeScan/PTScanQRController.swift")
    speech = read("PooToolsSource/OSSKit/OSSSpeech.swift")
    for needle in ("Task.detached", "withCheckedThrowingContinuation", "@MainActor"):
        require(vision, needle, "PTVision.swift")
    for needle in ("scanGeneration", "pendingScanResultTask?.cancel()"):
        require(qr, needle, "PTScanQRController.swift")
    for needle in ("_recordingGeneration", "cancelRecording", "audioSession"):
        require(speech, needle, "OSSSpeech.swift")

    performance = read("PooToolsSource/PToolsCore/PTPerformanceBaseline.swift")
    for needle in ("init(from decoder: Decoder)", "samples.filter", "insufficientEvidence", "value.isFinite"):
        require(performance, needle, "PTPerformanceBaseline.swift")

    counts = inventory()
    if counts["uncheckedSendable"] == 0 or counts["taskDetached"] == 0 or counts["checkedContinuations"] == 0:
        fail("async inventory unexpectedly empty")

    print(
        "PASS [PT601_V2_PHASE_E] items=20 animation=weak-proxy-and-generation "
        "media=finite-time-and-cancellable picker=exactly-once "
        "banner=stable-identity inspector=debug-opt-in"
    )
    print(
        "INFO inventory=" + json.dumps(counts, sort_keys=True, separators=(",", ":"))
    )
    print("NOTE: Xcode consumer builds, Archive, device, visual, memory, FPS and runtime evidence remain PENDING_JAX")


if __name__ == "__main__":
    main()
