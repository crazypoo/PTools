#!/usr/bin/env python3
"""PT601-V17-002: keep live manifest exit statuses semantically classified."""

from __future__ import annotations

import copy
import importlib.util
import json
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def fail(message: str) -> int:
    print(f"FAIL [PT601_V17_PHASE_B] {message}", file=sys.stderr)
    return 1


def blocked(message: str) -> int:
    print(f"BLOCKED_ENV [PT601_V17_PHASE_B] {message}", file=sys.stderr)
    return 78


def load_module(relative: str, name: str):
    path = ROOT / relative
    spec = importlib.util.spec_from_file_location(name, path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"cannot load {relative}")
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
        v1 = load_module("Scripts/CI/capture_pt601_v1_live_manifest.py", "pt601_v17_v1_capture")
        v15 = load_module("Scripts/CI/capture_pt601_v15_live_manifest.py", "pt601_v17_v15_capture")
        manifest = json.loads((ROOT / "report/spm/onepass/manifest.json").read_text(encoding="utf-8"))
        ledger = json.loads((ROOT / "Data/pt601-v17-task-ledger.json").read_text(encoding="utf-8"))
        regression = json.loads((ROOT / "Data/pt601-v17-regression-evidence.json").read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError, RuntimeError) as error:
        return fail(f"phase input unreadable: {error}")

    environment_error = "swift: command not found"
    command_error = "error: failed to compile Package.swift"
    for module, label in ((v1, "V1"), (v15, "V15")):
        if module.classify_live_manifest_failure(environment_error) != 78:
            return fail(f"{label} missing-tool fixture is not BLOCKED_ENV/78")
        if module.classify_live_manifest_failure(command_error) != 1:
            return fail(f"{label} real command-error fixture is not FAIL/1")
        try:
            module.parse_manifest_output("{invalid-json")
        except RuntimeError:
            pass
        else:
            return fail(f"{label} invalid JSON fixture did not fail")

    relocated = copy.deepcopy(manifest)
    relocated["packageKind"]["root"] = ["/tmp/another-checkout/PTools"]
    if v1.compare(manifest, relocated):
        return fail("root-only relocation is still reported as semantic drift")
    semantic_change = copy.deepcopy(manifest)
    semantic_change["products"][0]["name"] = f"{semantic_change['products'][0]['name']}-changed"
    differences = v1.compare(semantic_change, manifest)
    if not differences or not any("$.products[0].name" in item for item in differences):
        return fail("product mutation fixture did not report a semantic JSON path")

    if ledger.get("plan") != "PT601-V17-001..002" or regression.get("tagPolicy") != "JAX_DECIDES":
        return fail("V17 handoff metadata is invalid")

    for relative, arguments, label in (
        ("Scripts/CI/capture_pt601_v1_live_manifest.py", ("--snapshot", "report/spm/onepass/manifest.json"), "V1"),
        ("Scripts/CI/capture_pt601_v15_live_manifest.py", (), "V15"),
    ):
        code, output = run(relative, *arguments)
        if output:
            print(output)
        if code == 78:
            return blocked(f"{label} live manifest toolchain is unavailable")
        if code:
            return fail(f"{label} live manifest comparison failed with exit {code}")

    print(
        "PASS [PT601_V17_PHASE_B] task=PT601-V17-002 "
        "missingSwift=78 commandFailure=1 invalidJSON=1 rootRelocation=0 semanticDrift=1"
    )
    print("NOTE: consumer build, Archive, runtime and device evidence remain PENDING_JAX")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
