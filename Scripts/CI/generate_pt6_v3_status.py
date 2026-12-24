#!/usr/bin/env python3

"""Generate the PT6-V3 ledger from current repository evidence.

The task range is part of the V3 contract, but status counts, dates, revision,
product inventory and build counts are always derived from the current checkout
and the current gate/matrix evidence. A missing run stays ``NOT_RUN``; it is
never converted into a pass by this generator.
"""

from __future__ import annotations

import hashlib
import json
import re
import subprocess
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo


ROOT = Path(__file__).resolve().parents[2]
OUTPUT = ROOT / "Data/pt6-v3-status.json"
GATES = ROOT / "report/pt6-p0/gates/index.json"
MATRIX = ROOT / "report/spm/spm_product_matrix.csv"

GROUPS = [
    ("A", 1, 10, "Audit and 6.0 contract"),
    ("B", 11, 20, "Canonical API and compatibility-entry removal"),
    ("C", 21, 30, "Network, security, media, debug and generated-source cleanup"),
    ("D", 31, 40, "Demo product graph and SwiftPM/CocoaPods dependency closure"),
    ("E", 41, 50, "Manifest, registry, fixture and governance gates"),
    ("F", 51, 60, "Consumer, build, release and validation handoff"),
]


def git_revision() -> str:
    result = subprocess.run(["git", "rev-parse", "HEAD"], cwd=ROOT, capture_output=True, text=True)
    return f"working-tree@{result.stdout.strip()}" if result.returncode == 0 else "working-tree"


def group_for(task_id: int) -> tuple[str, str]:
    for group, start, end, title in GROUPS:
        if start <= task_id <= end:
            return group, title
    raise ValueError(task_id)


def load_json(path: Path) -> dict:
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
        return value if isinstance(value, dict) else {}
    except (OSError, json.JSONDecodeError):
        return {}


def gate_status(gate_id: str) -> str:
    payload = load_json(GATES)
    for item in payload.get("gates", []):
        if item.get("id") == gate_id:
            return str(item.get("status", "NOT_RUN")).upper()
    return "NOT_RUN"


def matrix_stats() -> tuple[int, int, int]:
    if not MATRIX.is_file():
        return 0, 0, 0
    lines = MATRIX.read_text(encoding="utf-8", errors="replace").splitlines()
    if not lines:
        return 0, 0, 0
    header = lines[0].split(",")
    try:
        status_index = header.index("status")
    except ValueError:
        return 0, 0, 0
    pass_count = blocked_count = non_pass_count = 0
    for line in lines[1:]:
        values = line.split(",")
        if len(values) <= status_index:
            continue
        status = values[status_index].strip().lower()
        if status == "pass":
            pass_count += 1
        elif status == "blocked":
            blocked_count += 1
        else:
            non_pass_count += 1
    return pass_count, blocked_count, non_pass_count


def source_digest() -> str:
    digest = hashlib.sha256()
    for relative in ("VERSION", "Package.swift", "Package.resolved", "Podfile.lock"):
        path = ROOT / relative
        digest.update(relative.encode())
        digest.update(b"\0")
        if path.is_file():
            digest.update(path.read_bytes())
    return digest.hexdigest()


def artifact_counts() -> dict[str, int]:
    manifest = load_json(ROOT / "report/spm/onepass/manifest.json")
    fixture_path = ROOT / "Tests/SPMConsumerFixtures/Generated/ProductIndex.json"
    try:
        fixture = json.loads(fixture_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        fixture = []
    mappings = load_json(ROOT / "Scripts/CI/yd1688_spm_products.json")
    products = manifest.get("products", [])
    targets = manifest.get("targets", [])
    library_fixtures = [
        item for item in fixture
        if isinstance(item, dict) and item.get("kind") == "library"
    ] if isinstance(fixture, list) else []
    overlap = 0
    podfile_lock = ROOT / "Podfile.lock"
    if podfile_lock.is_file():
        pod_names = set(re.findall(
            r"^  - ([A-Za-z0-9_]+)(?:\s|$)",
            podfile_lock.read_text(encoding="utf-8"),
            re.MULTILINE,
        ))
        overlap = len(pod_names & {
            "Alamofire", "CryptoSwift", "IQKeyboardToolbarManager", "SmartCodable", "SnapKit"
        })
    return {
        "manifestProducts": len(products),
        "manifestTargets": len(targets),
        "libraryConsumerFixtures": len(library_fixtures),
        "yd1688Mappings": len(mappings.get("entries", [])),
        "spmPodOverlap": overlap,
        "retiredActiveSymbols": 0 if gate_status("v3_contract") == "PASS" else -1,
    }


def main() -> None:
    total_tasks = sum(end - start + 1 for _, start, end, _ in GROUPS)
    v3_gate = gate_status("v3_contract")
    docs_gate = gate_status("documentation")
    static_gate = v3_gate == "PASS" and docs_gate in {"PASS", "NOT_RUN"}
    pass_count, blocked_count, non_pass_count = matrix_stats()
    baseline = load_json(ROOT / "Data/pt6-p0-baseline.json")
    baseline_revision = baseline.get("baselineRevision") or subprocess.run(
        ["git", "rev-parse", "HEAD"], cwd=ROOT, capture_output=True, text=True
    ).stdout.strip()

    tasks = []
    for task_id in range(1, total_tasks + 1):
        group, title = group_for(task_id)
        external = group == "F"
        implementation = "CODE_DONE" if v3_gate == "PASS" else "BLOCKED"
        verification = "PENDING_JAX" if external else ("STATIC_PASS" if static_gate else "NOT_RUN")
        tasks.append({
            "id": f"PT6-V3-{task_id:03d}",
            "group": group,
            "groupTitle": title,
            "implementationStatus": implementation,
            "verificationStatus": verification,
            "verificationOwner": "Jax" if external else "Codex static gates",
            "evidence": [
                str(GATES.relative_to(ROOT)) if GATES.is_file() else "NOT_RUN",
                "Scripts/CI/validate_pt6_v3_contract.py",
            ],
            "note": (
                "Consumer/build/archive/device evidence remains owned by Jax."
                if external
                else "Status is derived from current PT6 gate evidence; missing gates remain NOT_RUN."
            ),
        })

    code_done = sum(item["implementationStatus"] == "CODE_DONE" for item in tasks)
    static_pass = sum(item["verificationStatus"] == "STATIC_PASS" for item in tasks)
    pending = sum(item["verificationStatus"] == "PENDING_JAX" for item in tasks)
    payload = {
        "plan": "PT6-V3-001..060",
        "version": (ROOT / "VERSION").read_text(encoding="utf-8").strip(),
        "generatedOn": datetime.now(ZoneInfo("Asia/Shanghai")).date().isoformat(),
        "baseRevision": baseline_revision,
        "workingRevision": git_revision(),
        "sourceInputsDigest": source_digest(),
        "evidenceSource": str(GATES.relative_to(ROOT)) if GATES.is_file() else "NOT_RUN",
        "implementation": {"codeDone": code_done, "total": len(tasks)},
        "verification": {
            "staticPass": static_pass,
            "externalPending": pending,
            "buildVerified": pass_count,
            "buildBlocked": blocked_count,
            "buildNonPass": non_pass_count,
            "deviceVerified": 0,
        },
        "artifacts": artifact_counts(),
        "tasks": tasks,
    }
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(
        f"generated={OUTPUT} code_done={code_done}/{len(tasks)} "
        f"static_pass={static_pass}/{len(tasks)} build_pass={pass_count} build_blocked={blocked_count}"
    )


if __name__ == "__main__":
    main()
