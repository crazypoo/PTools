#!/usr/bin/env python3
"""Fail-closed static gate for PT601-V3 Phase B (027..030)."""

from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
FIXTURE = ROOT / "Data/pt601-v3-phase-b-fixtures.json"
EXPECTED_IDS = [f"PT601-V3-{number:03d}" for number in range(27, 31)]


def fail(message: str) -> "NoReturn":
    print(f"FAIL [PT601_V3_PHASE_B] {message}", file=sys.stderr)
    raise SystemExit(1)


def read(relative: str) -> str:
    path = ROOT / relative
    if not path.is_file():
        fail(f"missing source {relative}")
    return path.read_text(encoding="utf-8")


def require(text: str, needle: str, owner: str) -> None:
    if needle not in text:
        fail(f"missing {needle!r} in {owner}")


def require_any(text: str, needles: tuple[str, ...], owner: str) -> None:
    if not any(needle in text for needle in needles):
        fail(f"missing one of {needles!r} in {owner}")


def require_absent(text: str, needle: str, owner: str) -> None:
    if needle in text:
        fail(f"forbidden {needle!r} remains in {owner}")


def run_dependency_gate() -> None:
    result = subprocess.run(
        [sys.executable, "Scripts/CI/validate_pt601_v3_dependency_contract.py"],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=False,
    )
    if result.stdout:
        print(result.stdout, end="")
    if result.returncode == 78:
        detail = (result.stderr or result.stdout).strip()
        print(f"BLOCKED_ENV [PT601_V3_PHASE_B] dependency contract blocked: {detail}", file=sys.stderr)
        raise SystemExit(78)
    if result.returncode:
        detail = (result.stderr or result.stdout).strip().splitlines()[-1:]
        fail(f"dependency contract failed: {' '.join(detail)}")


def main() -> int:
    try:
        fixture = json.loads(FIXTURE.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        fail(f"cannot read phase-B fixture: {error}")

    if fixture.get("schema") != "PT601-V3-Phase-B-Fixture/1":
        fail("fixture schema mismatch")
    entries = fixture.get("fixtures", [])
    if [item.get("id") for item in entries] != EXPECTED_IDS:
        fail("fixture IDs are not the ordered 027-030 range")
    if len(entries) != len(set(item.get("id") for item in entries)):
        fail("fixture IDs are duplicated")
    for evidence_key in ("runtimeEvidence", "consumerBuildEvidence", "archiveEvidence", "deviceEvidence"):
        if fixture.get(evidence_key) != "PENDING_JAX":
            fail(f"{evidence_key} must remain explicitly PENDING_JAX")
    for item in entries:
        if item.get("status") not in {"CODE_DONE", "NO_CHANGE_VERIFIED"}:
            fail(f"unsupported status for {item.get('id')}")
        for source in item.get("source", []):
            if not (ROOT / source).exists():
                fail(f"{item.get('id')} references missing source {source}")

    workflow = read(".github/workflows/pt601-v3-safety.yml")
    for phase in "abcde":
        require(workflow, f"validate_pt601_v2_phase_{phase}.py", "pt601-v3-safety.yml")
    if "- name: Validate PT601-V2 Phase F" in workflow or "run: python3 Scripts/CI/validate_pt601_v2_phase_f.py" in workflow:
        fail("historical V2 Phase F is still an active Safety step")
    require(workflow, "validate_pt601_v3_phase_b.py", "pt601-v3-safety.yml")
    require_any(
        workflow,
        ("validate_pt601_release_gate.py --portable-source", "validate_pt601_release_gate.py --source-only"),
        "pt601-v3-safety.yml",
    )
    require(workflow, "paths:", "pt601-v3-safety.yml")

    quality_gate = read("Scripts/CI/quality_gate.sh")
    require(quality_gate, "pt601)", "quality_gate.sh")
    require(quality_gate, "for phase in a b c d e", "quality_gate.sh")
    require(quality_gate, "validate_pt601_v2_phase_${phase}.py", "quality_gate.sh")
    require(quality_gate, "validate_pt601_v3_phase_b.py", "quality_gate.sh")
    require_any(
        quality_gate,
        ("validate_pt601_release_gate.py --portable-source", "validate_pt601_release_gate.py --source-only"),
        "quality_gate.sh",
    )
    require(read("Scripts/CI/quality_gates.yml"), "PT601_V3", "quality_gates.yml")

    image = read("PooToolsSource/Category/UIImage+PTEX.swift")
    require(image, "struct PTGIFDecodeConfiguration", "UIImage+PTEX.swift")
    require(image, "configuration: PTGIFDecodeConfiguration = .default", "UIImage+PTEX.swift")
    require(image, "configuration.boundedMaxFrameCount", "UIImage+PTEX.swift")
    require_absent(image, "#if POOTOOLS_IMAGEEDITOR", "UIImage+PTEX.swift")
    require_absent(image, "PTImageEditorConfig", "UIImage+PTEX.swift")
    picker = read("PooToolsSource/PhotoPicker/PTMediaSubmissionCoordinator.swift")
    require(picker, "selectionOptions.gifDecodeConfiguration", "PTMediaSubmissionCoordinator.swift")
    editor_config = read("PooToolsSource/ImageEditor/PTImageEditorConfig.swift")
    require(editor_config, "var gifDecodeConfiguration: PTGIFDecodeConfiguration", "PTImageEditorConfig.swift")
    editor_controller = read("PooToolsSource/ImageEditor/PTEditImageViewController.swift")
    require(editor_controller, "selectionOptions.gifDecodeConfiguration = PTImageEditorConfig.share.gifDecodeConfiguration", "PTEditImageViewController.swift")

    legacy_sources = "\n".join(
        path.read_text(encoding="utf-8", errors="replace")
        for root in (ROOT / "PooToolsSource", ROOT / "PooTools")
        for path in sorted(root.rglob("*.swift"))
    )
    for legacy in ("getImgePointColor", "scrolToLeftAnimation", "pt_SDWebImage", "addGloableRouter"):
        require_absent(legacy_sources, legacy, "active PTools/Demo Swift sources")

    run_dependency_gate()
    print("PASS [PT601_V3_PHASE_B] items=4 workflow=v2-a-e-plus-v3-gate gif=injected optional-deps=host-owned")
    print("NOTE: SwiftPM consumer build, link, Archive, device and runtime evidence remain PENDING_JAX")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
