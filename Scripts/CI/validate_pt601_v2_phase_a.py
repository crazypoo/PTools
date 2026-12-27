#!/usr/bin/env python3
"""Static implementation gate for PT601-V2 Phase A.

This gate checks source ownership and synthetic fixture coverage. It explicitly
does not claim consumer builds, archives, or device evidence.
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def main() -> int:
    failures: list[str] = []

    def require(path: str, needles: list[str], label: str) -> None:
        source = (ROOT / path).read_text(encoding="utf-8")
        for needle in needles:
            if needle not in source:
                failures.append(f"{label}: missing {needle}")

    portal = (ROOT / "PooToolsSource/PToolsHTTPFilePortal/PTHTTPFilePortal.swift").read_text(encoding="utf-8")
    if "list.innerHTML" in portal or "x.name+'</a>" in portal:
        failures.append("FilePortal still interpolates file metadata into HTML")
    for marker in ("textContent", "replaceChildren", "Content-Security-Policy", "Cache-Control", "window.history.replaceState", "bootstrapCookieToken"):
        if marker not in portal:
            failures.append(f"FilePortal missing {marker}")
    if portal.count("authorized(request, allowQueryBootstrap: true)") != 1:
        failures.append("query-token authorization is enabled on more than the index route")
    if "constantTimeEqual(queryToken, configuredToken)" not in portal:
        failures.append("query-token cookie bootstrap is not bound to the configured session")
    if "scalar.value == 0x2D" not in portal or "scalar.value == 0x5F" not in portal:
        failures.append("portal token cookie-safe alphabet is not bounded")

    network = (ROOT / "PooToolsSource/NetWork/NetworkTypes.swift").read_text(encoding="utf-8")
    if ".union(normalizedControls)" not in network or ".subtracting(protectedHeaders)" not in network:
        failures.append("network protected-header subtraction is not applied after controls")
    for marker in ("Length-prefix", "public var digest", "redactedCanonicalRepresentation", "bodyDigest", "headersDigest"):
        if marker not in network:
            failures.append(f"network identity missing {marker}")
    request_key = re.search(r"public struct RequestKey.*", network, re.DOTALL)
    if not request_key or "identity.bodyDigest" not in request_key.group(0) or "identity.headersDigest" not in request_key.group(0):
        failures.append("RequestKey does not consume one-way body/header digests")

    picker = (ROOT / "PooToolsSource/Picker/PTBasePickerView.swift").read_text(encoding="utf-8")
    metrics = (ROOT / "PooToolsSource/Picker/PTTreePickerLayoutMetrics.swift").read_text(encoding="utf-8")
    if "private var metricsKey: PTTreePickerMetricsKey?" not in picker:
        failures.append("TreePicker metrics key is not typed")
    if "String(Int(width * 100))" in picker or "String(Int(visibleHeight * 100))" in picker:
        failures.append("TreePicker still converts unsanitized CGFloat values to Int")
    # The current picker allocator samples a bounded text neighbourhood rather
    # than materialising a target-count array.  Keep the contract tied to the
    # live ownership markers instead of reviving the retired targetCount name.
    for marker in ("safeSampleLimit", "sampledTexts", "maximumRowHeight", "columnWidths = allocated.map { $0.isFinite ? max(0, $0) : 0 }"):
        if marker not in picker:
            failures.append(f"TreePicker missing {marker}")
    for marker in ("struct PTTreePickerMetricsKey", "static func quantized", "safeAvailable", "spacingProduct.isFinite"):
        if marker not in metrics:
            failures.append(f"TreePicker metrics helper missing {marker}")

    integer = (ROOT / "PooToolsSource/Category/Int+PTEX.swift").read_text(encoding="utf-8")
    floating = (ROOT / "PooToolsSource/Category/Float+PTEX.swift").read_text(encoding="utf-8")
    for marker in ("guard self > 0", "Int.random(in: lower..<upper)", "guard self > 0 else { return }"):
        if marker not in integer:
            failures.append(f"integer boundary guard missing {marker}")
    for marker in ("guard isFinite, self > 0", "roundedSeconds", "value >= Double(Int.max)", "factor.isFinite"):
        if marker not in floating:
            failures.append(f"floating boundary guard missing {marker}")

    image = (ROOT / "PooToolsSource/Category/UIImage+PTEX.swift").read_text(encoding="utf-8")
    for marker in ("context.width", "context.height", "context.bytesPerRow", "isPremultiplied", "self.draw(in:"):
        if marker not in image:
            failures.append(f"image pixel boundary missing {marker}")
    if "Int(point.y * size.width + point.x) * 4" in image:
        failures.append("image pixel lookup still uses the old point-size offset")

    scroll = (ROOT / "PooToolsSource/Category/UIScrollView+PTEX.swift").read_text(encoding="utf-8")
    snapshot_engine = (ROOT / "PooToolsSource/ScreenShot/UIScrollView+PTSnapShot.swift").read_text(encoding="utf-8")
    snapshot_contract = f"{scroll}\n{snapshot_engine}"
    for marker in ("pt_scrollAsyncSnapshot", "pt_renderFullSnapshot", "PTSnapshotOperationRegistry"):
        if marker not in snapshot_contract:
            failures.append(f"scroll snapshot missing {marker}")
    for marker in ("UIGraphicsBeginImageContext", "UIGraphicsEndImageContext", "maxIndex: page)"):
        if marker in snapshot_contract:
            failures.append(f"scroll snapshot retains retired marker {marker}")

    speed = (ROOT / "PooToolsSource/SpeedPanel/PTSpeedPanel.swift").read_text(encoding="utf-8")
    for marker in ("viewConfig: PTSpeedPanelConfig =", "tickLabels", "1.0 / 60.0", "didMoveToWindow"):
        if marker not in speed:
            failures.append(f"SpeedPanel missing {marker}")
    if "0.005" in speed or "viewConfig : PTSpeedPanelConfig!" in speed:
        failures.append("SpeedPanel still has IUO/200Hz timer configuration")

    wave = (ROOT / "PooToolsSource/Animation/PTWaterWaveView.swift").read_text(encoding="utf-8")
    for marker in ("private var displayLink: CADisplayLink?", "stopDisplayLink()", "let link = CADisplayLink", "waveWidth.isFinite"):
        if marker not in wave:
            failures.append(f"WaterWave missing {marker}")

    size = (ROOT / "PooToolsSource/Category/CGSize+PTEX.swift").read_text(encoding="utf-8")
    for marker in ("requiresSecureCoding = true", "decodeObject(of: [NSValue.self]", "NSKeyedArchiver(requiringSecureCoding: true)"):
        if marker not in size:
            failures.append(f"CGSize archive missing {marker}")
    if "requiringSecureCoding: false" in size or "try? NSKeyedArchiver" in size:
        failures.append("CGSize archive still has unsafe or swallowed-error path")

    fixture_path = ROOT / "Data/pt601-v2-phase-a-fixtures.json"
    if not fixture_path.is_file():
        failures.append("phase A synthetic fixture file is missing")
    else:
        payload = json.loads(fixture_path.read_text(encoding="utf-8"))
        expected = {f"PT601-V2-{index:03d}" for index in range(1, 17)}
        actual = {case.get("id") for case in payload.get("cases", [])}
        if payload.get("syntheticOnly") is not True or actual != expected:
            failures.append("phase A fixture matrix does not exactly cover PT601-V2-001..016")

    if failures:
        for failure in failures:
            print(f"FAIL [PT601_V2_PHASE_A] {failure}", file=sys.stderr)
        return 1
    print("PASS [PT601_V2_PHASE_A] portal=closed identity=digested picker=bounded image=bounded scroll=bounded timer=owned fixtures=16")
    print("NOTE: Xcode consumer builds, Archive, device and visual/performance evidence remain PENDING_JAX")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
