#!/usr/bin/env python3
"""Fail-closed ledger, provenance and release-boundary gate for PT601-V2."""

from __future__ import annotations

import hashlib
import json
import subprocess
import sys
from pathlib import Path

from generate_pt601_v2_status import (
    BASE_REVISION,
    GENERATED_PATHS,
    PROTECTED_TAG_REVISION,
    canonical_input_paths,
    sha256_path,
    source_inputs_digest,
)


ROOT = Path(__file__).resolve().parents[2]
LEDGER = ROOT / "Data/pt601-v2-status.json"
PROVENANCE = ROOT / "Data/pt601-v2-provenance.json"
FIXTURE = ROOT / "Data/pt601-v2-phase-f-fixtures.json"
EXPECTED_IDS = [f"PT601-V2-{number:03d}" for number in range(1, 98)]
ALLOWED_IMPLEMENTATION = {"CODE_DONE", "NO_CHANGE_VERIFIED"}
ALLOWED_STATIC = {"STATIC_PASS", "BLOCKED_ENV", "PENDING_JAX"}


def git(*args: str) -> str:
    result = subprocess.run(
        ["git", *args], cwd=ROOT, capture_output=True, text=True, check=False
    )
    return (result.stdout + result.stderr).strip()


def fail(message: str) -> None:
    print(f"FAIL [PT601_V2_PHASE_F] {message}", file=sys.stderr)
    raise SystemExit(1)


def load(path: Path) -> dict[str, object]:
    if not path.is_file():
        fail(f"missing {path.relative_to(ROOT)}")
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as error:
        fail(f"invalid JSON in {path.relative_to(ROOT)}: {error}")
    if not isinstance(value, dict):
        fail(f"root JSON value is not an object: {path.relative_to(ROOT)}")
    return value


def require_file(relative: str, owner: str) -> None:
    if not (ROOT / relative).exists():
        fail(f"{owner} references missing path {relative}")


def check_fixture() -> dict[str, object]:
    fixture = load(FIXTURE)
    if fixture.get("schema") != "PT601-V2-Phase-F-Fixture/1":
        fail("phase F fixture schema mismatch")
    entries = fixture.get("fixtures")
    if not isinstance(entries, list):
        fail("phase F fixture matrix is not a list")
    ids = [item.get("id") for item in entries if isinstance(item, dict)]
    if ids != [f"PT601-V2-{number:03d}" for number in range(83, 98)]:
        fail("phase F fixture IDs are not the ordered 083-097 range")
    if len(ids) != len(entries) or len(ids) != len(set(ids)):
        fail("phase F fixture IDs are duplicated or malformed")
    for key in (
        "runtimeEvidence",
        "consumerBuildEvidence",
        "archiveEvidence",
        "deviceEvidence",
        "performanceEvidence",
    ):
        if fixture.get(key) != "PENDING_JAX":
            fail(f"phase F fixture {key} must remain PENDING_JAX")
    for item in entries:
        if not isinstance(item, dict):
            fail("phase F fixture contains a non-object row")
        if item.get("status") not in ALLOWED_IMPLEMENTATION:
            fail(f"unsupported fixture implementation status for {item.get('id')}")
        if item.get("staticStatus") not in ALLOWED_STATIC:
            fail(f"unsupported fixture static status for {item.get('id')}")
        for source in item.get("source", []):
            require_file(str(source), str(item.get("id")))
    return fixture


def check_v1_immutable() -> None:
    relative = "Data/pt601-v1-status.json"
    current = ROOT / relative
    if not current.is_file():
        fail(f"missing immutable V1 ledger {relative}")
    head_blob = subprocess.run(
        ["git", "show", f"HEAD:{relative}"],
        cwd=ROOT,
        capture_output=True,
        check=False,
    )
    if head_blob.returncode != 0:
        fail("cannot read V1 ledger from HEAD for immutability check")
    if hashlib.sha256(current.read_bytes()).digest() != hashlib.sha256(head_blob.stdout).digest():
        fail("Data/pt601-v1-status.json changed; V1 history must remain immutable")


