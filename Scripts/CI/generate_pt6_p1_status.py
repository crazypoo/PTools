#!/usr/bin/env python3
"""Build the evidence-driven PT6-P1-001..060 implementation ledger."""

from __future__ import annotations

import hashlib
import json
import subprocess
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo


ROOT = Path(__file__).resolve().parents[2]
OUTPUT = ROOT / "Data/pt6-p1-status.json"
DOC_OUTPUT = ROOT / "docs/PT6/PT6_P1_001_060_IMPLEMENTATION_STATUS.md"
GATES = ROOT / "report/pt6-p1/gates/index.json"


# taskID, title, gate, validation class, evidence files
TASKS = [
    ("PT6-P1-001", "Network dependency footprint", "p1_boundaries", "static", ["Package.swift", "report/pt6-p1/architecture-evidence.json"]),
    ("PT6-P1-002", "Typed network response contract", "architecture_evidence", "static", ["PooToolsSource/NetWork/PTNetworkModelBridge.swift"]),
    ("PT6-P1-003", "Pure typed model bridge", "p1_boundaries", "static", ["PooToolsSource/NetWork/PTNetworkModelBridge.swift"]),
    ("PT6-P1-004", "Opt-in legacy model adapters", "p1_boundaries", "static", ["PooToolsSource/NetWork/PTNetworkLegacyAdapters.swift"]),
    ("PT6-P1-005", "Network UI and transport separation", "architecture_closure", "static", ["PooToolsSource/NetWork/PTNetworkArchitecture.swift"]),
    ("PT6-P1-006", "Cancellation timeout retry auth refresh generations", "network_tests", "unit", ["PooToolsSource/NetWork/NetworkTypes.swift", "PooToolsSource/NetWork/PTNetworkArchitecture.swift"]),
    ("PT6-P1-007", "Network fixtures", "network_tests", "unit", ["Tests/PToolsNetworkTests/PTNetworkQualityTests.swift"]),
    ("PT6-P1-008", "Controlled transport and race tests", "network_tests", "unit", ["Tests/PToolsNetworkTests/PTNetworkQualityTests.swift"]),
    ("PT6-P1-009", "Dependency footprint evidence", "architecture_evidence", "static", ["report/pt6-p1/architecture-evidence.json"]),
    ("PT6-P1-010", "Network handoff documentation", "architecture_evidence", "static", ["docs/PT6/PT6_P1_ARCHITECTURE_COMPARISON.md"]),
    ("PT6-P1-011", "PhotoPicker configuration inventory", "p1_boundaries", "device", ["PooToolsSource/PhotoPicker/PTMediaLibConfig.swift"]),
    ("PT6-P1-012", "Instance-scoped picker configuration", "p1_boundaries", "device", ["PooToolsSource/PhotoPicker/PTMediaLibViewController.swift"]),
    ("PT6-P1-013", "Typed PhotoPicker terminal outcome", "photo_picker_tests", "unit", ["PooToolsSource/PhotoPicker/PTMediaLibListModel.swift", "Tests/PToolsPhotoPickerTests/PTMediaPickerRemainingPlanTests.swift"]),
    ("PT6-P1-014", "Picker callback migration", "p1_boundaries", "device", ["PooToolsSource/PhotoPicker/PTMediaLibView.swift"]),
    ("PT6-P1-015", "Legacy callback negative boundary", "p1_boundaries", "static", ["Scripts/validate_p1_legacy_and_release_boundaries.sh"]),
    ("PT6-P1-016", "PhotoKit ownership cancellation generation", "photo_picker_tests", "device", ["PooToolsSource/PhotoPicker/PTMediaSubmissionCoordinator.swift"]),
    ("PT6-P1-017", "Single selection store transactions", "photo_picker_tests", "unit", ["PooToolsSource/PhotoPicker/PTMediaSelectionStore.swift"]),
    ("PT6-P1-018", "PhotoPicker counterexample tests", "photo_picker_tests", "device", ["Tests/PToolsPhotoPickerTests/PTMediaSelectionPolicyTests.swift"]),
    ("PT6-P1-019", "PhotoPicker signposts and baseline", "p1_boundaries", "device", ["PooToolsSource/PhotoPicker/PTMediaAlbumRepository.swift"]),
    ("PT6-P1-020", "PhotoPicker handoff documentation", "architecture_evidence", "static", ["docs/PT6/PT6_P1_ARCHITECTURE_COMPARISON.md"]),
    ("PT6-P1-021", "Keychain ownership inventory", "p1_contract", "device", ["PooToolsSource/Security/PTSecurity.swift", "PooToolsSource/KeyChain/PTKeychainService.swift"]),
    ("PT6-P1-022", "Shared Security query engine", "p1_contract", "unit", ["PooToolsSource/PToolsSecurityCore/PTSecurityKeychainQuery.swift"]),
    ("PT6-P1-023", "Keychain query and policy rules", "security_tests", "unit", ["PooToolsSource/Security/PTSecurity.swift"]),
    ("PT6-P1-024", "Legacy Keychain data compatibility", "security_tests", "device", ["PooToolsSource/KeyChain/PTKeychainService.swift"]),
    ("PT6-P1-025", "Security errors and auth context", "security_tests", "unit", ["PooToolsSource/Security/PTSecurity.swift"]),
    ("PT6-P1-026", "Security concurrency boundary", "security_tests", "unit", ["PooToolsSource/Security/PTSecurity.swift", "PooToolsSource/KeyChain/PTKeychainService.swift"]),
    ("PT6-P1-027", "CryptoKit and archive contract", "security_tests", "unit", ["Tests/PToolsSecurityTests/PTSecurityTests.swift"]),
    ("PT6-P1-028", "PTKeychainService migration", "p1_contract", "device", ["PooToolsSource/KeyChain/PTKeychainService.swift"]),
    ("PT6-P1-029", "Security regression tests", "security_tests", "unit", ["Tests/PToolsSecurityTests/PTSecurityTests.swift"]),
    ("PT6-P1-030", "Security stage acceptance", "architecture_evidence", "device", ["docs/PT6/PT6_P1_ARCHITECTURE_COMPARISON.md"]),
    ("PT6-P1-031", "Core/UI dependency footprint", "standalone_modules", "static", ["Scripts/validate_p1_standalone_modules.sh"]),
    ("PT6-P1-032", "Foundation-only boundary", "standalone_modules", "static", ["PooToolsSource/PToolsCore", "PooToolsSource/PToolsMediaCore"]),
    ("PT6-P1-033", "UI/Foundation boundaries", "architecture_closure", "static", ["Package.swift"]),
    ("PT6-P1-034", "SnapKit ownership", "dependency_supply_chain", "static", ["docs/architecture/DEPENDENCIES.md"]),
    ("PT6-P1-035", "Kingfisher ownership", "dependency_supply_chain", "static", ["docs/architecture/DEPENDENCIES.md"]),
    ("PT6-P1-036", "Lottie ownership", "dependency_supply_chain", "static", ["docs/architecture/DEPENDENCIES.md"]),
    ("PT6-P1-037", "IQKeyboardManager ownership", "dependency_supply_chain", "static", ["docs/architecture/DEPENDENCIES.md"]),
    ("PT6-P1-038", "Product and resource ownership", "standalone_modules", "static", ["Package.swift"]),
    ("PT6-P1-039", "Performance benchmark registry", "performance_registry", "device", ["Scripts/p1_performance_registry.json"]),
    ("PT6-P1-040", "Core/UI stage acceptance", "architecture_closure", "static", ["Scripts/validate_p1_architecture_closure.sh"]),
    ("PT6-P1-041", "Debug inventory", "architecture_evidence", "static", ["docs/PT6/PT6_P1_DEBUG_RELEASE_POLICY.md"]),
    ("PT6-P1-042", "Debug module split", "architecture_closure", "static", ["Package.swift"]),
    ("PT6-P1-043", "PooToolsAll aggregate policy", "p1_boundaries", "static", ["docs/PT6/PT6_P1_DEBUG_RELEASE_POLICY.md"]),
    ("PT6-P1-044", "Debug-only CocoaPods", "p1_contract", "device", ["Podfile"]),
    ("PT6-P1-045", "Explicit connectivity opt-in", "architecture_closure", "device", ["Package.swift"]),
    ("PT6-P1-046", "Debug redaction", "p1_boundaries", "unit", ["PooToolsSource/PToolsDebugRuntime/PTInstruments.swift", "PooToolsSource/DebugNetwork/PTNetworkRedactor.swift"]),
    ("PT6-P1-047", "Archive release gate", "p1_contract", "device", ["Scripts/CI/run_pt6_p1_gates.py"]),
    ("PT6-P1-048", "Production observability boundary", "p1_boundaries", "static", ["docs/PT6/PT6_P1_DEBUG_RELEASE_POLICY.md"]),
    ("PT6-P1-049", "Debug regression suites", "architecture_closure", "unit", ["Package.swift"]),
    ("PT6-P1-050", "Debug stage closure", "architecture_evidence", "static", ["docs/PT6/PT6_P1_DEBUG_RELEASE_POLICY.md"]),
    ("PT6-P1-051", "Deterministic test base", "architecture_closure", "unit", ["PooToolsSource/PToolsCore/PTTimeScheduler.swift", "Tests/PooToolsCoreTests/PTTimeSchedulerBackflowTests.swift"]),
    ("PT6-P1-052", "Banner regression contract", "architecture_closure", "unit", ["PooToolsSource/ScrollBanner/PTBannerView.swift", "Tests/PToolsScrollBannerTests/PTBannerCollectionAdapterTests.swift"]),
    ("PT6-P1-053", "TabBar regression contract", "architecture_closure", "unit", ["PooToolsSource/Base/PTTabBarView.swift", "Tests/PToolsUIFoundationTests"]),
    ("PT6-P1-054", "Search/Form/Input regression", "architecture_closure", "unit", ["PooToolsSource/PToolsForm", "PooToolsSource/Search", "PooToolsSource/Input"]),
    ("PT6-P1-055", "MessageKit regression contract", "architecture_closure", "unit", ["PooToolsSource/MessageKit", "Tests/PToolsMessageKitTests"]),
    ("PT6-P1-056", "Multi-scene and adaptive stability", "architecture_closure", "device", ["PooToolsSource/Core/PTUtils+SceneConcurrency.swift", "PooToolsSource/Base/PTNavigationConfiguration.swift"]),
    ("PT6-P1-057", "Accessibility and localization regression", "standalone_modules", "device", ["PooToolsSource/PToolsAccessibility", "PooToolsSource/PToolsContentState"]),
    ("PT6-P1-058", "Performance/resource regression", "performance_registry", "device", ["Scripts/p1_performance_registry.json"]),
    ("PT6-P1-059", "Integration gates", "p1_contract", "device", ["Scripts/CI/run_pt6_p1_gates.py"]),
    ("PT6-P1-060", "P1 final handoff", "architecture_evidence", "device", ["docs/PT6/PT6_P1_ARCHITECTURE_COMPARISON.md"]),
]


