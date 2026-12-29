#!/usr/bin/env python3
"""Static ownership and runtime-boundary checks for V11 Inspector work."""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def fail(message: str) -> int:
    print(f"FAIL [PT601_V11_INSPECTOR] {message}", file=sys.stderr)
    return 1


def read(relative: str) -> str:
    return (ROOT / relative).read_text(encoding="utf-8")


def require(relative: str, needle: str) -> None:
    if needle not in read(relative):
        raise ValueError(f"{relative} missing {needle!r}")


def main() -> int:
    try:
        package = read("Package.swift")
        runtime = read("PooToolsSource/PToolsDebugInspectorRuntime/PTDebugInspectorRuntime.swift")
        root = read("PooToolsSource/Inspector/ViewHierarchyRoot.swift")
        studio = read("PooToolsSource/DebugStudioBridge/PTStudioDiagnosticAgent.swift")
        inspector = read("PooToolsSource/Inspector/Inspector.swift")
        attributes = read("PooToolsSource/Inspector/ViewAttributesSectionDataSource.swift")
        identity = read("PooToolsSource/Inspector/RuntimeAttributesIdentitySectionDataSource.swift")
        models = read("PooToolsSource/PToolsDebugInspectorCore/PTDebugInspectorSnapshotModels.swift")
    except OSError as error:
        return fail(str(error))

    if re.search(r'\.target\(\s*name: "PToolsDebugInspector(?:Core|Runtime|UI)"[\s\S]{0,800}?dependencies: \[[^\]]*\bptools\b', package):
        return fail("Inspector Core/Runtime/UI directly depends on umbrella ptools")
    if 'name: "PToolsDebugRuntime"' not in package or re.search(
        r'\.target\(\s*name: "PToolsDebugRuntime"[\s\S]{0,800}?dependencies: \[[^\]]*\bptools\b', package
    ):
        return fail("PToolsDebugRuntime still has an umbrella dependency")
    for needle in ("makeChildren(from snapshot", "runtimeSnapshot", "registry.view(for: node.id)"):
        if needle not in root:
            return fail(f"local Inspector is not snapshot-driven: {needle}")
    for needle in ("isMemberOfLatestSnapshot", "replaceSnapshotMembership", "snapshotLatestEnvelope", "maxConstraints"):
        if needle not in runtime and needle != "maxConstraints":
            return fail(f"runtime boundary missing {needle}")
    if "maxConstraints" not in models:
        return fail("snapshot options do not carry a total constraint budget")
    for needle in ("lifecycleGeneration", "authorizedScene", "snapshotLatestEnvelope", "isCurrent(generation"):
        if needle not in studio:
            return fail(f"Studio lifecycle fence missing {needle}")
    if "#if !DEBUG" not in inspector:
        return fail("Inspector release start is not disabled by default")
    if re.search(r"if\s*!PTDebugInspectorRuntime\.shared\.applyLocalMutation[\s\S]{0,220}view\.(?:alpha|isHidden)\s*=", attributes):
        return fail("View attributes still bypass the typed mutation gate")
    if re.search(r"if\s*!PTDebugInspectorRuntime\.shared\.applyLocalMutation[\s\S]{0,220}view\.(?:alpha|isHidden)\s*=", identity):
        return fail("Runtime attributes still bypass the typed mutation gate")
    if "identifier: nil" not in runtime:
        return fail("constraint identifiers are not minimized")
    print("PASS [PT601_V11_INSPECTOR] snapshot-source=bounded membership=revision-scoped scene=explicit studio=fenced release=opt-in")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
