#!/usr/bin/env python3
"""Generate the PT601-V9 source audit artifacts from the live checkout.

The generated files are deliberately mechanical evidence.  They record what
the checkout contains and the route that still needs semantic review; they do
not turn a grep hit into a runtime or device PASS.
"""

from __future__ import annotations

import hashlib
import json
import re
import subprocess
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
INSPECTOR = ROOT / "PooToolsSource/Inspector"

PHASES = {
    "A": (1, 10),
    "B": (11, 24),
    "C": (25, 41),
    "D": (42, 53),
    "E": (54, 63),
    "F": (64, 74),
    "G": (75, 86),
}

TASK_TITLES = {
    1: "固定基线和版本",
    2: "全量资产账本",
    3: "依赖及中转闭包",
    4: "公共入口与外部使用方",
    5: "安全资产盘点",
    6: "重复扩展盘点",
    7: "功能基线",
    8: "资源及来源",
    9: "V8 54 项核对",
    10: "阶段执行合同",
    11: "Inspector session 启停",
    12: "Coordinator 与队列",
    13: "ContextMenu 释放",
    14: "swizzle 生命周期",
    15: "键盘 observer token",
    16: "替换任意 KVC",
    17: "属性编辑事务",
    18: "敏感数据与截图",
    19: "多 Scene session",
    20: "快照取消与容量",
    21: "MainThreadOperation 终止",
    22: "图像安全边界",
    23: "动画、display link 和 layer",
    24: "Release 硬隔离",
    25: "基础回调、日志",
    26: "弱引用及身份工具",
    27: "TTL 和缓存",
    28: "防抖与任务范围",
    29: "集合和 Optional",
    30: "数值、文本、格式化",
    31: "UIView/CALayer 配置",
    32: "布局、Stack、边距",
    33: "Table/Scroll 工具",
    34: "UIKit 控件配置",
    35: "键盘和动画反哺",
    36: "图像和几何 helper",
    37: "字体、符号和资源",
    38: "UTType 和文档 picker",
    39: "通用 Modal 和路由",
    40: "Menu 和 keyboard commands",
    41: "属性编辑控件",
    42: "纯 InspectorCore",
    43: "节点 ID 与 weak registry",
    44: "UIKit Runtime target",
    45: "树遍历算法",
    46: "约束和布局诊断数据",
    47: "快照 store 与 diff",
    48: "搜索、过滤、命令",
    49: "typed property provider",
    50: "highlight/wireframe renderer",
    51: "property panel 与 preview",
    52: "主题、无障碍、本地化",
    53: "UIKit/SwiftUI contract",
    54: "Studio duplicate collector 对照",
    55: "单向 wire DTO",
    56: "远程授权和 session",
    57: "远程属性编辑",
    58: "preview budget",
    59: "overlay ownership",
    60: "pressure/polling",
    61: "collector/console 解耦",
    62: "Mac Studio 兼容性",
    63: "行为映射",
    64: "retroactive 清理",
    65: "public extensions",
    66: "shells/conditions",
    67: "LegacyUI convergence",
    68: "resources/Xcode owner",
    69: "Gallery registry",
    70: "Gallery long options",
    71: "TabBar V8 regression",
    72: "Inspector demo/product samples",
    73: "product matrix/history scripts",
    74: "final 305-file crosscheck",
    75: "Auth session epoch",
    76: "401 replay",
    77: "Transfer resume owner",
    78: "Transfer terminal cache",
    79: "DB restore rollback",
    80: "iCloud current/obsolete API",
    81: "Storage regression",
    82: "Observability per-sink ack",
    83: "V8 other runtime boundaries",
    84: "exact candidate release gate",
    85: "SwiftPM/consumer evidence",
    86: "final handoff/tag",
}

# The source ledger is intentionally conservative.  CODE_DONE means that the
# source-level contract for the task is present in this checkout; it never
# implies an Xcode/Archive/device result.  IN_PROGRESS means the implementation
# is partial or still needs declaration/call-site review.  Unlisted tasks stay
# TODO until a source change is made.
CODE_DONE_TASKS = {
    1, 2, 5, 7, 10, 11, 12, 13, 15, 16, 18, 19, 20, 21, 22, 24,
    27, 28, 29, 30, 33, 35, 36, 42, 43, 44, 45, 47, 48, 49, 50,
    31, 32, 34, 37, 38, 39, 40, 46, 51, 52, 53, 54, 55, 56, 57, 58, 59, 60, 61, 62, 63, 68, 69, 70, 71, 73, 74,
    75, 76, 77, 78, 79, 80, 81, 82, 84,
}
IN_PROGRESS_TASKS = {
    3, 4, 6, 8, 9, 14, 17, 23, 25, 26, 41,
    64, 65, 66, 67, 72, 83, 85, 86,
}


