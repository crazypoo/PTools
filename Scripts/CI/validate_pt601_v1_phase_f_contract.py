#!/usr/bin/env python3
"""Static contract for PT601-V1 phase F and the 6.0.1 release boundary."""

from __future__ import annotations

import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def run(relative: str, *args: str) -> tuple[int, str]:
    result = subprocess.run(
        [sys.executable, str(ROOT / relative), *args],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=False,
    )
    return result.returncode, (result.stdout + result.stderr).strip()


def require_text(path: str, needles: list[str], failures: list[str]) -> None:
    file = ROOT / path
    if not file.is_file():
        failures.append(f"missing {path}")
        return
    text = file.read_text(encoding="utf-8", errors="replace")
    for needle in needles:
        if needle not in text:
            failures.append(f"{path} missing {needle!r}")


def main() -> int:
    failures: list[str] = []
    version = (ROOT / "VERSION").read_text(encoding="utf-8").strip()
    if version != "6.0.1":
        failures.append(f"VERSION must be 6.0.1, got {version!r}")

    required_files = [
        "Data/pt601-v1-status.json",
        "Scripts/CI/generate_pt601_v1_status.py",
        "Scripts/CI/validate_pt601_v1_status_ledger.py",
        "Scripts/CI/capture_pt601_v1_live_manifest.py",
        "Scripts/CI/generate_pt601_v1_baseline.py",
        "docs/PT601/PT601_V1_TRACKING.md",
        "docs/PT601/PT601_V1_PHASE_F_STATUS.md",
        "docs/guides/PTLAYOUT_6_0_1_CONSTRAINT_LAYOUT_GUIDE.md",
        "docs/guides/PTLAYOUT_6_0_1_DEMO_CATALOG.md",
    ]
    for relative in required_files:
        if not (ROOT / relative).is_file():
            failures.append(f"missing phase F artifact: {relative}")

    status_code, status_output = run("Scripts/CI/validate_pt601_v1_status_ledger.py")
    if status_code != 0:
        failures.append("status ledger: " + (status_output.splitlines()[-1] if status_output else "failed"))

    require_text(
        "Scripts/CI/capture_pt601_v1_live_manifest.py",
        ["pt6_swift_package dump-package", "comparison", "FAIL [PT601_V1_LIVE_MANIFEST]"],
        failures,
    )
    require_text(
        "Scripts/CI/generate_pt601_v1_baseline.py",
        ["rglob(\"*\")", "sourceInputsDigest", "PT6_SWIFTPM_ROOT"],
        failures,
    )
    require_text(
        "docs/guides/PTLAYOUT_567_COMPATIBILITY.md",
        ["历史", "PTLAYOUT_6_0_1_CONSTRAINT_LAYOUT_GUIDE.md"],
        failures,
    )
    require_text(
        "docs/guides/PTLAYOUT_DEMO_CATALOG_567.md",
        ["历史", "PTLAYOUT_6_0_1_DEMO_CATALOG.md"],
        failures,
    )
    require_text("README.md", ["当前版本为 `6.0.1`", "PT601-V1"], failures)
    require_text("ROADMAP.md", ["当前代码基线：`6.0.1`"], failures)
    require_text("CHANGELOG.md", ["## 6.0.1", "PT601-V1-001～128"], failures)
    require_text("RELEASE.md", ["## 6.0.1"], failures)
    require_text(
        "Scripts/CI/validate_pt6_v6_contract.py",
        ["current_version !=", "current_version"],
        failures,
    )
    require_text(
        ".github/workflows/ptools-governance.yml",
        ["capture_pt601_v1_live_manifest.py", "validate_pt601_v1_phase_f_contract.py"],
        failures,
    )
    require_text(
        "Scripts/CI/quality_gate.sh",
        ["host-test", "PENDING_JAX", "blocked_env"],
        failures,
    )

    if failures:
        for failure in failures:
            print(f"FAIL [PT601_V1_PHASE_F] {failure}")
        return 1
    print(
        "PASS [PT601_V1_PHASE_F] "
        "ledger=128 docs=canonical live-manifest=fail-on-drift provenance=source-digest "
        "runtime=PENDING_JAX"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
