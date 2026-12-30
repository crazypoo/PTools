#!/usr/bin/env python3
"""PT601-V16-001: keep portable source checks independent of Apple SDKs."""

from __future__ import annotations

import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def fail(message: str) -> int:
    print(f"FAIL [PT601_V16_PHASE_A] {message}", file=sys.stderr)
    return 1


def blocked(message: str) -> int:
    print(f"BLOCKED_ENV [PT601_V16_PHASE_A] {message}", file=sys.stderr)
    return 78


def main() -> int:
    try:
        safety = (ROOT / ".github/workflows/pt601-v3-safety.yml").read_text(encoding="utf-8")
        release = (ROOT / ".github/workflows/release-validation.yml").read_text(encoding="utf-8")
        gate = (ROOT / "Scripts/CI/validate_pt601_v15_release_gate.py").read_text(encoding="utf-8")
        toolchain = (ROOT / "Scripts/CI/validate_pt601_v15_toolchain.py").read_text(encoding="utf-8")
        phase_b = (ROOT / "Scripts/CI/validate_pt601_v15_phase_b.py").read_text(encoding="utf-8")
    except OSError as error:
        return fail(f"phase input unreadable: {error}")

    if "validate_pt601_release_gate.py --portable-source" not in safety:
        return fail("Ubuntu Safety does not use --portable-source")
    if "validate_pt601_release_gate.py --portable-source" not in release:
        return fail("tag release workflow does not use --portable-source")
    if "validate_pt601_v15_toolchain.py\", \"--apple\"" not in gate:
        return fail("full release gate does not run the Apple toolchain mode")
    if "--portable-source" not in gate or "--require-complete" not in gate:
        return fail("release gate does not expose portable/full mode separation")
    if "--portable" not in toolchain or "--apple" not in toolchain:
        return fail("toolchain preflight has no explicit portable/apple modes")

    fixture_index = phase_b.find("run_structured_evidence_fixture(gate)")
    toolchain_index = phase_b.find('run_script("Scripts/CI/validate_pt601_v15_toolchain.py", "--portable")')
    if fixture_index < 0 or toolchain_index < 0 or fixture_index > toolchain_index:
        return fail("structured negative evidence fixture is not independent of portable toolchain preflight")
    if "xcrun" in safety:
        return fail("Ubuntu Safety workflow directly requires xcrun")

    result = subprocess.run(
        [sys.executable, str(ROOT / "Scripts/CI/validate_pt601_v15_toolchain.py"), "--portable"],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=False,
    )
    output = (result.stdout + result.stderr).strip()
    if output:
        print(output)
    if result.returncode == 78:
        return blocked("portable source tools are unavailable")
    if result.returncode:
        return fail("portable source toolchain mode failed")

    print("PASS [PT601_V16_PHASE_A] task=PT601-V16-001 portableSource=true appleSDK=fullReleaseOnly negativeEvidence=independent")
    print("NOTE: consumer, Archive, runtime and device evidence remain PENDING_JAX")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
