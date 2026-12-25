#!/usr/bin/env python3
"""Generate the PT601-V2 001..097 task ledger and provenance packet."""

from __future__ import annotations

import argparse
import hashlib
import json
import subprocess
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo


ROOT = Path(__file__).resolve().parents[2]
BASE_REVISION = "2ca31ea4a7ce857fe0883d1bbd25c1e26337c3a4"
PROTECTED_TAG_REVISION = "4eb621ff583cb9ffb6f12a5a605ef81a31e18888"
GENERATED_PATHS = {
    "Data/pt601-v2-status.json",
    "Data/pt601-v2-provenance.json",
    "Data/pt601-v2-live-manifest-evidence.json",
    "docs/PT601/PT601_V2_TRACKING.md",
    "docs/PT601/PT601_V2_PHASE_F_STATUS.md",
}

PHASE_DOC = {
    "A": "docs/PT601/PT601_V2_PHASE_A_STATUS.md",
    "B": "docs/PT601/PT601_V2_PHASE_B_STATUS.md",
    "C": "docs/PT601/PT601_V2_PHASE_C_STATUS.md",
    "D": "docs/PT601/PT601_V2_PHASE_D_STATUS.md",
    "E": "docs/PT601/PT601_V2_PHASE_E_STATUS.md",
    "F": "docs/PT601/PT601_V2_PHASE_F_STATUS.md",
}
PHASE_VALIDATOR = {
    "A": "Scripts/CI/validate_pt601_v2_phase_a.py",
    "B": "Scripts/CI/validate_pt601_v2_phase_b.py",
    "C": "Scripts/CI/validate_pt601_v2_phase_c.py",
    "D": "Scripts/CI/validate_pt601_v2_phase_d.py",
    "E": "Scripts/CI/validate_pt601_v2_phase_e.py",
    "F": "Scripts/CI/validate_pt601_v2_phase_f.py",
}
PHASE_FIXTURE = {
    "A": "Data/pt601-v2-phase-a-fixtures.json",
    "B": "Data/pt601-v2-phase-b-fixtures.json",
    "C": "Data/pt601-v2-phase-c-fixtures.json",
    "D": "Data/pt601-v2-phase-d-fixtures.json",
    "E": "Data/pt601-v2-phase-e-fixtures.json",
    "F": "Data/pt601-v2-phase-f-fixtures.json",
}

A_SOURCES = {
    1: ["PooToolsSource/PToolsHTTPFilePortal/PTHTTPFilePortal.swift"],
    2: ["PooToolsSource/PToolsHTTPFilePortal/PTHTTPFilePortal.swift"],
    3: ["PooToolsSource/PToolsHTTPFilePortal/PTHTTPFilePortal.swift"],
    4: ["PooToolsSource/PToolsHTTPFilePortal/PTHTTPFilePortal.swift"],
    5: ["PooToolsSource/NetWork/NetworkTypes.swift"],
    6: ["PooToolsSource/NetWork/NetworkTypes.swift"],
    7: ["PooToolsSource/Picker/PTTreePickerLayoutMetrics.swift"],
    8: ["PooToolsSource/Category/UIImage+PTEX.swift"],
    9: ["PooToolsSource/Category/Int+PTEX.swift"],
    10: ["PooToolsSource/Category/Float+PTEX.swift"],
    11: ["PooToolsSource/Category/UIScrollView+PTEX.swift"],
    12: ["PooToolsSource/SpeedPanel/PTSpeedPanel.swift"],
    13: ["PooToolsSource/SpeedPanel/PTSpeedPanel.swift"],
    14: ["PooToolsSource/Animation/PTWaterWaveView.swift"],
    15: ["PooToolsSource/Category/CGSize+PTEX.swift"],
    16: ["Scripts/CI/validate_pt601_v2_phase_a.py", "Data/pt601-v2-phase-a-fixtures.json"],
}

C_CODE_DONE = {38, 39, 40, 41, 42, 45, 46}
D_CODE_DONE = {48, 49, 51, 52, 53, 55, 57, 59, 61, 62}


def git(*args: str) -> str:
    result = subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True, check=False)
    return (result.stdout + result.stderr).strip()


def now() -> str:
    return datetime.now(ZoneInfo("Asia/Shanghai")).isoformat(timespec="seconds")


def relative(path: Path) -> str:
    return str(path.relative_to(ROOT))


def sha256_path(path: Path) -> str:
    rel = relative(path)
    if rel in GENERATED_PATHS:
        return "GENERATED_ARTIFACT"
    if path.is_file():
        return hashlib.sha256(path.read_bytes()).hexdigest()
    if path.is_dir():
        digest = hashlib.sha256()
        for child in sorted(
            item
            for item in path.rglob("*")
            if item.is_file()
            and "__pycache__" not in item.parts
            and item.suffix != ".pyc"
            and relative(item) not in GENERATED_PATHS
        ):
            digest.update(relative(child).encode("utf-8"))
            digest.update(b"\0")
            digest.update(child.read_bytes())
            digest.update(b"\0")
        return digest.hexdigest()
    raise FileNotFoundError(rel)