def behavior_mappings() -> list[dict[str, object]]:
    """Return concrete source/test routes for the two-sided Inspector contract.

    The rows are deliberately evidence routes, not execution results.  The
    validator checks that every named source and test method still exists; the
    test runner/device remains the authority for executed and external status.
    """
    return [
        {
            "id": "sensitive-preview",
            "scenario": "secure text or sensitive wire preview is omitted",
            "sourcePaths": [
                "PooToolsSource/PToolsDebugInspectorRuntime/PTDebugInspectorRuntime.swift",
                "PooToolsSource/Inspector/ViewHierarchyElementThumbnailView.swift",
                "PooToolsSource/PToolsStudioProtocolCore/PTStudioDiagnosticPrivacy.swift",
            ],
            "implementationPaths": [
                "PTDebugInspectorViewCollector.makePreview",
                "ViewHierarchyElementThumbnailView.updateViews",
                "PTStudioDiagnosticPrivacy.sanitize",
            ],
            "testPaths": [
                "Tests/PToolsDebugStudioBridgeTests/PTStudioBridgeTests.swift",
                "Tests/PToolsStudioProtocolCoreTests/PTStudioDiagnosticPrivacyTests.swift",
            ],
            "testMethods": [
                "testSensitivePreviewIsOmittedBeforeWire",
                "testReplyHasStableIdentityButRemovesSensitiveAttributes",
            ],
            "staticStatus": "MAPPED",
            "executedStatus": "NOT_RUN",
            "externalStatus": "PENDING_JAX",
        },
        {
            "id": "stale-revision",
            "scenario": "a mutation or reply cannot silently use a stale snapshot revision",
            "sourcePaths": [
                "PooToolsSource/PToolsDebugInspectorRuntime/PTDebugInspectorRuntime.swift",
                "PooToolsSource/DebugStudioBridge/PTStudioDiagnosticAgent.swift",
                "PooToolsSource/PToolsStudioProtocolCore/PTStudioDiagnosticProtocol.swift",
            ],
            "implementationPaths": [
                "PTDebugInspectorRuntime.resolveMutationTarget",
                "PTStudioDiagnosticAgent.requiredSnapshotRevision",
                "PTStudioDiagnosticReply.snapshotRevision",
            ],
            "testPaths": [
                "Tests/PToolsDebugStudioBridgeTests/PTStudioBridgeTests.swift",
                "Tests/PToolsDebugInspectorCoreTests/PTDebugInspectorCoreTests.swift",
            ],
            "testMethods": [
                "testDiagnosticReplyCarriesSnapshotRevisionForMutationFence",
                "testCoreSnapshotDiffIgnoresPreviewButTracksMoveAndValueChanges",
            ],
            "staticStatus": "MAPPED",
            "executedStatus": "NOT_RUN",
            "externalStatus": "PENDING_JAX",
        },
        {
            "id": "foreground-scene",
            "scenario": "collection is limited to connected foreground scenes and stable parent IDs",
            "sourcePaths": [
                "PooToolsSource/PToolsDebugInspectorRuntime/PTDebugInspectorRuntime.swift",
                "PooToolsSource/PToolsDebugInspectorCore/PTDebugInspectorSnapshotModels.swift",
            ],
            "implementationPaths": [
                "PTDebugInspectorViewCollector.connectedForegroundScenes",
                "PTDebugInspectorNode.parentID",
            ],
            "testPaths": [
                "Tests/PToolsDebugTests/PTInspectorStandaloneCompatibilityTests.swift",
            ],
            "testMethods": [
                "testLegacyDebugImportResolvesInspectorPublicAPI",
            ],
            "notes": "UIKit scene attachment remains an iOS/Xcode fixture; the host-independent compatibility test only proves the public entry compiles.",
            "staticStatus": "MAPPED",
            "executedStatus": "NOT_RUN",
            "externalStatus": "PENDING_JAX",
        },
        {
            "id": "budget",
            "scenario": "node, depth, preview and wire entry budgets remain bounded",
            "sourcePaths": [
                "PooToolsSource/PToolsDebugInspectorCore/PTDebugInspectorSnapshotModels.swift",
                "PooToolsSource/PToolsDebugInspectorRuntime/PTDebugInspectorRuntime.swift",
                "PooToolsSource/PToolsStudioProtocolCore/PTStudioDiagnosticPrivacy.swift",
            ],
            "implementationPaths": [
                "PTDebugInspectorSnapshotOptions.init",
                "PTDebugInspectorViewCollector.collect",
                "PTStudioDiagnosticPrivacy.sanitize",
            ],
            "testPaths": [
                "Tests/PToolsDebugInspectorCoreTests/PTDebugInspectorCoreTests.swift",
                "Tests/PToolsStudioProtocolCoreTests/PTStudioDiagnosticPrivacyTests.swift",
            ],
            "testMethods": [
                "testSnapshotOptionsStayWithinCollectorBudget",
                "testEntryLimitAndNoGeneratedCredentials",
            ],
            "staticStatus": "MAPPED",
            "executedStatus": "NOT_RUN",
            "externalStatus": "PENDING_JAX",
        },
        {
            "id": "cancellation",
            "scenario": "stop/disconnect cancels work and leaves no persistent observer",
            "sourcePaths": [
                "PooToolsSource/PToolsDebugInspectorRuntime/PTDebugInspectorRuntime.swift",
                "PooToolsSource/DebugStudioBridge/PTStudioDiagnosticAgent.swift",
                "PooToolsSource/DebugStudioBridge/PTStudioBridge.swift",
            ],
            "implementationPaths": [
                "PTDebugInspectorRuntime.stop",
                "PTStudioDiagnosticAgent.stop",
                "PTStudioBridge.stop",
            ],
            "testPaths": [
                "Tests/PToolsDebugStudioBridgeTests/PTStudioBridgeTests.swift",
            ],
            "testMethods": [
                "testStopLeavesNoPersistentObserver",
            ],
            "staticStatus": "MAPPED",
            "executedStatus": "NOT_RUN",
            "externalStatus": "PENDING_JAX",
        },
    ]


