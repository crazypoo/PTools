#!/usr/bin/env python3
"""Build the evidence-driven PT6-P0-001..040 implementation ledger."""

from __future__ import annotations

import hashlib
import json
import csv
import re
import subprocess
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo


ROOT = Path(__file__).resolve().parents[2]
OUTPUT = ROOT / "Data/pt6-p0-status.json"
DOC_OUTPUT = ROOT / "docs/PT6/PT6_P0_001_040_IMPLEMENTATION_STATUS.md"
GATES = ROOT / "report/pt6-p0/gates/index.json"
MATRIX = ROOT / "report/spm/spm_product_matrix.csv"

TASKS = [
    ("PT6-P0-001", "Lock release baseline", "baseline", ["Data/pt6-p0-baseline.json"]),
    ("PT6-P0-002", "Define the 6.0.0 SwiftPM-only boundary", "p0_contract", ["Scripts/CI/validate_pt6_p0_contract.py"]),
    ("PT6-P0-003", "Persist reproducible gate outputs", "gate_evidence", ["Scripts/CI/run_pt6_p0_gates.py"]),
    ("PT6-P0-004", "Unify documentation path policy", "docs_path_migration", ["Scripts/CI/generate_pt6_docs_path_migration.py", "report/docs/PT6_DOCS_PATH_MIGRATION.json"]),
    ("PT6-P0-005", "Migrate the module guides to lowercase docs", "docs_path_case", ["Tests/Fixtures/PT6DocsPathCase/expected.json"]),
    ("PT6-P0-006", "Repair documentation path references", "docs_audit", ["docs/README.md"]),
    ("PT6-P0-007", "Repair script path references", "documentation", ["Scripts/CI/validate_pt6_documentation_gate.py"]),
    ("PT6-P0-008", "Regenerate documentation registries and reports", "documentation", ["report/docs/DOCUMENT_INVENTORY.json", "report/scripts/SCRIPT_INVENTORY.json"]),
    ("PT6-P0-009", "Add the case-sensitive documentation guard", "docs_path_case", ["Scripts/CI/validate_pt6_docs_path_case.py"]),
    ("PT6-P0-010", "Close the documentation phase gate", "documentation", ["Scripts/CI/validate_pt6_documentation_gate.py"]),
    ("PT6-P0-011", "Keep PooToolsNetwork canonical", "p0_contract", ["Package.swift"]),
    ("PT6-P0-012", "Regenerate the canonical Network fixtures", "consumer_negative_contract", ["Tests/SPMConsumerFixtures/Generated/ProductIndex.json"]),
    ("PT6-P0-013", "Repair the Network consumer scheme", "consumer_release", ["Tests/SPMConsumerHost/SPMConsumerHost.xcodeproj/project.pbxproj"]),
    ("PT6-P0-014", "Preserve raw manifest product spelling", "consumer_release", ["Scripts/CI/generate_spm_consumer_host.rb"]),
    ("PT6-P0-015", "Derive the complete product matrix dynamically", "consumer_release", ["Scripts/CI/build_spm_consumer_matrix.sh"]),
    ("PT6-P0-016", "Add positive and negative consumer contracts", "consumer_negative_contract", ["Tests/SPMConsumerFixtures/NegativeContracts.json"]),
    ("PT6-P0-017", "Audit Demo direct package dependencies", "demo_direct_dependencies", ["Scripts/CI/validate_pt6_demo_direct_dependencies.py"]),
    ("PT6-P0-018", "Close SPM and CocoaPods overlap", "p0_contract", ["Podfile.lock", "Package.resolved"]),
    ("PT6-P0-019", "Diagnose SwiftPM resolution by first error", "consumer_release", ["Scripts/CI/run_spm_onepass_audit.sh"]),
    ("PT6-P0-020", "Close the independent consumer phase", "consumer_release", ["Scripts/CI/validate_pt6_consumer_release_contract.py"]),
    ("PT6-P0-021", "Document the PTSecurity policy contract", "p0_contract", ["docs/PT6/PT6_P0_SECURITY_CONTRACT.md"]),
    ("PT6-P0-022", "Separate Keychain lookup and write attributes", "security_typecheck", ["PooToolsSource/Security/PTSecurity.swift"]),
    ("PT6-P0-023", "Handle existing item policy conflicts", "security_tests", ["Tests/PToolsSecurityTests/PTSecurityTests.swift"]),
    ("PT6-P0-024", "Prevent silent protection downgrade", "security_tests", ["PooToolsSource/Security/PTSecurity.swift"]),
    ("PT6-P0-025", "Classify read and delete errors", "security_typecheck", ["PooToolsSource/Security/PTSecurity.swift"]),
    ("PT6-P0-026", "Record encryption compatibility boundaries", "p0_contract", ["docs/PT6/PT6_P0_SECURITY_CONTRACT.md"]),
    ("PT6-P0-027", "Add injectable Security tests", "security_tests", ["Tests/PToolsSecurityTests/PTSecurityTests.swift"]),
    ("PT6-P0-028", "Add CryptoKit regression vectors", "security_tests", ["Tests/PToolsSecurityTests/PTSecurityTests.swift"]),
    ("PT6-P0-029", "Cover Security concurrency and retention", "security_tests", ["Tests/PToolsSecurityTests/PTSecurityTests.swift"]),
    ("PT6-P0-030", "Hand off device Security acceptance to Jax", "p0_contract", ["docs/PT6/PT6_P0_SECURITY_CONTRACT.md"]),
    ("PT6-P0-031", "Generate evidence-driven status ledgers", "gate_evidence", ["Scripts/CI/generate_pt6_p0_status.py", "Scripts/CI/generate_pt6_v3_status.py"]),
    (
        "PT6-P0-032",
        "Refresh API diff evidence",
        "api_diff_evidence",
        [
            "Scripts/CI/generate_pt6_api_diff_evidence.py",
            "report/current/public_api.json",
            "report/pt6-p0/api-diff-evidence.json",
            "report/pt6-p0/api-diff.log",
        ],
    ),
    ("PT6-P0-033", "Enforce the retired-entry contract", "v3_contract", ["Scripts/CI/validate_pt6_v3_contract.py"]),
    ("PT6-P0-034", "Refresh privacy and resource evidence", "privacy", ["PooToolsSource/Resource/PrivacyInfo.xcprivacy", "PooToolsSource/PToolsDevice/PrivacyInfo.xcprivacy"]),
    ("PT6-P0-035", "Record CI toolchain and dependency evidence", "gate_evidence", ["report/pt6-p0/gates/index.json"]),
    ("PT6-P0-036", "Preserve complete matrix status semantics", "consumer_release", ["Scripts/CI/build_spm_consumer_matrix.sh"]),
    ("PT6-P0-037", "Update release README and Changelog", "documentation", ["README.md", "CHANGELOG.md"]),
    ("PT6-P0-038", "Wire the automated release gate", "p0_contract", ["Scripts/CI/quality_gate.sh", "Scripts/CI/quality_gates.yml"]),
    ("PT6-P0-039", "Record the Jax validation handoff", "baseline", ["Data/pt6-p0-baseline.json"]),
    ("PT6-P0-040", "State the 6.0.0 release decision without auto-release", "p0_contract", ["docs/PT6/PT6_P0_001_040_IMPLEMENTATION_STATUS.md"]),
]