def check_ledger(fixture: dict[str, object]) -> dict[str, object]:
    ledger = load(LEDGER)
    if ledger.get("schemaVersion") != 2:
        fail("ledger schemaVersion is not 2")
    if ledger.get("plan") != "PT601-V2-001..097":
        fail("ledger plan identifier mismatch")
    if ledger.get("currentVersion") != "6.0.1" or ledger.get("targetVersion") != "6.0.1":
        fail("ledger version boundary is not 6.0.1")
    if ledger.get("baseRevision") != BASE_REVISION:
        fail("ledger base revision mismatch")
    if ledger.get("protectedTagRevision") != PROTECTED_TAG_REVISION:
        fail("ledger protected 6.0.0 tag revision mismatch")
    if git("rev-parse", "6.0.0^{commit}") != PROTECTED_TAG_REVISION:
        fail("repository protected 6.0.0 tag revision changed")
    head_revision = git("rev-parse", "HEAD") or "working-tree"
    parent_revision = ledger.get("precommitParentRevision")
    if ledger.get("precommitInputDigest") != ledger.get("sourceInputsDigest"):
        fail("precommit input digest does not match the canonical source digest")
    if ledger.get("candidateRevisionKind") == "PRECOMMIT_PARENT":
        if ledger.get("candidateRevision") != parent_revision or parent_revision != head_revision:
            fail("precommit ledger must bind candidateRevision to the checked-out parent revision")
        if ledger.get("postCommitRevision") is not None:
            fail("precommit ledger unexpectedly contains a postcommit revision")
    elif ledger.get("candidateRevisionKind") == "POSTCOMMIT_EXTERNALLY_VERIFIED":
        postcommit = str(ledger.get("postCommitRevision") or "")
        if ledger.get("candidateRevision") != postcommit or len(postcommit) != 40:
            fail("postcommit ledger does not bind candidateRevision to the external SHA")
        ancestor = subprocess.run(
            ["git", "merge-base", "--is-ancestor", str(parent_revision), postcommit],
            cwd=ROOT,
            capture_output=True,
            check=False,
        )
        if ancestor.returncode != 0:
            fail("postcommit revision is not a descendant of the recorded precommit parent")
    else:
        fail("ledger candidateRevisionKind must be PRECOMMIT_PARENT or POSTCOMMIT_EXTERNALLY_VERIFIED")
    expected_worktree = "DIRTY" if git("status", "--short") else "CLEAN"
    if ledger.get("workingTree") != expected_worktree:
        fail(f"ledger workingTree={ledger.get('workingTree')!r} but repository is {expected_worktree}")
    if ledger.get("sourceInputsDigest") != source_inputs_digest():
        fail("ledger sourceInputsDigest is stale")

    tasks = ledger.get("tasks")
    if not isinstance(tasks, list) or len(tasks) != 97:
        fail("ledger must contain exactly 97 task rows")
    ids = [item.get("id") for item in tasks if isinstance(item, dict)]
    if ids != EXPECTED_IDS:
        fail("ledger task IDs are not ordered PT601-V2-001..097")
    if len(ids) != len(tasks) or len(ids) != len(set(ids)):
        fail("ledger task IDs are duplicated or malformed")

    phase_counts: dict[str, dict[str, int]] = {}
    for item in tasks:
        if not isinstance(item, dict):
            fail("ledger contains a non-object task")
        task_id = str(item.get("id"))
        if item.get("implementationStatus") not in ALLOWED_IMPLEMENTATION:
            fail(f"{task_id} has an unsupported implementation status")
        if item.get("staticStatus") not in ALLOWED_STATIC:
            fail(f"{task_id} has an unsupported static status")
        if item.get("externalValidationStatus") != "PENDING_JAX":
            fail(f"{task_id} falsely claims external validation")
        if item.get("deviceArchivePerformanceStatus") != "PENDING_JAX":
            fail(f"{task_id} falsely claims device/archive/performance validation")
        if item.get("devicePending") is not True:
            fail(f"{task_id} is missing devicePending=true")
        sources = item.get("sourceFiles")
        evidence = item.get("evidence")
        digests = item.get("sourceFileDigests")
        if not isinstance(sources, list) or not sources:
            fail(f"{task_id} has no sourceFiles")
        if not isinstance(evidence, list) or not evidence:
            fail(f"{task_id} has no evidence paths")
        if not isinstance(digests, dict) or set(digests) != set(sources):
            fail(f"{task_id} sourceFileDigests do not match sourceFiles")
        for relative in sources:
            path = str(relative)
            require_file(path, task_id)
            expected = "GENERATED_ARTIFACT" if path in GENERATED_PATHS else sha256_path(ROOT / path)
            if digests.get(path) != expected:
                fail(f"{task_id} source digest mismatch for {path}")
        for relative in evidence:
            require_file(str(relative), task_id)
        phase = str(item.get("phase"))
        bucket = phase_counts.setdefault(
            phase,
            {"tasks": 0, "CODE_DONE": 0, "NO_CHANGE_VERIFIED": 0, "STATIC_PASS": 0, "BLOCKED_ENV": 0, "PENDING_JAX": 0},
        )
        bucket["tasks"] += 1
        bucket[str(item["implementationStatus"])] += 1
        bucket[str(item["staticStatus"])] += 1

    if phase_counts != ledger.get("phaseCounts"):
        fail(f"ledger phaseCounts mismatch: {phase_counts}")
    counts = ledger.get("counts")
    expected_counts = {
        "tasks": 97,
        "CODE_DONE": sum(item.get("implementationStatus") == "CODE_DONE" for item in tasks),
        "NO_CHANGE_VERIFIED": sum(item.get("implementationStatus") == "NO_CHANGE_VERIFIED" for item in tasks),
        "TODO": 0,
        "BLOCKED": 0,
    }
    if counts != expected_counts:
        fail(f"ledger counts mismatch: {counts} expected {expected_counts}")

    fixture_by_id = {item["id"]: item for item in fixture["fixtures"]}
    for item in tasks:
        if item["phase"] == "F":
            fixture_row = fixture_by_id.get(item["id"])
            if not fixture_row:
                fail(f"missing fixture row for {item['id']}")
            if item["implementationStatus"] != fixture_row["status"] or item["staticStatus"] != fixture_row["staticStatus"]:
                fail(f"ledger and phase F fixture disagree for {item['id']}")
    return ledger


