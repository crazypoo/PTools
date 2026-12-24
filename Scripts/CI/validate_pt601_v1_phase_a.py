#!/usr/bin/env python3
"""Static contract for PT601-V1 Phase A.

This gate intentionally checks source and manifest ownership only.  It does not
claim an Xcode, consumer, Archive, or device result.
"""

from __future__ import annotations

import json
import re
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def fail(message: str, failures: list[str]) -> None:
    failures.append(message)


def main() -> int:
    failures: list[str] = []
    portal = (ROOT / "PooToolsSource/PToolsHTTPFilePortal/PTHTTPFilePortal.swift").read_text(encoding="utf-8")
    package = (ROOT / "Package.swift").read_text(encoding="utf-8")
    overlay = (ROOT / "PooToolsSource/Overlay/PTOverlayPresentation.swift").read_text(encoding="utf-8")
    studio = (ROOT / "PooToolsSource/DebugStudioBridge/PTStudioDiagnosticAgent.swift").read_text(encoding="utf-8")
    audio = (ROOT / "PooToolsSource/PToolsAudio/PTAudio.swift").read_text(encoding="utf-8")

    if "UInt8(left.count ^ right.count)" in portal:
        fail("HTTP token comparator still narrows length XOR to UInt8", failures)
    auth = re.search(r"private func authorized\(.*?(?=\n    private func safeURL)", portal, re.DOTALL)
    if not auth:
        fail("authorized(_:allowQueryBootstrap:) is missing", failures)
    else:
        body = auth.group(0)
        if body.find("isValidSessionToken(candidate)") > body.find("constantTimeEqual(candidate, sessionToken)"):
            fail("HTTP authorization compares before validating candidate", failures)
        if body.count("allowQueryBootstrap ? request.query[\"token\"] : nil") != 1:
            fail("HTTP query bootstrap token contract changed unexpectedly", failures)
    if portal.count('authorized(request, allowQueryBootstrap: true)') != 1:
        fail("only the index route may enable query-token bootstrap", failures)
    if "HttpOnly; SameSite=Strict" not in portal:
        fail("portal bootstrap cookie is missing HttpOnly/SameSite=Strict", failures)
    if "symlinkPolicy: .deny" not in portal or "replaceItemAt" not in portal or "options: .atomic" not in portal:
        fail("portal path/symlink/atomic-upload safeguards are incomplete", failures)
    if "maximumByteCount" not in portal or "maximumLifetime" not in portal:
        fail("portal token budget is not explicit", failures)

    input_target = re.search(r'name: "PooToolsInput".*?\]\),', package)
    if not input_target or "PhoneNumberKit" in input_target.group(0):
        fail("PooToolsInput still forces PhoneNumberKit", failures)
    ptools_target = re.search(r'name: "ptools".*?\n        \),\n        // English:', package, re.DOTALL)
    if not ptools_target or "IQKeyboardManagerSwift" in ptools_target.group(0):
        fail("ptools still forces IQKeyboardManagerSwift", failures)
    if 'package(url: "https://github.com/apple/swift-protobuf.git"' in package:
        fail("unused swift-protobuf package declaration remains", failures)
    if 'package(url: "https://github.com/SnapKit/SnapKit.git"' not in package:
        fail("SnapKit package declaration was removed", failures)
    if "SnapKit" not in ptools_target.group(0):
        fail("ptools no longer owns its existing SnapKit dependency", failures)

    if "import PToolsUIFoundation" not in overlay or "PTUIKitSceneResolver.connectedWindowScenes()" not in overlay:
        fail("Overlay does not use the narrow scene owner", failures)
    if "import ptools" in overlay:
        fail("Overlay still imports the umbrella ptools target", failures)
    if "import PToolsUIFoundation" not in studio or "PTUIKitSceneResolver.connectedWindowScenes()" not in studio:
        fail("DebugStudioBridge does not use the narrow scene owner", failures)
    if "import ptools" in studio:
        fail("DebugStudioBridge still imports the umbrella ptools target", failures)
    if 'dependencies: ["PToolsAudio"' in package and '"PToolsLogging"' not in re.search(r'name: "PToolsAudio".*?\n        \),', package, re.DOTALL).group(0):
        fail("PToolsAudio has no direct PToolsLogging dependency", failures)
    if "import PToolsLogging" not in audio or audio.count("PTLogger.error") != 2:
        fail("PToolsAudio error callbacks do not use the shared logger", failures)
    if "PTNSLogConsole" in audio:
        fail("PToolsAudio still references umbrella logging", failures)

    baseline = ROOT / "Data/pt601-v1-baseline.json"
    if not baseline.is_file():
        fail("PT601 V1 baseline is missing", failures)
    else:
        payload = json.loads(baseline.read_text(encoding="utf-8"))
        if payload.get("plan") != "PT601-V1-001..128":
            fail("PT601 V1 baseline plan identifier is incorrect", failures)
        if payload.get("protectedTagRevision") != "4eb621ff583cb9ffb6f12a5a605ef81a31e18888":
            fail("6.0.0 protected tag revision changed", failures)

    audit = subprocess.run(
        [sys.executable, "Scripts/CI/audit_spm_symbol_ownership.py", "--strict"],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=False,
    )
    if audit.returncode != 0 or not re.search(r"open=0\s*$", audit.stdout.strip()):
        fail("strict SwiftPM symbol ownership audit is not closed", failures)

    if failures:
        for failure in failures:
            print(f"FAIL [PT601_V1_PHASE_A] {failure}", file=sys.stderr)
        return 1
    print("PASS [PT601_V1_PHASE_A] portal=closed optional-deps=closed scene-owner=closed audio-logging=closed ownership=open=0")
    print("NOTE: Xcode, consumer, Archive and device evidence remain PENDING_JAX")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