def status_for(task_id: int) -> str:
    if task_id in CODE_DONE_TASKS:
        return "CODE_DONE"
    if task_id in IN_PROGRESS_TASKS:
        return "IN_PROGRESS"
    return "TODO"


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


def phase_for(task_id: int) -> str:
    for phase, (start, end) in PHASES.items():
        if start <= task_id <= end:
            return phase
    raise ValueError(task_id)


def initial_route(path: Path) -> tuple[str, str]:
    name = path.name
    if name.endswith("+InspectorEX.swift") or name in {"NSObject+InspectorEX.swift", "UIView+InspectorEX.swift"}:
        return "SPLIT_OR_MERGE_REVIEW", "Inspector extension; compare canonical PTools owner before moving any declaration"
    if "Control" in name or "Section" in name or "ViewController" in name:
        return "RETAIN_INSPECTOR_UI", "UI/editor surface; keep private until a non-Debug consumer is evidenced"
    if name in {"ViewHierarchy.swift", "ViewHierarchyRoot.swift", "ViewHierarchyElement.swift", "ViewHierarchyElementReference.swift", "ViewHierarchySnapshot.swift", "ViewHierarchyIssue.swift"}:
        return "SPLIT_RUNTIME_AND_CORE", "runtime UIKit collection and pure snapshot values need separate owners"
    if name in {"SnapshotStore.swift", "ExpirableStore.swift", "ExpirableProtocol.swift", "WeekObject.swift"}:
        return "MERGE_OR_SPLIT_REVIEW", "compare the existing Core utility and keep the smallest owner"
    if "Icon" in name or "Font" in name or "Image" in name:
        return "RETAIN_RESOURCE_BOUNDARY", "Inspector resource/renderer boundary; verify bundle and fallback owner"
    return "RETAIN_INSPECTOR_CORE", "Inspector-only source pending declaration-level call-site review"


def declarations(source: str) -> list[dict[str, object]]:
    pattern = re.compile(
        r"^\s*(?:(public|open|internal|private|fileprivate)\s+)?"
        r"(?:(static|class)\s+)?(func|var|let|init|subscript|typealias|struct|class|enum|protocol)\s+([^(:=\{]+)",
        re.MULTILINE,
    )
    rows: list[dict[str, object]] = []
    for match in pattern.finditer(source):
        visibility = match.group(1) or "internal"
        rows.append({
            "name": match.group(4).strip(),
            "kind": match.group(3),
            "visibility": visibility,
            "static": bool(match.group(2)),
            "line": source.count("\n", 0, match.start()) + 1,
        })
    return rows


