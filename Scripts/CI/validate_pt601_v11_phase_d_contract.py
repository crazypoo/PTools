#!/usr/bin/env python3
"""Static contracts for PT601-V11 Phase D legacy/media/lifecycle work."""

from __future__ import annotations

import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def fail(message: str) -> int:
    print(f"FAIL [PT601_V11_PHASE_D] {message}", file=sys.stderr)
    return 1


def read(relative: str) -> str:
    return (ROOT / relative).read_text(encoding="utf-8")


def main() -> int:
    try:
        camera = read("PooToolsSource/Category/AVCaptureDevice+PTEX.swift")
        collector = read("PooToolsSource/C7Collector/C7CollectorVideo.swift")
        contacts = read("PooToolsSource/Contact/PTContact.swift")
        database = read("PooToolsSource/PToolsDatabase/PTDatabase.swift")
        data = read("PooToolsSource/Category/Data+PTEX.swift")
        banner = read("PooToolsSource/ScrollBanner/PTBannerMediaManager.swift")
        fps = read("PooToolsSource/DebugPerformance/PTFPSTool.swift")
        spring = read("PooToolsSource/DevMask/SpringMotionView-iOS.swift")
        wave = read("PooToolsSource/Animation/PTWaterWaveView.swift")
        instruction = read("PooToolsSource/Instructions/PTInstructionCoordinator.swift")
        notification = read("PooToolsSource/NotificationPermission/PTPermissionNotification.swift")
        integrity = read("PooToolsSource/PToolsAppIntegrity/PTAppIntegrity.swift")
        photo = read("PooToolsSource/Category/PHAsset+PTEX.swift")
        documents = read("PooToolsSource/PToolsDocuments/PTDocuments.swift")
        pdf = read("PooToolsSource/PDF/PTPDFManager.swift")
        view_pdf = read("PooToolsSource/PDF/PTViewToPDF.swift")
    except OSError as error:
        return fail(str(error))

    for needle in (
        "preferredSize.width.isFinite",
        "preferredSize.height.isFinite",
        "preferredSize.width > 0",
        "preferredSize.height > 0",
        "preferredSize.width <= CGFloat(Int32.max)",
        "guard preferredFps > 0",
        "defer { unlockForConfiguration() }",
    ):
        if needle not in camera:
            return fail(f"camera safety contract missing {needle}")

    if "public var player: AVPlayer!" in collector or "public var videoOutput: AVPlayerItemVideoOutput!" in collector:
        return fail("C7CollectorVideo still exposes IUO media state")
    for needle in ("C7CollectorVideoDisplayLinkProxy", "private weak var attachedItem", "attachedItem.remove(videoOutput)", "displayLink?.invalidate()"):
        if needle not in collector:
            return fail(f"C7CollectorVideo ownership contract missing {needle}")

    for needle in ("CNContactImageDataAvailableKey", "CNContactThumbnailImageDataKey", "contact.isKeyAvailable", "Contacts access was denied or restricted", "OSAllocatedUnfairLock"):
        if needle not in contacts:
            return fail(f"contact field/error contract missing {needle}")
    if "Array(NSOrderedSet" in contacts:
        return fail("contact key de-duplication still relies on Foundation bridging")

    for needle in ("value.isFinite", "Double(Int64.min)", "upperExclusive", "DatabaseError.invalidValue"):
        if needle not in database:
            return fail(f"database scalar boundary contract missing {needle}")

    for needle in ("GIF87a", "GIF89a", "RIFF", "WEBP", "url.isFileURL", "read(upToCount: 64)"):
        if needle not in data:
            return fail(f"image signature/local-prefix contract missing {needle}")
    if "Data(contentsOf: url)" in data:
        return fail("image URL helper still performs unbounded synchronous Data(contentsOf:)")

    for needle in ("playbackGeneration", "currentItem", "self.player === player", "self.currentItem === item"):
        if needle not in banner:
            return fail(f"banner playback generation contract missing {needle}")
    if "sublayers?.removeAll" in banner:
        return fail("banner attach still removes host-owned layers")

    if any("CADisplayLink(target: self" in value for value in (fps, spring, wave, instruction)):
        return fail("a Phase D display link still retains its owner directly")
    for value, needles in (
        (fps, ("PTFPSDisplayLinkProxy", "displayLink?.invalidate()", "displayLink = nil")),
        (spring, ("SpringMotionDisplayLinkProxy", "stopMotion()", "willMove(toWindow")),
        (wave, ("PTWaterWaveDisplayLinkProxy", "stopDisplayLink()", "didMoveToWindow")),
        (instruction, ("PTInstructionDisplayLinkProxy", "stopTracking()", "didDisconnect")),
    ):
        if any(needle not in value for needle in needles):
            return fail(f"display-link lifecycle contract missing one of {needles!r}")

    for needle in ("authorizationGeneration", "generation == authorizationGeneration", "makeCompletionOnce"):
        if needle not in notification:
            return fail(f"notification permission generation contract missing {needle}")

    for needle in ("removeKey(ifEquals", "keyGenerationEpoch", "guard epoch == keyGenerationEpoch"):
        if needle not in integrity:
            return fail(f"AppIntegrity epoch/CAS contract missing {needle}")

    for needle in (
        "PTPHAssetExportRegistry",
        "PTPHAssetExportOperation",
        "operation(for id: UUID)",
        "registry.complete(operation.id",
        "progressTask?.cancel()",
    ):
        if needle not in photo:
            return fail(f"PhotoKit export owner contract missing {needle}")
    if "exportTask?.cancel() // 停止之前的任务" in photo:
        return fail("PhotoKit export still cancels a shared task when a new request starts")

    for needle in ("contexts: [ObjectIdentifier: Context]", "presentationControllerDidDismiss", "contexts.removeValue", "startAccessingSecurityScopedResource", "stopAccessingSecurityScopedResource"):
        if needle not in documents:
            return fail(f"DocumentPicker/security-scope lifecycle contract missing {needle}")
    for needle in ("ptWritePDFAtomically", "temporaryURL", "defer { try? FileManager.default.removeItem(at: temporaryURL) }"):
        if needle not in pdf:
            return fail(f"PDF atomic temporary-owner contract missing {needle}")
    for needle in ("removeGeneratedPDF", "FileManager.default.removeItem(at: fileURL)"):
        if needle not in view_pdf:
            return fail(f"view-to-PDF temporary owner contract missing {needle}")

    print("PASS [PT601_V11_PHASE_D] camera=bounds collector=owned-item contact=typed-denial database=scalar-safe image=bounded-signature banner=generation-fenced display-links=weak-and-stoppable notification=generation-fenced integrity=epoch-cas photo-export=per-request documents=balanced-pdf=atomic")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