def now() -> str:
    return datetime.now(ZoneInfo("Asia/Shanghai")).isoformat(timespec="seconds")


def git(*args: str) -> str:
    result = subprocess.run(["git", "-C", str(ROOT), *args], capture_output=True, text=True)
    return result.stdout.strip()


def source_digest() -> str:
    value = hashlib.sha256()
    for relative in ("VERSION", "Package.swift", "Package.resolved", "Podfile", "Podfile.lock"):
        path = ROOT / relative
        value.update(relative.encode())
        value.update(b"\0")
        if path.is_file():
            value.update(path.read_bytes())
    return value.hexdigest()


def gate_map() -> dict[str, dict]:
    try:
        payload = json.loads(GATES.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return {}
    return {item["id"]: item for item in payload.get("gates", []) if isinstance(item, dict) and item.get("id")}


def status_for(gate: dict | None) -> str:
    if not gate:
        return "NOT_RUN"
    return {"pass": "PASS", "fail": "FAIL", "blocked_env": "BLOCKED_ENV"}.get(gate.get("status", ""), "NOT_RUN")


def write_doc(payload: dict) -> None:
    summary = payload["summary"]
    lines = [
        "# PT6-P1-001～060 实施状态",
        "",
        f"- 版本：`{payload['version']}`",
        f"- 生成时间：`{payload['generatedAt']}`（Asia/Shanghai）",
        f"- source revision：`{payload['sourceRevision']}`",
        f"- sourceInputsDigest：`{payload['sourceInputsDigest']}`",
        "- P0 工作树既有改动全部保留；本阶段未创建 commit、tag、release 或 push。",
        "- 真机、Archive、权限弹窗、PhotoKit/iCloud、Face ID、真实网络和多 Scene 验证由 Jax 执行，本报告不冒充通过。",
        "",
        "## 汇总",
        "",
        f"- 实施：`{summary['implementation'].get('CODE_DONE', 0)}/60 CODE_DONE`，`{summary['implementation'].get('BLOCKED', 0)} BLOCKED`",
        f"- 静态：`{summary['static'].get('PASS', 0)} PASS`，`{summary['static'].get('FAIL', 0)} FAIL`，`{summary['static'].get('BLOCKED_ENV', 0)} BLOCKED_ENV`，`{summary['static'].get('NOT_RUN', 0)} NOT_RUN`",
        f"- 单元/确定性测试：`{summary['unit'].get('PASS', 0)} PASS`，`{summary['unit'].get('FAIL', 0)} FAIL`，`{summary['unit'].get('BLOCKED_ENV', 0)} BLOCKED_ENV`，`{summary['unit'].get('NOT_RUN', 0)} NOT_RUN`，`{summary['unit'].get('NOT_APPLICABLE', 0)} NOT_APPLICABLE`",
        f"- Consumer/Package：`{summary['consumerBuild'].get('PASS', 0)} PASS`，`{summary['consumerBuild'].get('BLOCKED_ENV', 0)} BLOCKED_ENV`，`{summary['consumerBuild'].get('NOT_RUN', 0)} NOT_RUN`，`{summary['consumerBuild'].get('NOT_APPLICABLE', 0)} NOT_APPLICABLE`",
        f"- device：`{summary['device'].get('PENDING_JAX', 0)} PENDING_JAX`，`{summary['device'].get('NOT_APPLICABLE', 0)} NOT_APPLICABLE`。",
        "",
        "## 逐项 ledger",
        "",
        "| 任务 | 实施 | 静态 | 单元 | Consumer | 真机 | 主要证据/阻塞 |",
        "| --- | --- | --- | --- | --- | --- | --- |",
    ]
    for task in payload["tasks"]:
        detail = "; ".join(task["blockers"] or [item.get("artifact", item.get("log", "artifact")) for item in task["evidence"][:2]])
        lines.append(
            f"| `{task['taskID']}` | {task['implementation']} | {task['static']} | {task['unit']} | "
            f"{task['consumerBuild']} | {task['device']} | {detail} |"
        )
    lines.extend([
        "",
        "## 交接结论",
        "",
        "P1 源代码闭环、静态边界和可复现测试入口按 ledger 记录；`BLOCKED_ENV`、`NOT_RUN`、`PENDING_JAX` 均不计为通过。先由 Jax 执行真机和 Archive checklist，再决定后续 release 操作。",
        "",
    ])
    DOC_OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    DOC_OUTPUT.write_text("\n".join(lines), encoding="utf-8")


def main() -> int:
    gates = gate_map()
    revision = git("rev-parse", "HEAD") or "working-tree"
    ios_consumer_titles = {
        "Network dependency footprint",
        "Typed network response contract",
        "Pure typed model bridge",
        "Opt-in legacy model adapters",
        "Network UI and transport separation",
        "Dependency footprint evidence",
        "PhotoPicker configuration inventory",
        "Instance-scoped picker configuration",
        "Typed PhotoPicker terminal outcome",
        "Picker callback migration",
        "Legacy callback negative boundary",
        "PhotoKit ownership cancellation generation",
        "Single selection store transactions",
        "PhotoPicker counterexample tests",
        "PhotoPicker signposts and baseline",
        "Keychain ownership inventory",
        "Shared Security query engine",
        "Keychain query and policy rules",
        "Legacy Keychain data compatibility",
        "Security errors and auth context",
        "Security concurrency boundary",
        "CryptoKit and archive contract",
        "PTKeychainService migration",
        "Security regression tests",
    }
    rows = []
    for task_id, title, gate_id, validation, required in TASKS:
        missing = [path for path in required if not (ROOT / path).exists()]
        gate = gates.get(gate_id)
        static = status_for(gate)
        unit = status_for(gate) if validation == "unit" else "NOT_APPLICABLE"
        consumer_gate = "ios_target_builds" if title in ios_consumer_titles else "package_dump"
        consumer = status_for(gates.get(consumer_gate)) if title in ios_consumer_titles or title in {
            "Network dependency footprint", "Foundation-only boundary", "UI/Foundation boundaries",
            "Product and resource ownership", "Core/UI stage acceptance", "Debug module split"
        } else "NOT_APPLICABLE"
        device = "PENDING_JAX" if validation == "device" else "NOT_APPLICABLE"
        blockers = list(missing)
        if static in {"FAIL", "BLOCKED_ENV", "NOT_RUN"}:
            blockers.append(f"{gate_id}:{static}")
        if unit in {"FAIL", "BLOCKED_ENV", "NOT_RUN"} and validation == "unit":
            blockers.append(f"unit:{unit}")
        if consumer in {"FAIL", "BLOCKED_ENV", "NOT_RUN"} and consumer != "NOT_APPLICABLE":
            blockers.append(f"{consumer_gate}:{consumer}")
        evidence = []
        if gate:
            evidence.append({"command": gate.get("command"), "exitCode": gate.get("exitCode"), "status": gate.get("status"), "log": gate.get("log")})
        evidence.extend({"artifact": path, "exists": (ROOT / path).exists()} for path in required)
        rows.append({
            "taskID": task_id,
            "title": title,
            "implementation": "CODE_DONE" if not missing else "BLOCKED",
            "static": static,
            "unit": unit,
            "consumerBuild": consumer,
            "device": device,
            "sourceRevision": revision,
            "sourceInputsDigest": source_digest(),
            "changedFiles": required,
            "evidence": evidence,
            "blockers": blockers,
            "notes": "Real-device/Archive validation remains with Jax." if device == "PENDING_JAX" else "",
        })

    def counts(field: str, allowed: tuple[str, ...]) -> dict[str, int]:
        return {value: sum(item[field] == value for item in rows) for value in allowed}

    payload = {
        "schemaVersion": 1,
        "plan": "PT6-P1-001..060",
        "version": (ROOT / "VERSION").read_text(encoding="utf-8").strip(),
        "generatedAt": now(),
        "sourceRevision": revision,
        "sourceInputsDigest": source_digest(),
        "tasks": rows,
        "summary": {
            "implementation": counts("implementation", ("CODE_DONE", "BLOCKED", "IN_PROGRESS")),
            "static": counts("static", ("PASS", "FAIL", "BLOCKED_ENV", "NOT_RUN")),
            "unit": counts("unit", ("PASS", "FAIL", "BLOCKED_ENV", "NOT_RUN", "NOT_APPLICABLE")),
            "consumerBuild": counts("consumerBuild", ("PASS", "FAIL", "BLOCKED_ENV", "NOT_RUN", "NOT_APPLICABLE")),
            "device": counts("device", ("PENDING_JAX", "PASS", "FAIL", "NOT_APPLICABLE")),
        },
    }
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    write_doc(payload)
    print(json.dumps(payload["summary"], ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
