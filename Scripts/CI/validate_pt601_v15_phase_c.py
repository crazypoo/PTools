#!/usr/bin/env python3
"""Final static handoff gate for PT601-V15 Phase C (008)."""

from __future__ import annotations

import hashlib
import json
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "Scripts/CI"))

from pt601_manifest_normalizer import semantic_hash
PROTECTED_TAG = "4eb621ff583cb9ffb6f12a5a605ef81a31e18888"
BASELINE_SHA = "0fd042b7ae91a11a42279bf56c766b6094efd031"
BASELINE_TREE = "aaf7d5ae9f4f6c6980686afa8f6e5dddf439a3d1"


def fail(message: str) -> int:
    print(f"FAIL [PT601_V15_PHASE_C] {message}", file=sys.stderr)
    return 1


def load(relative: str) -> dict:
    try:
        value = json.loads((ROOT / relative).read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise RuntimeError(f"{relative}: {error}") from error
    if not isinstance(value, dict):
        raise RuntimeError(f"{relative}: root is not an object")
    return value


def git(*args: str) -> tuple[int, str]:
    result = subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True, check=False)
    return result.returncode, (result.stdout + result.stderr).strip()


def main() -> int:
    try:
        ledger = load("Data/pt601-v15-task-ledger.json")
        regression = load("Data/pt601-v15-regression-evidence.json")
        freeze = load("Data/pt601-v15-manifest-freeze.json")
        manifest = load("report/spm/onepass/manifest.json")
        provenance = load("report/spm/onepass/manifest.provenance.json")
        version = (ROOT / "VERSION").read_text(encoding="utf-8").strip()
        workflow = (ROOT / ".github/workflows/pt601-v3-safety.yml").read_text(encoding="utf-8")
    except (OSError, RuntimeError) as error:
        return fail(f"final handoff input unreadable: {error}")

    if ledger.get("schema") != "PT601-V15-Task-Ledger/1" or ledger.get("plan") != "PT601-V15-001..008":
        return fail("V15 ledger schema or plan boundary is invalid")
    if version != "6.0.1":
        return fail(f"VERSION changed unexpectedly: {version}")
    if ledger.get("protectedTag") != PROTECTED_TAG:
        return fail("protected 6.0.0 tag contract changed")
    if ledger.get("basedOn", {}).get("sha") != BASELINE_SHA or ledger.get("basedOn", {}).get("tree") != BASELINE_TREE:
        return fail("V15 baseline does not bind the current V14 candidate")
    tag_code, tag_output = git("rev-parse", "6.0.0^{}")
    if tag_code != 0 or tag_output != PROTECTED_TAG:
        return fail("protected 6.0.0 tag is not immutable")

    tasks = ledger.get("tasks", [])
    expected_ids = [f"PT601-V15-{number:03d}" for number in range(1, 9)]
    if [task.get("id") for task in tasks] != expected_ids:
        return fail("V15 task IDs are incomplete or out of order")
    if any(task.get("sourceStatus") not in {"CODE_DONE", "NO_CHANGE_VERIFIED"} for task in tasks):
        return fail("a V15 source task is still open")
    if any(task.get("staticStatus") != "PASS" for task in tasks):
        return fail("a V15 static task is not PASS")
    for task in tasks:
        for key in ("consumerStatus", "archiveStatus", "runtimeStatus", "deviceStatus"):
            if task.get(key) != "PENDING_JAX":
                return fail(f"{task.get('id')} inferred external validation in {key}")

    if regression.get("schema") != "PT601-V15-Regression-Evidence/1":
        return fail("V15 regression evidence schema mismatch")
    external = regression.get("externalValidation", {})
    if set(external) != {"consumer", "archive", "runtime", "device"}:
        return fail("V15 regression evidence external keys are incomplete")
    if any(value != "PENDING_JAX" for value in external.values()):
        return fail("V15 regression evidence must not claim external validation")
    if regression.get("tagPolicy") != "JAX_DECIDES":
        return fail("tag policy is not JAX_DECIDES")

    for relative in (
        "Data/pt601-v12-task-ledger.json",
        "Data/pt601-v13-task-ledger.json",
        "Data/pt601-v14-task-ledger.json",
    ):
        tracked_result = subprocess.run(
            ["git", "show", f"HEAD:{relative}"],
            cwd=ROOT,
            capture_output=True,
            text=True,
            check=False,
        )
        code, tracked = tracked_result.returncode, tracked_result.stdout
        try:
            current = (ROOT / relative).read_text(encoding="utf-8")
        except OSError as error:
            return fail(f"historical ledger unreadable: {error}")
        if code != 0 or tracked != current:
            return fail(f"historical ledger was modified: {relative}")

    products = manifest.get("products", [])
    targets = manifest.get("targets", [])
    libraries = {
        str(item.get("name"))
        for item in products
        if isinstance(item, dict) and "library" in (item.get("type") or {})
    }
    product_names = {str(item.get("name")) for item in products if isinstance(item, dict)}
    if (len(products), len(libraries), len(targets)) != (171, 168, 216):
        return fail("committed manifest is not the live 171/168/216 freeze")
    for name in freeze.get("requiredLibraryProducts", []):
        if name not in libraries:
            return fail(f"committed manifest is missing required library product: {name}")
    for name in freeze.get("forbiddenProducts", []):
        if name in product_names:
            return fail(f"committed manifest contains forbidden product: {name}")
    if provenance.get("manifestSHA256") != semantic_hash(manifest):
        return fail("manifest provenance semantic hash does not match the committed report")
    if provenance.get("productCount") != 171 or provenance.get("targetCount") != 216:
        return fail("manifest provenance counts are stale")

    if "- name: Validate PT601-V2 Phase F" in workflow or "run: python3 Scripts/CI/validate_pt601_v2_phase_f.py" in workflow:
        return fail("old Phase F is active in current Safety")
    for relative in (
        "Scripts/CI/validate_pt601_v15_phase_a.py",
        "Scripts/CI/validate_pt601_v15_phase_b.py",
        "Scripts/CI/validate_pt601_v15_phase_c.py",
        "Scripts/CI/validate_pt601_v15_release_gate.py",
        "Scripts/CI/pt601_v15_provenance.py",
        "Scripts/CI/validate_pt601_v15_external_evidence.py",
        "Scripts/CI/capture_pt601_v15_live_manifest.py",
        ".github/workflows/release-validation.yml",
    ):
        if not (ROOT / relative).is_file():
            return fail(f"final handoff asset is missing: {relative}")

    podfile = (ROOT / "Podfile").read_text(encoding="utf-8") if (ROOT / "Podfile").is_file() else ""
    if any(line.lstrip().startswith(("pod 'PTools", 'pod "PTools', "pod 'PooTools", 'pod "PooTools'))
           for line in podfile.splitlines() if not line.lstrip().startswith("#")):
        return fail("PTools/PooTools remains declared as a CocoaPods dependency")
    lockfile = (ROOT / "Podfile.lock").read_text(encoding="utf-8") if (ROOT / "Podfile.lock").is_file() else ""
    if any("PTools/" in line or "PooTools/" in line for line in lockfile.splitlines()):
        return fail("Podfile.lock still contains a PTools/PooTools pod entry")
    tracked_code, tracked_paths = git("ls-files")
    if tracked_code != 0:
        return fail("cannot inspect tracked files")
    if any("KakaJSON" in path or "SmartCodable" in path for path in tracked_paths.splitlines()):
        return fail("retired KakaJSON/SmartCodable source remains tracked")

    diff_code, _ = git("diff", "--check")
    if diff_code:
        return fail("git diff --check failed")

    print("PASS [PT601_V15_PHASE_C] tasks=1 sourceClosed=8 historicalLedgers=immutable manifest=171/168/216 ptoolsSPMOnly=true external=PENDING_JAX")
    print("NOTE: final consumer, Archive, runtime, device and release-tag decisions remain with Jax")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