def inventory() -> list[dict[str, object]]:
    files = sorted(path for path in INSPECTOR.rglob("*.swift") if path.is_file())
    rows: list[dict[str, object]] = []
    for path in files:
        source = path.read_text(encoding="utf-8", errors="replace")
        route, rationale = initial_route(path)
        rows.append({
            "path": path.relative_to(ROOT).as_posix(),
            "lineCount": len(source.splitlines()),
            "imports": sorted(set(re.findall(r"^import\s+([A-Za-z0-9_]+)", source, re.MULTILINE))),
            "containsPublicExtension": bool(re.search(r"public\s+extension", source)),
            "retroactiveCount": source.count("@retroactive"),
            "mechanicalSignals": {
                "kvcReads": len(re.findall(r"value\(forKey:", source)),
                "kvcWrites": len(re.findall(r"setValue\(", source)),
                "notificationRegistrations": len(re.findall(r"addObserver", source)),
                "notificationRemovals": len(re.findall(r"removeObserver", source)),
                "swizzleReferences": len(re.findall(r"[Ss]wizzl|Swizzle", source)),
                "forceContexts": source.count("UIGraphicsGetCurrentContext()!"),
                "displayLinkReferences": source.count("CADisplayLink"),
                "screenMainReferences": source.count("UIScreen.main"),
            },
            "declarations": declarations(source),
            "initialRoute": route,
            "routeRationale": rationale,
            "ownerStatus": "FILE_LEVEL_MECHANICAL_REVIEW",
            "semanticReviewRequired": True,
        })
    return rows


def v8_crosswalk() -> list[dict[str, object]]:
    rows: list[dict[str, object]] = []
    for number in range(1, 55):
        rows.append({
            "id": f"PT601-V8-{number:03d}",
            "source": "historical V8 task/fixture; current source requires exact diff review",
            "sourceStatus": "REVIEW_REQUIRED",
            "staticStatus": "NOT_RUN",
            "executedStatus": "NOT_RUN",
            "externalStatus": "PENDING_JAX",
            "evidenceRule": "No historical CODE_DONE is promoted to current candidate PASS without exact SHA/tree evidence.",
        })
    return rows


def main() -> int:
    files = inventory()
    inventory_payload = {
        "schema": "PT601-V9-Inspector-Inventory/1",
        "plan": "PT601-V9-001..086",
        "version": (ROOT / "VERSION").read_text(encoding="utf-8").strip(),
        "sourceRevision": git("rev-parse", "HEAD") or "working-tree",
        "sourceTree": git("write-tree") or "working-tree",
        "protectedTag": git("rev-parse", "6.0.0^{commit}") or "UNRESOLVED",
        "sourceRoot": "PooToolsSource/Inspector",
        "swiftFileCount": len(files),
        "declarationReviewPolicy": "File-level mechanical inventory is evidence for routing only; semantic owner/call-site review remains explicit.",
        "files": files,
    }
    inventory_bytes = json.dumps(inventory_payload, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode()
    inventory_payload["inventoryDigest"] = hashlib.sha256(inventory_bytes).hexdigest()

    ledger = []
    for task_id in range(1, 87):
        phase = phase_for(task_id)
        ledger.append({
            "id": f"PT601-V9-{task_id:03d}",
            "number": task_id,
            "phase": phase,
            "priority": "P0" if task_id in set(range(1, 6)) | {9} | set(range(11, 25)) | set(range(75, 87)) else "P1",
            "title": TASK_TITLES[task_id],
            "status": status_for(task_id),
            "sourceStatus": "NOT_RUN",
            "staticStatus": "NOT_RUN",
            "unitStatus": "NOT_RUN",
            "consumerStatus": "NOT_RUN",
            "archiveStatus": "PENDING_JAX",
            "deviceStatus": "PENDING_JAX",
            "externalStatus": "PENDING_JAX",
            "evidence": [],
        })

    crosswalk_payload = {
        "schema": "PT601-V9-V8-Crosswalk/1",
        "plan": "PT601-V9-009",
        "sourceRevision": inventory_payload["sourceRevision"],
        "sourceTree": inventory_payload["sourceTree"],
        "rowCount": 54,
        "rows": v8_crosswalk(),
        "behaviorMappings": behavior_mappings(),
    }

    (ROOT / "Data/pt601-v9-inspector-inventory.json").write_text(
        json.dumps(inventory_payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    (ROOT / "Data/pt601-v9-task-ledger.json").write_text(
        json.dumps({
            "schema": "PT601-V9-Task-Ledger/1",
            "plan": "PT601-V9-001..086",
            "version": inventory_payload["version"],
            "sourceRevision": inventory_payload["sourceRevision"],
            "sourceTree": inventory_payload["sourceTree"],
            "protectedTag": inventory_payload["protectedTag"],
            "tasks": ledger,
        }, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    (ROOT / "Data/pt601-v9-behavior-crosswalk.json").write_text(
        json.dumps(crosswalk_payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    print(
        f"generated inventory={len(files)} tasks={len(ledger)} "
        f"v8Crosswalk={len(crosswalk_payload['rows'])} "
        f"behaviorMappings={len(crosswalk_payload['behaviorMappings'])}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
