#!/usr/bin/env python3
"""PT601-V16-002: verify checkout-path-independent manifest semantics."""

from __future__ import annotations

import copy
import importlib.util
import json
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "Scripts/CI"))

from pt601_manifest_normalizer import semantic_hash


def fail(message: str) -> int:
    print(f"FAIL [PT601_V16_PHASE_B] {message}", file=sys.stderr)
    return 1


def blocked(message: str) -> int:
    print(f"BLOCKED_ENV [PT601_V16_PHASE_B] {message}", file=sys.stderr)
    return 78


def load_capture_module():
    path = ROOT / "Scripts/CI/capture_pt601_v1_live_manifest.py"
    spec = importlib.util.spec_from_file_location("pt601_v1_capture", path)
    if spec is None or spec.loader is None:
        raise RuntimeError("cannot load V1 manifest capture module")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def run(relative: str, *arguments: str) -> tuple[int, str]:
    result = subprocess.run(
        [sys.executable, str(ROOT / relative), *arguments],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=False,
    )
    return result.returncode, (result.stdout + result.stderr).strip()


def main() -> int:
    try:
        manifest = json.loads((ROOT / "report/spm/onepass/manifest.json").read_text(encoding="utf-8"))
        freeze = json.loads((ROOT / "Data/pt601-v15-manifest-freeze.json").read_text(encoding="utf-8"))
        normalizer = (ROOT / "Scripts/CI/pt601_manifest_normalizer.py").read_text(encoding="utf-8")
    except (OSError, json.JSONDecodeError) as error:
        return fail(f"manifest input unreadable: {error}")

    if "CHECKOUT_PATH_FIELDS = {(\"packageKind\", \"root\")}" not in normalizer:
        return fail("normalizer does not restrict path replacement to packageKind.root")
    if "sorted(normalized" in normalizer or "sorted(value)" in normalizer:
        return fail("normalizer changes array ordering")

    try:
        capture = load_capture_module()
        relocated = copy.deepcopy(manifest)
        relocated["packageKind"]["root"] = ["/tmp/another-checkout/PTools"]
        if capture.compare(manifest, relocated):
            return fail("different checkout roots are still treated as semantic drift")

        semantic_change = copy.deepcopy(manifest)
        semantic_change["products"][0]["name"] = f"{semantic_change['products'][0]['name']}-changed"
        differences = capture.compare(semantic_change, manifest)
        if not differences or not any("$.products[0].name" in difference for difference in differences):
            return fail("semantic manifest drift does not report its JSON path")
    except (AttributeError, KeyError, RuntimeError, TypeError) as error:
        return fail(f"normalizer regression fixture failed: {error}")

    if freeze.get("manifestSHA256") != semantic_hash(manifest):
        return fail("manifest freeze hash is not the shared semantic hash")
    products = manifest.get("products", [])
    targets = manifest.get("targets", [])
    libraries = {
        item.get("name")
        for item in products
        if isinstance(item, dict) and "library" in (item.get("type") or {})
    }
    if (len(products), len(libraries), len(targets)) != (171, 168, 216):
        return fail("manifest count baseline drifted from 171/168/216")

    for relative in (
        "Scripts/CI/capture_pt601_v1_live_manifest.py",
        "Scripts/CI/capture_pt601_v15_live_manifest.py",
        "Scripts/CI/run_spm_onepass_audit.sh",
        "Scripts/CI/validate_pt601_v15_phase_c.py",
    ):
        try:
            source = (ROOT / relative).read_text(encoding="utf-8")
        except OSError as error:
            return fail(f"normalizer consumer unreadable {relative}: {error}")
        if "pt601_manifest_normalizer" not in source and relative != "Scripts/CI/run_spm_onepass_audit.sh":
            return fail(f"{relative} does not use the shared manifest normalizer")
    audit_source = (ROOT / "Scripts/CI/run_spm_onepass_audit.sh").read_text(encoding="utf-8")
    if "from pt601_manifest_normalizer import semantic_hash" not in audit_source:
        return fail("one-pass provenance does not use the shared semantic hash")

    for relative, label in (
        ("Scripts/CI/capture_pt601_v1_live_manifest.py", "V1"),
        ("Scripts/CI/capture_pt601_v15_live_manifest.py", "V15"),
    ):
        code, output = run(relative, "--snapshot", "report/spm/onepass/manifest.json") if label == "V1" else run(relative)
        if output:
            print(output)
        if code == 78:
            return blocked(f"{label} live manifest toolchain is unavailable")
        if code:
            return fail(f"{label} live manifest comparison failed")

    print("PASS [PT601_V16_PHASE_B] task=PT601-V16-002 checkoutPath=normalized semanticArrays=preserved manifest=171/168/216")
    print("NOTE: consumer, Archive, runtime and device evidence remain PENDING_JAX")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
