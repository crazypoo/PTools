#!/usr/bin/env python3
"""Static and deterministic gate for PT601-V15 Phase B (003..007)."""

from __future__ import annotations

import hashlib
import importlib.util
import json
import subprocess
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def fail(message: str) -> int:
    print(f"FAIL [PT601_V15_PHASE_B] {message}", file=sys.stderr)
    return 1


def run_script(relative: str, *arguments: str) -> tuple[int, str]:
    result = subprocess.run(
        [sys.executable, str(ROOT / relative), *arguments],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=False,
    )
    return result.returncode, (result.stdout + result.stderr).strip()


def load_external_validator():
    path = ROOT / "Scripts/CI/validate_pt601_v15_external_evidence.py"
    spec = importlib.util.spec_from_file_location("pt601_v15_external_evidence", path)
    if spec is None or spec.loader is None:
        raise RuntimeError("cannot load V15 external evidence validator")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def write_structured_row(directory: Path, key: str, index: int, candidate: dict[str, str]) -> dict[str, object]:
    artifact = directory / f"{key}-{index}.json"
    log = directory / f"{key}-{index}.log"
    matrix = [{
        "name": f"{key}-matrix",
        "target": f"{key}-host",
        "command": f"validate {key}",
        "status": "PASS",
        "result": "PASS",
        "exitCode": 0,
    }]
    artifact.write_text(json.dumps({
        "schema": "PT601-V15-External-Artifact/1",
        "evidenceType": key,
        "status": "PASS",
        "result": "PASS",
        "exitCode": 0,
        "target": f"{key}-host",
        "candidate": candidate,
        "matrix": matrix,
    }, sort_keys=True), encoding="utf-8")
    log.write_text("\n".join((
        "PT601-V15-LOG/1",
        "RESULT=PASS",
        "EXIT_CODE=0",
        f"CANDIDATE_SHA={candidate['sha']}",
        f"CANDIDATE_TREE={candidate['tree']}",
        f"CANDIDATE_DIGEST={candidate['digest']}",
    )) + "\n", encoding="utf-8")
    return {
        "status": "PASS",
        "runID": f"run-{key}-{index}",
        "attempt": 1,
        "sha256": hashlib.sha256(artifact.read_bytes()).hexdigest(),
        "sdk": "iOS 27.3",
        "configuration": "Debug",
        "target": f"{key}-host",
        "capturedAt": datetime.now(timezone.utc).isoformat(),
        "result": "PASS",
        "matrix": matrix,
        "artifactPath": str(artifact),
        "logPath": str(log),
        "logSha256": hashlib.sha256(log.read_bytes()).hexdigest(),
    }


def run_structured_evidence_fixture(gate) -> None:
    """Exercise evidence rejection before any Apple toolchain preflight.

    This fixture is intentionally source-only.  Ubuntu must still verify that
    malformed evidence is rejected even though it cannot provide xcrun or an
    iPhoneSimulator SDK.
    """
    with tempfile.TemporaryDirectory(prefix="pt601-v15-evidence-") as temporary:
        directory = Path(temporary)
        candidate = {"sha": "a" * 40, "tree": "b" * 40, "digest": "c" * 64}
        rows = {
            key: write_structured_row(directory, key, index, candidate)
            for index, key in enumerate(("consumer", "archive", "runtime", "device"), 1)
        }
        valid_path = directory / "valid.json"
        valid_path.write_text(json.dumps({
            "schema": "PT601-V15-External-Evidence/1",
            "candidate": candidate,
            "statuses": rows,
        }), encoding="utf-8")
        valid, message = gate.validate_external(valid_path, {"candidate": candidate})
        if not valid:
            raise RuntimeError(f"structured same-candidate evidence was rejected: {message}")

        text_path = directory / "ordinary-text.json"
        text_path.write_text("ordinary text artifact\n", encoding="utf-8")
        text_row = dict(rows["consumer"])
        text_row["artifactPath"] = str(text_path)
        text_row["sha256"] = hashlib.sha256(text_path.read_bytes()).hexdigest()
        text_evidence = {
            "schema": "PT601-V15-External-Evidence/1",
            "candidate": candidate,
            "statuses": {**rows, "consumer": text_row},
        }
        text_evidence_path = directory / "text-evidence.json"
        text_evidence_path.write_text(json.dumps(text_evidence), encoding="utf-8")
        valid, _ = gate.validate_external(text_evidence_path, {"candidate": candidate})
        if valid:
            raise RuntimeError("ordinary text artifact was accepted as structured evidence")

        matrix_artifact = directory / "runtime-3.json"
        matrix_payload = json.loads(matrix_artifact.read_text(encoding="utf-8"))
        matrix_payload["matrix"] = ["runtime-result"]
        matrix_artifact.write_text(json.dumps(matrix_payload, sort_keys=True), encoding="utf-8")
        matrix_row = dict(rows["runtime"])
        matrix_row["sha256"] = hashlib.sha256(matrix_artifact.read_bytes()).hexdigest()
        matrix_evidence_path = directory / "matrix-evidence.json"
        matrix_evidence_path.write_text(json.dumps({
            "schema": "PT601-V15-External-Evidence/1",
            "candidate": candidate,
            "statuses": {**rows, "runtime": matrix_row},
        }), encoding="utf-8")
        valid, _ = gate.validate_external(matrix_evidence_path, {"candidate": candidate})
        if valid:
            raise RuntimeError("arbitrary string matrix evidence was accepted")

        failed_log = directory / "failed.log"
        failed_log.write_text(
            "PT601-V15-LOG/1\nRESULT=PASS\nEXIT_CODE=0\n"
            f"CANDIDATE_SHA={candidate['sha']}\nCANDIDATE_TREE={candidate['tree']}\n"
            f"CANDIDATE_DIGEST={candidate['digest']}\nBUILD FAILED\n",
            encoding="utf-8",
        )
        failed_row = dict(rows["archive"])
        failed_row["logPath"] = str(failed_log)
        failed_row["logSha256"] = hashlib.sha256(failed_log.read_bytes()).hexdigest()
        failed_evidence_path = directory / "failed-log-evidence.json"
        failed_evidence_path.write_text(json.dumps({
            "schema": "PT601-V15-External-Evidence/1",
            "candidate": candidate,
            "statuses": {**rows, "archive": failed_row},
        }), encoding="utf-8")
        valid, _ = gate.validate_external(failed_evidence_path, {"candidate": candidate})
        if valid:
            raise RuntimeError("BUILD FAILED log was accepted as PASS evidence")

        mismatch_path = directory / "mismatch.json"
        mismatch_path.write_text(json.dumps({
            "schema": "PT601-V15-External-Evidence/1",
            "candidate": {**candidate, "sha": "d" * 40},
            "statuses": rows,
        }), encoding="utf-8")
        valid, _ = gate.validate_external(mismatch_path, {"candidate": candidate})
        if valid:
            raise RuntimeError("candidate-mismatched evidence was accepted")


