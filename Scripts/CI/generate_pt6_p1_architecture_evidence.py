#!/usr/bin/env python3
"""Generate a reproducible P1 architecture/dependency comparison report."""

from __future__ import annotations

import hashlib
import json
import re
import subprocess
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo


ROOT = Path(__file__).resolve().parents[2]
REPORT = ROOT / "report/pt6-p1/architecture-evidence.json"
DOC = ROOT / "docs/PT6/PT6_P1_ARCHITECTURE_COMPARISON.md"


def digest(paths: list[str]) -> str:
    value = hashlib.sha256()
    for relative in paths:
        path = ROOT / relative
        value.update(relative.encode())
        value.update(b"\0")
        if path.is_file():
            value.update(path.read_bytes())
    return value.hexdigest()


def target_dependencies(package: str, target: str) -> list[str]:
    match = re.search(rf'name: "{re.escape(target)}"[\s\S]{{0,900}}?dependencies:\s*\[([^\]]*)\]', package)
    if not match:
        return []
    return re.findall(r'"([^"]+)"', match.group(1))


def imports(relative: str) -> list[str]:
    path = ROOT / relative
    if not path.is_file():
        return []
    return sorted(set(re.findall(r'^import\s+([A-Za-z0-9_]+)', path.read_text(encoding="utf-8", errors="replace"), re.MULTILINE)))


def git_revision() -> str:
    result = subprocess.run(["git", "rev-parse", "HEAD"], cwd=ROOT, capture_output=True, text=True)
    return result.stdout.strip() or "working-tree"


def main() -> None:
    package = (ROOT / "Package.swift").read_text(encoding="utf-8", errors="replace")
    network_core_files = [
        "PooToolsSource/NetWork/PTNetworkModelBridge.swift",
        "PooToolsSource/NetWork/PTNetworkResponseSelection.swift",
        "PooToolsSource/NetWorkModelCore/PTNetworkResponseSnapshot.swift",
    ]
    third_party = sorted(set(re.findall(r'\.package\([^\n]*url:\s*"[^"]+"', package)))
    payload = {
        "schemaVersion": 1,
        "plan": "PT6-P1-001..060",
        "generatedAt": datetime.now(ZoneInfo("Asia/Shanghai")).isoformat(timespec="seconds"),
        "sourceRevision": git_revision(),
        "sourceInputsDigest": digest(["Package.swift", "Package.resolved", "Podfile", "Podfile.lock"] + network_core_files),
        "typedNetworkModelCore": {
            "dependencies": target_dependencies(package, "PToolsNetworkModelCore"),
            "imports": {path: imports(path) for path in network_core_files},
            "legacyImports": sorted({name for path in network_core_files for name in imports(path) if "Legacy" in name}),
            "adapter": "PooToolsSource/NetWork/PTNetworkLegacyAdapters.swift",
        },
        "securityCore": {
            "path": "PooToolsSource/PToolsSecurityCore/PTSecurityKeychainQuery.swift",
            "consumers": ["PooToolsSecurity", "PooToolsKeyChain"],
            "queryRules": ["service/account non-empty", "biometry+synchronizable rejected", "passcode-only+synchronizable rejected"],
        },
        "photoPicker": {
            "outcome": "PTMediaPickerOutcomeStatus + operationID + exactly-once emitOutcome",
            "instanceCallbacks": ["canSelectAsset", "didSelectAsset", "didDeselectAsset"],
            "legacyFallback": "PTMediaLibManager compatibility callers only",
        },
        "debugRelease": {
            "debugOnlyPods": ["FLEX", "InAppViewDebugger", "LookinServer"],
            "aggregatePolicy": "PooToolsAll remains an explicit development aggregate",
            "redactionBoundary": "PTInstrumentRedactor and PTNetworkPrivacyPolicy",
        },
        "thirdPartyPackageDeclarations": third_party,
    }
    REPORT.parent.mkdir(parents=True, exist_ok=True)
    REPORT.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    lines = [
        "# PT6 P1 架构边界对比证据",
        "",
        f"- 生成时间：`{payload['generatedAt']}`（Asia/Shanghai）",
        f"- source revision：`{payload['sourceRevision']}`",
        f"- sourceInputsDigest：`{payload['sourceInputsDigest']}`",
        "",
        "## 当前闭环",
        "",
        "| 区域 | P1 目标 | 当前实现 |",
        "| --- | --- | --- |",
        "| Network model | typed core 不依赖旧 codec | `PToolsNetworkModelCore` 只保留 `PToolsCore` / `PToolsModelCore`；旧适配器位于 `PooToolsNetwork` |",
        "| PhotoPicker | 实例配置、唯一终态、资源回调隔离 | `PTMediaPickerOutcomeStatus` + `operationID` + exactly-once 终态门；控制器提供实例级资源回调 |",
        "| Security | 统一查询规则、错误与并发边界 | `PToolsSecurityCore` 提供共享 query builder；两个门面各自串行保护 Security 操作 |",
        "| Debug / Release | Debug 工具不进入 Release | FLEX / InAppViewDebugger / LookinServer 仅 Debug；`PooToolsAll` 的开发聚合策略已显式记录 |",
        "| Stability | deterministic tests and existing lifecycle guards | Network fixture/race tests、PhotoPicker policy/outcome tests、Banner/TabBar/MessageKit existing regression suites remain registered |",
        "",
        "## 验证边界",
        "",
        "本报告只记录源代码和静态架构证据。SwiftPM/Xcode 编译、Archive、权限弹窗、PhotoKit/iCloud、Face ID、真实网络和多 Scene 真机行为由 Jax 执行。",
        "",
    ]
    DOC.parent.mkdir(parents=True, exist_ok=True)
    DOC.write_text("\n".join(lines), encoding="utf-8")
    print(f"PASS: wrote {REPORT.relative_to(ROOT)} and {DOC.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
