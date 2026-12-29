#!/usr/bin/env python3
"""Materialize V9 -> V10 closure evidence without rewriting the V9 ledger."""

from __future__ import annotations

import hashlib
import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
ROUTING = ROOT / "Data" / "pt601-v10-v9-continuation-routing.json"
V9_LEDGER = ROOT / "Data" / "pt601-v9-task-ledger.json"
V10_LEDGER = ROOT / "Data" / "pt601-v10-task-ledger.json"
OUTPUT = ROOT / "Data" / "pt601-v10-v9-closure-evidence.json"


EVIDENCE_BY_SUCCESSOR = {
    "PT601-V10-010": ["Package.swift", "Scripts/CI/validate_pt601_spm_graph.py"],
    "PT601-V10-011": ["Data/pt601-v10-inspector-owner-audit.json"],
    "PT601-V10-012": ["PooToolsSource/Inspector/Inspector.swift", "PooToolsSource/Inspector/UIImage+InspectorEX.swift"],
    "PT601-V10-013": ["PooToolsSource/Inspector/BaseFormControl.swift"],
    "PT601-V10-016": ["PooToolsSource/PToolsDebugInspectorRuntime/PTDebugInspectorRuntime.swift"],
    "PT601-V10-017": ["PooToolsSource/PToolsDebugInspectorCore/PTDebugInspectorSnapshotModels.swift"],
    "PT601-V10-020": ["PooToolsSource/PToolsDebugInspectorRuntime/PTDebugInspectorRuntime.swift"],
    "PT601-V10-021": ["PooToolsSource/Inspector/Inspector.swift"],
    "PT601-V10-022": ["PooToolsSource/Inspector/PTDebugInspectorHighlight.swift"],
    "PT601-V10-023": ["Package.swift", "Tests/SPMConsumerHost/SPMConsumerHost.xcodeproj/project.pbxproj"],
    "PT601-V10-024": ["Data/pt601-v10-inspector-owner-audit.json"],
    "PT601-V10-025": ["PooTools/PTDemoCatalog.swift", "Tests/PToolsDebugInspectorCoreTests/"],
    "PT601-V10-057": ["Data/pt601-v9-behavior-crosswalk.json", "Scripts/CI/validate_pt601_v9_behavior_crosswalk.py"],
    "PT601-V10-062": ["Tests/SPMConsumerHost/", "Scripts/CI/validate_pt601_spm_graph.py"],
    "PT601-V10-064": ["docs/PT601/PT601_V10_IMPLEMENTATION_STATUS.md"],
}


def digest(value: object) -> str:
    payload = json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode()
    return hashlib.sha256(payload).hexdigest()


def main() -> None:
    routing = json.loads(ROUTING.read_text())
    v9 = {task["id"]: task for task in json.loads(V9_LEDGER.read_text())["tasks"]}
    v10 = {task["id"]: task for task in json.loads(V10_LEDGER.read_text())["tasks"]}
    rows = []
    for route in routing["routes"]:
        successors = []
        for successor_id in route["successorTasks"]:
            task = v10[successor_id]
            successors.append(
                {
                    "id": successor_id,
                    "sourceStatus": task.get("sourceStatus"),
                    "staticStatus": task.get("staticStatus"),
                    "evidencePaths": EVIDENCE_BY_SUCCESSOR.get(successor_id, []),
                }
            )
        source_closed = all(item["sourceStatus"] in {"CODE_DONE", "NO_CHANGE_VERIFIED"} for item in successors)
        static_pass = all(item["staticStatus"] == "PASS" for item in successors)
        rows.append(
            {
                "sourceTask": route["source"],
                "sourceHistoricalStatus": v9[route["source"]]["status"],
                "successors": successors,
                "closureStatus": "SOURCE_CLOSED_STATIC_PASS" if source_closed and static_pass else "REVIEW_REQUIRED",
                "externalStatus": "PENDING_JAX",
                "evidenceRule": "V9 ledger is immutable; closure is evidenced by current V10 successor source/static status and cited paths.",
            }
        )

    report = {
        "schema": "PT601-V10-V9-Closure-Evidence/1",
        "plan": "PT601-V10-063",
        "sourceLedger": "Data/pt601-v9-task-ledger.json",
        "routing": "Data/pt601-v10-v9-continuation-routing.json",
        "v9LedgerUnchanged": True,
        "rowCount": len(rows),
        "sourceClosedCount": sum(row["closureStatus"] == "SOURCE_CLOSED_STATIC_PASS" for row in rows),
        "externalStatus": "PENDING_JAX",
        "rows": rows,
    }
    report["evidenceDigest"] = digest(report)
    OUTPUT.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n")
    print(
        f"PASS [PT601_V10_V9_CLOSURE_EVIDENCE] rows={len(rows)} "
        f"sourceClosed={report['sourceClosedCount']} v9LedgerUnchanged=true"
    )


if __name__ == "__main__":
    main()