def main() -> int:
    try:
        workflow = (ROOT / ".github/workflows/release-validation.yml").read_text(encoding="utf-8")
        safety = (ROOT / ".github/workflows/pt601-v3-safety.yml").read_text(encoding="utf-8")
        dependency = (ROOT / "Scripts/CI/validate_pt601_v3_dependency_contract.py").read_text(encoding="utf-8")
        ruby_contract = (ROOT / "Scripts/CI/validate_pt6_api_diff_contract.py").read_text(encoding="utf-8")
        freeze = json.loads((ROOT / "Data/pt601-v15-manifest-freeze.json").read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        return fail(f"phase input unreadable: {error}")

    for marker in (
        "if: ${{ github.event_name == 'push' }}",
        "validate_pt601_release_gate.py --portable-source",
        "if: ${{ github.event_name == 'workflow_dispatch' }}",
        "evidence_run_id",
        "evidence_artifact_name",
        "pt601-v15-external-evidence.json",
        "--require-complete",
    ):
        if marker not in workflow:
            return fail(f"release workflow is missing {marker!r}")
    if "pt601-v14-external-evidence.json" in workflow:
        return fail("release workflow still references the obsolete V14 evidence artifact")

    if "- name: Validate PT601-V2 Phase F" in safety or "run: python3 Scripts/CI/validate_pt601_v2_phase_f.py" in safety:
        return fail("historical V2 Phase F remains an active Safety step")
    for marker in (
        "PT601_V2_PHASE_F_ATTESTATION",
        "validate_pt601_v2_phase_f.py",
        "validate_pt601_release_gate.py --portable-source",
    ):
        if marker not in safety:
            return fail(f"Safety workflow is missing current/historical policy marker {marker!r}")

    for marker in ('shutil.which("swift")', "BLOCKED_ENV [PT601_V3_SPM_SETUP]", "raise SystemExit(78)"):
        if marker not in dependency:
            return fail(f"SwiftPM dependency gate is missing environment classification marker {marker!r}")
    if 'shutil.which("ruby")' not in ruby_contract or "BLOCKED_ENV" not in ruby_contract:
        return fail("Ruby API contract does not classify missing Ruby as BLOCKED_ENV")
    if freeze.get("productCount") != 171 or freeze.get("libraryProductCount") != 168 or freeze.get("targetCount") != 216:
        return fail("V15 manifest freeze does not contain the live 171/168/216 baseline")
    if "PToolsInspectorFontRuntime" not in freeze.get("requiredLibraryProducts", []):
        return fail("manifest freeze does not require PToolsInspectorFontRuntime")
    if "PToolsLocalization" not in freeze.get("requiredLibraryProducts", []):
        return fail("manifest freeze does not require PToolsLocalization")
    if "PToolsDebugInspectorLegacyUI" not in freeze.get("forbiddenProducts", []):
        return fail("manifest freeze does not forbid PToolsDebugInspectorLegacyUI")

    try:
        gate = load_external_validator()
        run_structured_evidence_fixture(gate)
    except (OSError, RuntimeError, ValueError) as error:
        return fail(f"strict structured evidence tests failed before toolchain preflight: {error}")

    code, output = run_script("Scripts/CI/validate_pt601_v15_toolchain.py", "--portable")
    if output:
        print(output)
    if code:
        return code
    code, output = run_script("Scripts/CI/capture_pt601_v15_live_manifest.py")
    if output:
        print(output)
    if code:
        return code

    print("PASS [PT601_V15_PHASE_B] tasks=5 splitTagWorkflow=true structuredEvidence=true safetyUsesCurrentRules=true manifest=171/168/216 toolchain=portable-classified")
    print("NOTE: consumer, Archive, runtime and device evidence remain PENDING_JAX")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
