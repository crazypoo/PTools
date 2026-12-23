#!/usr/bin/env python3

# English: Validate frozen dependency decisions against the direct SwiftPM graph.
# Español: Valida las decisiones congeladas contra el grafo directo de SwiftPM.
# 中文：根据 SwiftPM 直接依赖图校验冻结决策。

from __future__ import annotations

import json
import re
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def normalize(name: str) -> str:
    return {"swift-protobuf": "Protobuf"}.get(name, name)


def direct_dependencies() -> set[str]:
    package = (ROOT / "Package.swift").read_text()
    return {
        normalize(match.group(1))
        for match in re.finditer(r"\.package\([^\n]*?url:\s*\"[^\"]+/([^/]+?)(?:\.git)?\"", package)
    }


def fail(message: str) -> None:
    print(f"FAIL [DEPENDENCY_FREEZE] {message}", file=sys.stderr)
    raise SystemExit(1)


def main() -> None:
    manifest = json.loads((ROOT / "Scripts/dependency_freeze.json").read_text())
    if manifest.get("schemaVersion") != 2:
        fail("schemaVersion must be 2")
    required = {"dependency", "decision", "publicAPIExposure", "packageProduct", "podSubspec", "consumerEvidence", "removalPreconditions", "reason", "owner", "removeIn"}
    entries = manifest.get("decisions", [])
    names: set[str] = set()
    for entry in entries:
        missing = required - set(entry)
        if missing:
            fail(f"missing fields {sorted(missing)} for {entry}")
        name = entry["dependency"]
        if name in names:
            fail(f"duplicate decision: {name}")
        names.add(name)
        if entry["decision"] not in manifest.get("allowedDecisions", []):
            fail(f"unknown decision {entry['decision']} for {name}")
        text = json.dumps(entry, ensure_ascii=False).lower()
        if any(marker in text for marker in ("tbd", "scan required", "reassessment", "unknown")):
            fail(f"placeholder governance text remains for {name}")
        if not entry["owner"].strip() or not entry["reason"].strip() or not entry["consumerEvidence"].strip():
            fail(f"empty ownership/evidence for {name}")
        if not isinstance(entry["removalPreconditions"], list) or not entry["removalPreconditions"]:
            fail(f"removalPreconditions must be a non-empty list for {name}")
        if entry["decision"] == "REMOVE_IN_6" and entry["removeIn"] != "6.0.0":
            fail(f"REMOVE_IN_6 must removeIn=6.0.0 for {name}")
        if entry["decision"] != "REMOVE_IN_6" and entry["removeIn"] is not None:
            fail(f"non-removal decision must have removeIn=null for {name}")

    direct = direct_dependencies()
    missing = sorted(direct - names)
    if missing:
        fail("direct dependencies without decisions: " + ", ".join(missing))

    for entry in entries:
        if entry["decision"] != "OPTIONAL_PRODUCT":
            continue
        pod = entry["podSubspec"]
        if pod and entry["packageProduct"] and entry["decision"] == "OPTIONAL_PRODUCT":
            package = (ROOT / "Package.swift").read_text()
            if re.search(rf'\.target\(\s*name:\s*"ptools"[\s\S]{{0,1200}}?"{re.escape(entry["packageProduct"])}"', package):
                fail(f"OPTIONAL_PRODUCT is directly required by default SwiftPM Core: {entry['dependency']}")

    print(f"PASS [DEPENDENCY_FREEZE] decisions={len(entries)} direct_dependencies={len(direct)}")


if __name__ == "__main__":
    main()
