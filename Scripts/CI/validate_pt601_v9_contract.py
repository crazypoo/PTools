#!/usr/bin/env python3
"""Validate the PT601-V9 evidence contracts without pretending to build iOS."""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
TASKS = ROOT / "Data/pt601-v9-task-ledger.json"
INVENTORY = ROOT / "Data/pt601-v9-inspector-inventory.json"
CROSSWALK = ROOT / "Data/pt601-v9-behavior-crosswalk.json"
OWNERSHIP = ROOT / "Data/pt601-v9-ownership-audit.json"


def fail(message: str) -> None:
    raise SystemExit(f"FAIL [PT601_V9_CONTRACT] {message}")


def git(*args: str) -> str:
    try:
        return subprocess.run(
            ["git", "-C", str(ROOT), *args],
            check=True,
            capture_output=True,
            text=True,
        ).stdout.strip()
    except (OSError, subprocess.CalledProcessError):
        return ""


def load(path: Path) -> dict:
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (FileNotFoundError, json.JSONDecodeError) as error:
        fail(f"cannot load {path.name}: {error}")
    if not isinstance(value, dict):
        fail(f"{path.name} must contain an object")
    return value


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--report-path", type=Path)
    args = parser.parse_args()

    tasks = load(TASKS)
    inventory = load(INVENTORY)
    crosswalk = load(CROSSWALK)
    ownership = load(OWNERSHIP)

    if tasks.get("plan") != "PT601-V9-001..086":
        fail("task plan boundary mismatch")
    if tasks.get("version") != "6.0.1" or (ROOT / "VERSION").read_text(encoding="utf-8").strip() != "6.0.1":
        fail("VERSION must remain 6.0.1")
    protected = git("rev-parse", "6.0.0^{commit}")
    if not protected or protected != tasks.get("protectedTag"):
        fail("protected 6.0.0 peeled commit is unresolved or changed")

    rows = tasks.get("tasks")
    if not isinstance(rows, list) or [row.get("id") for row in rows] != [f"PT601-V9-{i:03d}" for i in range(1, 87)]:
        fail("task IDs must be ordered PT601-V9-001..086")
    allowed = {"TODO", "IN_PROGRESS", "CODE_DONE", "NO_CHANGE_VERIFIED", "BLOCKED_ENV", "BLOCKED_REQUIREMENT"}
    for row in rows:
        if row.get("status") not in allowed:
            fail(f"unsupported task status: {row.get('id')}")
        if row.get("externalStatus") != "PENDING_JAX":
            fail(f"external status must remain PENDING_JAX: {row.get('id')}")

    files = sorted(path for path in (ROOT / "PooToolsSource/Inspector").rglob("*.swift") if path.is_file())
    inventory_rows = inventory.get("files")
    if not isinstance(inventory_rows, list) or len(inventory_rows) != len(files):
        fail(f"Inspector inventory drift: expected {len(files)} rows")
    inventory_paths = [row.get("path") for row in inventory_rows]
    actual_paths = [path.relative_to(ROOT).as_posix() for path in files]
    if inventory_paths != actual_paths:
        fail("Inspector inventory paths drifted from the live source tree")
    if any(row.get("semanticReviewRequired") is not True for row in inventory_rows):
        fail("inventory must retain explicit semantic-review markers")

    crosswalk_rows = crosswalk.get("rows")
    if crosswalk.get("rowCount") != 54 or not isinstance(crosswalk_rows, list) or len(crosswalk_rows) != 54:
        fail("V8 crosswalk must contain exactly 54 rows")
    if any(row.get("externalStatus") != "PENDING_JAX" for row in crosswalk_rows):
        fail("V8 crosswalk cannot promote external evidence")

    if ownership.get("schema") != "PT601-V9-Ownership-Audit/1":
        fail("ownership audit schema mismatch")
    boundary = ownership.get("targetBoundary")
    if not isinstance(boundary, dict):
        fail("ownership target boundary must be an object")
    if boundary.get("studioBridgeImportsLegacyFacade") is not False:
        fail("StudioBridge must not reverse-depend on PooToolsDEBUG")
    if boundary.get("studioBridgeImportsRuntime") is not True:
        fail("StudioBridge must import the decoupled runtime adapter")
    if boundary.get("inspectorRuntimeDependsOnInspectorUI") is not False:
        fail("InspectorRuntime must not depend on the InspectorUI target")
    counts = ownership.get("counts")
    if not isinstance(counts, dict) or counts.get("inspectorSwiftFileCount") != len(files):
        fail("ownership audit Inspector count drifted from live source")
    if ownership.get("semanticStatus") != "REVIEW_REQUIRED" or ownership.get("externalStatus") != "PENDING_JAX":
        fail("ownership audit must retain semantic and external review boundaries")

    report = {
        "schema": "PT601-V9-Contract-Report/1",
        "plan": "PT601-V9-001..086",
        "candidateSHA": git("rev-parse", "HEAD") or "working-tree",
        "candidateTree": git("write-tree") or "working-tree",
        "protectedTag": protected,
        "taskCount": len(rows),
        "inspectorSwiftFileCount": len(files),
        "v8CrosswalkCount": len(crosswalk_rows),
        "externalEvidence": "PENDING_JAX",
        "deviceAndArchive": "PENDING_JAX",
        "semanticReview": "EXPLICITLY_TRACKED",
    }
    if args.report_path:
        path = args.report_path if args.report_path.is_absolute() else ROOT / args.report_path
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(
        f"PASS [PT601_V9_CONTRACT] tasks={len(rows)} inspectorFiles={len(files)} "
        f"v8Crosswalk={len(crosswalk_rows)} external=PENDING_JAX"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
