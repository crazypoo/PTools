#!/usr/bin/env python3
"""Generate the declaration/target ownership ledger used by PT601-V9.

This is deliberately a mechanical audit.  It makes the remaining semantic
review visible instead of treating a file-level grep result as a completed
decoupling decision.
"""

from __future__ import annotations

import hashlib
import json
import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
SOURCE_ROOTS = (
    ROOT / "PooToolsSource/Inspector",
    ROOT / "PooToolsSource/DebugStudioBridge",
    ROOT / "PooToolsSource/PToolsDebugRuntime",
    ROOT / "PooToolsSource/PToolsDebugInspectorRuntime",
)


def source_files() -> list[Path]:
    return sorted(
        path
        for root in SOURCE_ROOTS
        if root.is_dir()
        for path in root.rglob("*.swift")
        if path.is_file()
    )


def scan(path: Path) -> dict[str, object]:
    text = path.read_text(encoding="utf-8", errors="replace")
    return {
        "path": path.relative_to(ROOT).as_posix(),
        "imports": sorted(set(re.findall(r"^import\s+([A-Za-z0-9_]+)", text, re.MULTILINE))),
        "publicExtensionCount": len(re.findall(r"\bpublic\s+extension\b", text)),
        "retroactiveCount": text.count("@retroactive"),
        "swizzleCount": len(re.findall(r"[Ss]wizzl", text)),
        "kvcReadCount": len(re.findall(r"value\(forKey:", text)),
        "kvcWriteCount": len(re.findall(r"setValue\(", text)),
        "observerRegistrationCount": len(re.findall(r"addObserver", text)),
        "observerRemovalCount": len(re.findall(r"removeObserver", text)),
        "forceContextCount": text.count("UIGraphicsGetCurrentContext()!"),
        "initialOwner": (
            "InspectorLegacyUI"
            if "PooToolsSource/Inspector" in path.as_posix()
            else "DebugRuntime"
            if "PToolsDebugRuntime" in path.as_posix()
            else "InspectorRuntime"
            if "PToolsDebugInspectorRuntime" in path.as_posix()
            else "StudioBridge"
        ),
        "semanticOwnerStatus": "REVIEW_REQUIRED",
    }


def main() -> int:
    files = source_files()
    rows = [scan(path) for path in files]
    counts = {
        "swiftFileCount": len(rows),
        "inspectorSwiftFileCount": sum(1 for row in rows if "/Inspector/" in row["path"]),
        "publicExtensionCount": sum(int(row["publicExtensionCount"]) for row in rows),
        "retroactiveCount": sum(int(row["retroactiveCount"]) for row in rows),
        "importPtoolsCount": sum("ptools" in row["imports"] for row in rows),
        "forceContextCount": sum(int(row["forceContextCount"]) for row in rows),
        "swizzleCount": sum(int(row["swizzleCount"]) for row in rows),
    }
    bridge_text = "\n".join(
        path.read_text(encoding="utf-8", errors="replace")
        for path in sorted((ROOT / "PooToolsSource/DebugStudioBridge").glob("*.swift"))
    )
    package_text = (ROOT / "Package.swift").read_text(encoding="utf-8", errors="replace")
    runtime_region = re.search(
        r'name:\s*"PToolsDebugInspectorRuntime".*?\n\s*\),',
        package_text,
        re.DOTALL,
    )
    payload: dict[str, object] = {
        "schema": "PT601-V9-Ownership-Audit/1",
        "plan": "PT601-V9-001..086",
        "sourceRevision": "working-tree",
        "targetBoundary": {
            "studioBridgeImportsLegacyFacade": "import PooToolsDEBUG" in bridge_text,
            "studioBridgeImportsRuntime": "import PToolsDebugRuntime" in bridge_text,
            "inspectorRuntimeDependsOnInspectorUI": bool(
                runtime_region and "PToolsDebugInspectorUI" in runtime_region.group(0)
            ),
            "inspectorRuntimePath": "PooToolsSource/PToolsDebugInspectorRuntime",
            "debugRuntimePath": "PooToolsSource/PToolsDebugRuntime",
            "legacyUIPath": "PooToolsSource/Inspector",
        },
        "counts": counts,
        "rows": rows,
        "semanticStatus": "REVIEW_REQUIRED",
        "externalStatus": "PENDING_JAX",
    }
    canonical = json.dumps(payload, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode()
    payload["auditDigest"] = hashlib.sha256(canonical).hexdigest()
    output = ROOT / "Data/pt601-v9-ownership-audit.json"
    output.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(
        "generated ownership audit="
        f"{counts['swiftFileCount']} files publicExtensions={counts['publicExtensionCount']} "
        f"retroactive={counts['retroactiveCount']} importPtools={counts['importPtoolsCount']}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