def now() -> str:
    return datetime.now(ZoneInfo("Asia/Shanghai")).isoformat(timespec="seconds")


def git(*args: str) -> str:
    result = subprocess.run(["git", "-C", str(ROOT), *args], capture_output=True, text=True)
    return result.stdout.strip()


def input_digest() -> str:
    digest = hashlib.sha256()
    for relative in ("VERSION", "Package.swift", "Package.resolved", "Podfile.lock"):
        path = ROOT / relative
        digest.update(relative.encode())
        digest.update(b"\0")
        if path.is_file():
            digest.update(path.read_bytes())
    return digest.hexdigest()


def gate_index() -> dict:
    try:
        return json.loads(GATES.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return {}


def gate_map(payload: dict) -> dict[str, dict]:
    return {item.get("id"): item for item in payload.get("gates", []) if isinstance(item, dict) and item.get("id")}


def static_status(gate: dict | None) -> str:
    if not gate:
        return "NOT_RUN"
    return {"pass": "PASS", "fail": "FAIL", "blocked_env": "BLOCKED_ENV"}.get(
        str(gate.get("status", "")).lower(), "NOT_RUN"
    )


def consumer_status() -> str:
    if not MATRIX.is_file():
        return "NOT_RUN"
    statuses: list[str] = []
    rows = csv.DictReader(MATRIX.read_text(encoding="utf-8", errors="replace").splitlines())
    for row in rows:
        status = str(row.get("status", "")).strip().lower()
        if status:
            statuses.append(status)
    if not statuses:
        return "NOT_RUN"
    if any(status == "failed" for status in statuses):
        return "FAIL"
    if any(status == "blocked" for status in statuses):
        return "BLOCKED_ENV"
    if all(status == "pass" for status in statuses):
        return "PASS"
    return "NOT_RUN"


def strict_docs_blocker() -> str | None:
    legacy = [path for path in git("ls-files").splitlines() if path.startswith("Docs/")]
    if legacy:
        return f"CASE_ONLY_GIT_INDEX_RENAME: {len(legacy)} Docs/ index entries remain; stage the rename on a case-sensitive checkout"
    return None


def write_document(payload: dict) -> None:
    summary = payload["summary"]
    lines = [
        "# PT6-P0-001～040 实施状态",
        "",
        f"- 版本：`{payload['version']}`",
        f"- 生成时间：`{payload['generatedAt']}`（Asia/Shanghai）",
        f"- 基准 revision：`{payload['baselineRevision']}`",
        f"- 当前 revision：`{payload['workingRevision']}`",
        f"- sourceInputsDigest：`{payload['sourceInputsDigest']}`",
        "- 真机/签名/权限/业务回归：由 Jax 执行，未被本报告冒充通过。",
        "- 本阶段不会自动创建 tag、release 或 push。",
        "",
        "## 汇总",
        "",
        f"- 实施：`{summary['implementation']['CODE_DONE']}/40 CODE_DONE`，`{summary['implementation']['BLOCKED']} BLOCKED`",
        f"- 静态：`{summary['static']['PASS']} PASS`，`{summary['static']['FAIL']} FAIL`，`{summary['static']['BLOCKED_ENV']} BLOCKED_ENV`，`{summary['static']['NOT_RUN']} NOT_RUN`",
        f"- 单元：`{summary['unit']['PASS']} PASS`，`{summary['unit']['BLOCKED_ENV']} BLOCKED_ENV`，`{summary['unit']['NOT_RUN']} NOT_RUN`",
        f"- consumer build：`{summary['consumerBuild']['PASS']} PASS`，`{summary['consumerBuild']['BLOCKED_ENV']} BLOCKED_ENV`，`{summary['consumerBuild']['NOT_RUN']} NOT_RUN`",
        f"- device：`{summary['device']['PENDING_JAX']} PENDING_JAX`，其余为不适用项。",
        "",
        "## 逐项状态",
        "",
        "| 任务 | 实施 | 静态 | 单元 | Consumer | 真机 | 主要证据/阻塞 |",
        "| --- | --- | --- | --- | --- | --- | --- |",
    ]
    for task in payload["tasks"]:
        detail = "; ".join(task["blockers"] or [item.get("log", "artifact") for item in task["evidence"][:2]])
        lines.append(
            f"| `{task['taskID']}` | {task['implementation']} | {task['static']} | {task['unit']} | "
            f"{task['consumerBuild']} | {task['device']} | {detail} |"
        )
    lines.extend([
        "",
        "## 交接结论",
        "",
        "代码与静态门禁按逐项 ledger 记录；任何 `BLOCKED_ENV`、`NOT_RUN`、`PENDING_JAX` 均不计为通过。Jax 完成真机 checklist 后，再决定是否创建 6.0.0 tag/release。",
        "",
    ])
    DOC_OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    DOC_OUTPUT.write_text("\n".join(lines), encoding="utf-8")


def main() -> int:
    gate_payload = gate_index()
    gates = gate_map(gate_payload)
    matrix = consumer_status()
    strict_blocker = strict_docs_blocker()
    baseline = {}
    try:
        baseline = json.loads((ROOT / "Data/pt6-p0-baseline.json").read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        pass
    revision = git("rev-parse", "HEAD") or "working-tree"
    tasks = []
    for task_id, title, gate_id, required_files in TASKS:
        missing = [relative for relative in required_files if not (ROOT / relative).is_file()]
        gate = gates.get(gate_id)
        if gate_id == "baseline":
            static = "PASS" if (ROOT / "Data/pt6-p0-baseline.json").is_file() else "NOT_RUN"
        elif gate_id == "gate_evidence":
            static = "PASS" if GATES.is_file() else "NOT_RUN"
        else:
            static = static_status(gate)
        if gate_id == "consumer_release":
            consumer = matrix
        else:
            consumer = "NOT_APPLICABLE"
        unit = "NOT_APPLICABLE"
        if task_id in {"PT6-P0-023", "PT6-P0-024", "PT6-P0-027", "PT6-P0-028", "PT6-P0-029"}:
            unit = static_status(gates.get("security_tests"))
        device = "PENDING_JAX" if task_id in {
            "PT6-P0-023", "PT6-P0-024", "PT6-P0-025", "PT6-P0-026", "PT6-P0-029", "PT6-P0-030", "PT6-P0-039"
        } else "NOT_APPLICABLE"
        blockers = list(missing)
        if static in {"FAIL", "BLOCKED_ENV", "NOT_RUN"}:
            blockers.append(f"{gate_id}:{static}")
        if task_id in {"PT6-P0-004", "PT6-P0-005"} and strict_blocker:
            blockers.append(strict_blocker)
            if static == "PASS":
                static = "BLOCKED_ENV"
        if consumer in {"FAIL", "BLOCKED_ENV", "NOT_RUN"} and consumer != "NOT_APPLICABLE":
            blockers.append(f"consumer_matrix:{consumer}")
        implementation = "CODE_DONE" if not missing else "BLOCKED"
        evidence = []
        if gate:
            evidence.append({
                "command": gate.get("command"),
                "exitCode": gate.get("exitCode"),
                "status": gate.get("status"),
                "log": gate.get("log"),
            })
        for relative in required_files:
            evidence.append({"artifact": relative, "exists": (ROOT / relative).is_file()})
        tasks.append({
            "taskID": task_id,
            "title": title,
            "implementation": implementation,
            "static": static,
            "unit": unit,
            "consumerBuild": consumer,
            "device": device,
            "sourceRevision": revision,
            "sourceInputsDigest": input_digest(),
            "changedFiles": required_files,
            "evidence": evidence,
            "blockers": blockers,
            "notes": "Real-device validation remains with Jax." if device == "PENDING_JAX" else "",
        })

    def counts(field: str, values: list[str]) -> dict[str, int]:
        return {value: sum(item[field] == value for item in tasks) for value in values}

    payload = {
        "schemaVersion": 1,
        "plan": "PT6-P0-001..040",
        "version": (ROOT / "VERSION").read_text(encoding="utf-8").strip(),
        "generatedAt": now(),
        "baselineRevision": baseline.get("baselineRevision", revision),
        "workingRevision": revision,
        "sourceInputsDigest": input_digest(),
        "gateEvidence": str(GATES.relative_to(ROOT)) if GATES.is_file() else "NOT_RUN",
        "decision": "NO_AUTO_RELEASE",
        "tasks": tasks,
        "summary": {
            "implementation": counts("implementation", ["CODE_DONE", "BLOCKED", "TODO", "IN_PROGRESS", "NOT_APPLICABLE"]),
            "static": counts("static", ["PASS", "FAIL", "BLOCKED_ENV", "PENDING_JAX", "NOT_RUN", "NOT_APPLICABLE"]),
            "unit": counts("unit", ["PASS", "FAIL", "BLOCKED_ENV", "PENDING_JAX", "NOT_RUN", "NOT_APPLICABLE"]),
            "consumerBuild": counts("consumerBuild", ["PASS", "FAIL", "BLOCKED_ENV", "PENDING_JAX", "NOT_RUN", "NOT_APPLICABLE"]),
            "device": counts("device", ["PASS", "FAIL", "BLOCKED_ENV", "PENDING_JAX", "NOT_RUN", "NOT_APPLICABLE"]),
        },
    }
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    write_document(payload)
    print(
        f"generated={OUTPUT} implementation_done={payload['summary']['implementation']['CODE_DONE']}/"
        f"{len(tasks)} static_pass={payload['summary']['static']['PASS']} "
        f"device_pending={payload['summary']['device']['PENDING_JAX']}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
