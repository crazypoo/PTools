#!/usr/bin/env python3
"""Fail-closed static contract for PT601-V5-033..043."""

from __future__ import annotations

import json
import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
FIXTURE = ROOT / "Data/pt601-v5-phase-d-fixtures.json"
EXPECTED_IDS = [f"PT601-V5-{number:03d}" for number in range(33, 44)]


def fail(message: str) -> None:
    raise SystemExit(f"FAIL [PT601_V5_PHASE_D] {message}")


def load(path: Path) -> dict:
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (FileNotFoundError, json.JSONDecodeError) as error:
        fail(f"cannot load {path.relative_to(ROOT)}: {error}")
    if not isinstance(value, dict):
        fail(f"{path.relative_to(ROOT)} root must be an object")
    return value


def source_text(relative: str) -> str:
    path = ROOT / relative
    if not path.is_file():
        fail(f"missing source evidence: {relative}")
    return path.read_text(encoding="utf-8")


def main() -> int:
    fixture = load(FIXTURE)
    if fixture.get("schema") != "PT601-V5-Phase-D-Fixture/1":
        fail("fixture schema mismatch")
    if fixture.get("plan") != "PT601-V5-033..043":
        fail("fixture plan mismatch")
    for key in ("runtimeEvidence", "consumerBuildEvidence", "archiveEvidence", "deviceEvidence"):
        if fixture.get(key) != "PENDING_JAX":
            fail(f"{key} must remain PENDING_JAX")

    rows = fixture.get("fixtures")
    if not isinstance(rows, list) or [row.get("id") for row in rows] != EXPECTED_IDS:
        fail("fixture IDs are not the ordered 033..043 range")

    all_text = ""
    for row in rows:
        task_id = row.get("id")
        if row.get("status") not in {"CODE_DONE", "NO_CHANGE_VERIFIED"}:
            fail(f"unsupported status for {task_id}")
        if row.get("staticStatus") != "STATIC_PASS":
            fail(f"{task_id} is not statically complete")
        sources = row.get("source")
        if not isinstance(sources, list) or not sources:
            fail(f"{task_id} has no source evidence")
        combined = "\n".join(source_text(str(source)) for source in sources)
        all_text += "\n" + combined
        for needle in row.get("needles", []):
            if str(needle) not in combined:
                fail(f"{task_id} missing static needle: {needle}")
        for key in ("behaviorTest", "negative", "owner"):
            if not str(row.get(key, "")).strip():
                fail(f"{task_id} has no {key} evidence")

    # Legacy image contexts are allowed only in the explicit PDF/print owners.
    legacy_context = re.compile(
        r"UIGraphics(?:BeginImageContext|GetImageFromCurrentImageContext|EndImageContext)"
    )
    exceptions = {
        "PooToolsSource/PDF/UIImage+PTpdfEX.swift",
        "PooToolsSource/ScreenShot/PTWebViewPrintPageRenderer.swift",
    }
    for path in (ROOT / "PooToolsSource").rglob("*.swift"):
        if path.relative_to(ROOT).as_posix() in exceptions:
            continue
        if legacy_context.search(path.read_text(encoding="utf-8")):
            fail(f"active legacy UIGraphics context remains in {path.relative_to(ROOT)}")

    service = source_text("PooToolsSource/Category/PTVideoThumbnailService.swift")
    if "semaphore.wait" in service or "DispatchSemaphore" in service:
        fail("blocking video thumbnail wait remains")

    if "unsafeBitCast" in source_text("PooToolsSource/Category/PTGIFMetadata.swift"):
        fail("unsafe GIF metadata cast was introduced")
    for path in (
        ROOT / "PooToolsSource/Category/UIImage+PTEX+GIF.swift",
        ROOT / "PooToolsSource/Category/NSImage+PTEX.swift",
    ):
        if "unsafeBitCast" in path.read_text(encoding="utf-8"):
            fail(f"unsafe GIF metadata cast remains in {path.relative_to(ROOT)}")

    for needle in (
        "ptCheckedImagePixelDimensions",
        "UIGraphicsImageRenderer",
        "PTFileTransactionService",
        "PTFileScanService",
        "sourceRevision",
        "ptReadGIFMetadata",
        "PTUIScreenCaptureSubscription",
    ):
        if needle not in all_text:
            fail(f"missing phase behavior marker: {needle}")

    print("PASS [PT601_V5_PHASE_D] tasks=11 foundation-image-media-file-resource")
    print("NOTE: SwiftPM/Xcode execution, Archive, runtime, device and performance evidence remain PENDING_JAX")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