def canonical_input_paths() -> list[Path]:
    paths: set[Path] = set()
    for name in ("VERSION", "Package.swift", "Package.resolved", "README.md", "ROADMAP.md", "CHANGELOG.md", "RELEASE.md"):
        paths.add(ROOT / name)
    for root_name in ("PooToolsSource", "PooTools", "Tests", "Scripts/CI", ".github/workflows", "docs/PT601", "docs/guides"):
        root = ROOT / root_name
        if root.is_dir():
            paths.update(path for path in root.rglob("*") if path.is_file() and "__pycache__" not in path.parts and path.suffix != ".pyc")
    for path in (ROOT / "Data").glob("pt601-v2-phase-*-fixtures.json"):
        paths.add(path)
    for path in (ROOT / "report/spm/inventory").glob("*.json"):
        paths.add(path)
    paths = {path for path in paths if relative(path) not in GENERATED_PATHS}
    return sorted(paths)


def source_inputs_digest() -> str:
    digest = hashlib.sha256()
    for path in canonical_input_paths():
        digest.update(relative(path).encode("utf-8"))
        digest.update(b"\0")
        digest.update(path.read_bytes())
        digest.update(b"\0")
    return digest.hexdigest()


def normalize_sources(raw: object) -> list[str]:
    if isinstance(raw, list):
        values = raw
    else:
        values = str(raw or "").split(",")
    normalized: set[str] = set()
    for value in values:
        token = str(value).strip()
        if not token:
            continue
        if any(marker in token for marker in ("*", "?", "[")):
            anchor = token.split("*", 1)[0].split("?", 1)[0].split("[", 1)[0].rstrip("/")
            if anchor and (ROOT / anchor).exists():
                normalized.add(anchor)
                continue
        normalized.add(token)
    return sorted(normalized)


def load_rows(path: str, key: str) -> list[dict[str, object]]:
    payload = json.loads((ROOT / path).read_text(encoding="utf-8"))
    return payload.get(key, [])


def phase_evidence(phase: str) -> list[str]:
    evidence = [PHASE_DOC[phase], PHASE_VALIDATOR[phase], PHASE_FIXTURE[phase]]
    if phase == "C":
        evidence += [
            "Scripts/CI/validate_pt601_v1_layout_contract.py",
            "Scripts/CI/validate_pt601_v1_tree_picker_contract.py",
        ]
    if phase == "D":
        evidence.append("Tests/PToolsNetworkTests/PTNetworkPhaseDTests.swift")
    return evidence


def make_task(task_id: int,
              phase: str,
              status: str,
              static_status: str,
              sources: list[str],
              evidence: list[str],
              proof: str) -> dict[str, object]:
    source_paths = sorted(set(sources))
    source_digests = {}
    for source in source_paths:
        path = ROOT / source
        if not path.exists() and source not in GENERATED_PATHS:
            raise FileNotFoundError(source)
        source_digests[source] = "GENERATED_ARTIFACT" if source in GENERATED_PATHS else sha256_path(path)
    return {
        "id": f"PT601-V2-{task_id:03d}",
        "sequence": task_id,
        "phase": phase,
        "priority": "P0" if phase == "A" else ("P2" if phase == "F" and task_id in {88, 93, 94, 95, 96} else "P1"),
        "implementationStatus": status,
        "staticStatus": static_status,
        "sourceFiles": source_paths,
        "sourceFileDigests": source_digests,
        "evidence": sorted(set(evidence)),
        "proof": proof,
        "externalValidationStatus": "PENDING_JAX",
        "deviceArchivePerformanceStatus": "PENDING_JAX",
        "devicePending": True,
        "notes": "Static implementation evidence is separate from Xcode consumer build, Archive, device, visual and performance validation.",
    }