def check_provenance(ledger: dict[str, object]) -> None:
    provenance = load(PROVENANCE)
    for key in ("schemaVersion", "plan", "version", "baseRevision", "protectedTagRevision", "sourceInputsDigest"):
        ledger_key = "currentVersion" if key == "version" else key
        if provenance.get(key) != (ledger.get(ledger_key) if key == "version" else ledger.get(key)):
            fail(f"provenance {key} disagrees with ledger")
    for key in ("precommitParentRevision", "precommitInputDigest", "postCommitRevision", "candidateRevisionKind"):
        if provenance.get(key) != ledger.get(key):
            fail(f"provenance {key} disagrees with ledger")
    if provenance.get("candidateRevision") != ledger.get("candidateRevision"):
        fail("provenance candidate revision disagrees with ledger")
    for key, value in {"historicalManifest": "HISTORICAL_REFERENCE_ONLY"}.items():
        section = provenance.get(key)
        if not isinstance(section, dict) or section.get("status") != value:
            fail(f"provenance {key} is not explicitly non-green")
    live = provenance.get("liveManifest")
    allowed_live_statuses = {
        "BLOCKED_ENV_OR_PENDING_JAX",
        "CAPTURED_MATCH_NOT_RELEASE_EVIDENCE",
        "CAPTURED_DRIFT",
    }
    if not isinstance(live, dict) or live.get("status") not in allowed_live_statuses:
        fail("provenance liveManifest status is not an explicit non-release state")
    if live.get("status") == "CAPTURED_MATCH_NOT_RELEASE_EVIDENCE":
        evidence_path = str(live.get("evidencePath", ""))
        require_file(evidence_path, "provenance liveManifest")
        evidence = load(ROOT / evidence_path)
        if evidence.get("status") != "CAPTURED_MATCH_NOT_RELEASE_EVIDENCE":
            fail("live manifest evidence is not a captured comparison match")
        if evidence.get("sourceInputsDigest") != ledger.get("sourceInputsDigest"):
            fail("live manifest evidence sourceInputsDigest is stale")
        if evidence.get("comparison") != "match":
            fail("live manifest evidence does not record a snapshot match")
    historical = provenance["historicalManifest"]
    require_file(str(historical["path"]), "provenance historicalManifest")
    if historical.get("sourceRevision") != "9194bed5b854db037aab1812ce176667c1f73cc5":
        fail("historical manifest source revision was silently changed")
    external = provenance.get("externalEvidence")
    if not isinstance(external, dict) or set(external.values()) != {"PENDING_JAX"}:
        fail("provenance external evidence contains a false green state")
    canonical = provenance.get("canonicalInputs")
    expected = [str(path.relative_to(ROOT)) for path in canonical_input_paths()]
    if canonical != expected:
        fail("provenance canonicalInputs is stale")


def main() -> int:
    fixture = check_fixture()
    check_v1_immutable()
    ledger = check_ledger(fixture)
    check_provenance(ledger)
    blocked = sum(item.get("staticStatus") == "BLOCKED_ENV" for item in ledger["tasks"])
    pending = sum(item.get("staticStatus") == "PENDING_JAX" for item in ledger["tasks"])
    print(
        "PASS [PT601_V2_PHASE_F] "
        f"items=15 ledger=97 provenance=bound blocked_env={blocked} pending_jax={pending} "
        "history=immutable live-manifest=non-green"
    )
    print("NOTE: Xcode consumer builds, Archive, device, visual, performance, CI and formal tag evidence remain PENDING_JAX")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