def build_tasks() -> list[dict[str, object]]:
    tasks: list[dict[str, object]] = []

    for task_id in range(1, 17):
        tasks.append(make_task(task_id, "A", "CODE_DONE", "STATIC_PASS", A_SOURCES[task_id], phase_evidence("A"), "phase-A source owner + synthetic fixture + fail-closed validator"))

    for row in load_rows(PHASE_FIXTURE["B"], "items"):
        task_id = int(str(row["id"]).rsplit("-", 1)[-1])
        state = row.get("status", "NO_CHANGE_VERIFIED")
        if state == "AUDIT_DONE":
            state = "NO_CHANGE_VERIFIED"
        tasks.append(make_task(task_id, "B", str(state), "STATIC_PASS", normalize_sources(row.get("owner")), phase_evidence("B"), str(row.get("evidence", "canonical owner audit"))))

    for row in load_rows(PHASE_FIXTURE["C"], "fixtures"):
        task_id = int(str(row["id"]).rsplit("-", 1)[-1])
        state = "CODE_DONE" if task_id in C_CODE_DONE else "NO_CHANGE_VERIFIED"
        tasks.append(make_task(task_id, "C", state, "STATIC_PASS", normalize_sources(row.get("source")), phase_evidence("C"), str(row.get("expected", "layout/picker fixture"))))

    for row in load_rows(PHASE_FIXTURE["D"], "fixtures"):
        task_id = int(str(row["id"]).rsplit("-", 1)[-1])
        state = "CODE_DONE" if task_id in D_CODE_DONE else "NO_CHANGE_VERIFIED"
        tasks.append(make_task(task_id, "D", state, "STATIC_PASS", normalize_sources(row.get("source")), phase_evidence("D"), str(row.get("expected", "network/model fixture"))))

    for row in load_rows(PHASE_FIXTURE["E"], "fixtures"):
        task_id = int(str(row["id"]).rsplit("-", 1)[-1])
        tasks.append(make_task(task_id, "E", str(row["status"]), "STATIC_PASS", normalize_sources(row.get("source")), phase_evidence("E"), str(row.get("expected", "UI/media lifecycle fixture"))))

    f_rows = load_rows(PHASE_FIXTURE["F"], "fixtures")
    for row in f_rows:
        task_id = int(str(row["id"]).rsplit("-", 1)[-1])
        tasks.append(make_task(task_id, "F", str(row["status"]), str(row["staticStatus"]), normalize_sources(row.get("source")), phase_evidence("F"), str(row.get("expected", "release governance fixture"))))

    tasks.sort(key=lambda item: int(item["sequence"]))
    if [item["sequence"] for item in tasks] != list(range(1, 98)):
        raise RuntimeError("task definitions do not cover PT601-V2-001..097 exactly")
    return tasks


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, default=ROOT / "Data/pt601-v2-status.json")
    parser.add_argument("--provenance-output", type=Path, default=ROOT / "Data/pt601-v2-provenance.json")
    parser.add_argument(
        "--postcommit-revision",
        help="Optional externally verified commit SHA. Without it, the ledger records only the precommit parent.",
    )
    args = parser.parse_args()

    parent_revision = git("rev-parse", "HEAD") or "working-tree"
    postcommit_revision = None
    if args.postcommit_revision:
        postcommit_revision = git("rev-parse", f"{args.postcommit_revision}^{{commit}}")
        if len(postcommit_revision) != 40 or any(character not in "0123456789abcdef" for character in postcommit_revision.lower()):
            raise SystemExit(f"postcommit revision cannot be resolved: {args.postcommit_revision}")
    candidate_revision = postcommit_revision or parent_revision
    working_tree = "DIRTY" if git("status", "--short") else "CLEAN"
    digest = source_inputs_digest()
    tasks = build_tasks()
    live_evidence_path = ROOT / "Data/pt601-v2-live-manifest-evidence.json"
    live_evidence: dict[str, object] | None = None
    if live_evidence_path.is_file():
        try:
            candidate = json.loads(live_evidence_path.read_text(encoding="utf-8"))
            if isinstance(candidate, dict):
                live_evidence = candidate
        except json.JSONDecodeError:
            live_evidence = None
    live_status = "BLOCKED_ENV_OR_PENDING_JAX"
    if live_evidence:
        live_status = str(live_evidence.get("status", live_status))
        if live_evidence.get("sourceInputsDigest") != digest:
            # A dump-package capture belongs to the exact source snapshot that
            # produced it.  Keep the artifact for history but downgrade it to
            # an explicit drift state instead of letting the old capture prove
            # the new candidate.
            live_status = "CAPTURED_DRIFT"
    counts = {
        "tasks": len(tasks),
        "CODE_DONE": sum(item["implementationStatus"] == "CODE_DONE" for item in tasks),
        "NO_CHANGE_VERIFIED": sum(item["implementationStatus"] == "NO_CHANGE_VERIFIED" for item in tasks),
        "TODO": sum(item["implementationStatus"] == "TODO" for item in tasks),
        "BLOCKED": sum(item["implementationStatus"] == "BLOCKED" for item in tasks),
    }
    phase_counts: dict[str, dict[str, int]] = {}
    for phase in ("A", "B", "C", "D", "E", "F"):
        rows = [item for item in tasks if item["phase"] == phase]
        phase_counts[phase] = {
            "tasks": len(rows),
            "CODE_DONE": sum(item["implementationStatus"] == "CODE_DONE" for item in rows),
            "NO_CHANGE_VERIFIED": sum(item["implementationStatus"] == "NO_CHANGE_VERIFIED" for item in rows),
            "STATIC_PASS": sum(item["staticStatus"] == "STATIC_PASS" for item in rows),
            "BLOCKED_ENV": sum(item["staticStatus"] == "BLOCKED_ENV" for item in rows),
            "PENDING_JAX": sum(item["staticStatus"] == "PENDING_JAX" for item in rows),
        }

    payload = {
        "schemaVersion": 2,
        "plan": "PT601-V2-001..097",
        "currentVersion": "6.0.1",
        "targetVersion": "6.0.1",
        "baseRevision": BASE_REVISION,
        "precommitParentRevision": parent_revision,
        "precommitInputDigest": digest,
        "postCommitRevision": postcommit_revision,
        "candidateRevision": candidate_revision,
        "candidateRevisionKind": "POSTCOMMIT_EXTERNALLY_VERIFIED" if postcommit_revision else "PRECOMMIT_PARENT",
        "sourceInputsDigest": digest,
        "workingTree": working_tree,
        "generatedAt": now(),
        "protectedTag": "6.0.0",
        "protectedTagRevision": git("rev-parse", "6.0.0^{commit}") or PROTECTED_TAG_REVISION,
        "counts": counts,
        "phaseCounts": phase_counts,
        "validationPolicy": {
            "staticImplementationEvidence": "IMPLEMENTER",
            "liveManifestAndCI": "BLOCKED_ENV_OR_PENDING_JAX_MUST_NOT_BE_GREEN",
            "xcodeConsumerArchiveDevicePerformance": "PENDING_JAX",
            "publish": "requires separate authorization",
        },
        "externalAttestation": {
            "status": "PENDING_JAX",
            "artifact": "Data/pt601-v2-phase-f-attestation.json",
            "source": "externally generated from a clean checkout; never self-written by this ledger generator",
        },
        "tasks": tasks,
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    provenance = {
        "schemaVersion": 2,
        "plan": "PT601-V2-001..097",
        "version": "6.0.1",
        "baseRevision": BASE_REVISION,
        "precommitParentRevision": parent_revision,
        "precommitInputDigest": digest,
        "postCommitRevision": postcommit_revision,
        "candidateRevision": candidate_revision,
        "candidateRevisionKind": "POSTCOMMIT_EXTERNALLY_VERIFIED" if postcommit_revision else "PRECOMMIT_PARENT",
        "protectedTag": "6.0.0",
        "protectedTagRevision": git("rev-parse", "6.0.0^{commit}") or PROTECTED_TAG_REVISION,
        "sourceInputsDigest": digest,
        "generatedAt": now(),
        "canonicalInputs": [relative(path) for path in canonical_input_paths()],
        "historicalManifest": {
            "path": "report/spm/onepass/manifest.json",
            "status": "HISTORICAL_REFERENCE_ONLY",
            "sourceRevision": "9194bed5b854db037aab1812ce176667c1f73cc5",
            "productCount": 170,
            "targetCount": 212,
        },
        "liveManifest": {
            "status": live_status,
            "command": "source Scripts/CI/pt6_swiftpm_env.sh && pt6_swift_package dump-package",
            "evidencePath": "Data/pt601-v2-live-manifest-evidence.json" if live_evidence else None,
            "productCount": live_evidence.get("productCount") if live_evidence else None,
            "targetCount": live_evidence.get("targetCount") if live_evidence else None,
            "note": "A captured match is not consumer-build, Archive, device or release evidence; a missing or blocked capture remains non-green.",
        },
        "externalEvidence": {
            "consumerBuild": "PENDING_JAX",
            "archive": "PENDING_JAX",
            "device": "PENDING_JAX",
            "performance": "PENDING_JAX",
            "formalTag": "PENDING_JAX",
        },
        "externalAttestation": {
            "status": "PENDING_JAX",
            "artifact": "Data/pt601-v2-phase-f-attestation.json",
            "source": "externally generated from a clean checkout; never self-written by this ledger generator",
        },
        "commitPolicy": "No commit, push or tag is created by this implementation run.",
    }
    args.provenance_output.parent.mkdir(parents=True, exist_ok=True)
    args.provenance_output.write_text(json.dumps(provenance, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"PASS [PT601_V2_GENERATE_STATUS] tasks={len(tasks)} code_done={counts['CODE_DONE']} no_change={counts['NO_CHANGE_VERIFIED']} digest={digest}")
    print(f"INFO output={args.output.relative_to(ROOT)} provenance={args.provenance_output.relative_to(ROOT)} workingTree={working_tree}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
