#!/usr/bin/env python3
"""Generate a dynamic owner/disposition inventory for the V11 source scope.

The output is an audit input, not a behavioral pass.  Rows with concurrency,
identity, lifecycle or conversion signals are routed to deterministic tests;
other rows are explicitly retained under their current owner for review.
"""

from __future__ import annotations

import argparse
import json
import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
PATTERNS = {
    "publicDeclarations": r"(?m)^\s*(?:open|public)\s+(?:class|struct|enum|protocol|actor|func|var|let|typealias|init)\b",
    "retroactive": r"@retroactive",
    "asyncStream": r"\bAsync(?:Throwing)?Stream\b",
    "checkedContinuation": r"withChecked(?:Throwing)?Continuation",
    "unsafeContinuation": r"withUnsafe(?:Throwing)?Continuation",
    "detachedTask": r"\bTask\.detached\b",
    "uncheckedSendable": r"@unchecked\s+Sendable",
    "uniqueKeys": r"Dictionary\s*\(uniqueKeysWithValues:",
    "screenMain": r"UIScreen\.main",
    "fatalError": r"\bfatalError\s*\(",
}
RISK_SIGNALS = {"retroactive", "unsafeContinuation", "detachedTask", "uncheckedSendable", "uniqueKeys", "screenMain", "fatalError"}
DISPOSITIONS = {"change", "keep", "migrate", "delete", "test"}


def owner_map() -> dict[str, list[str]]:
    path = ROOT / "report/spm/inventory/source_ownership.json"
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
        return value.get("owners", {})
    except (OSError, json.JSONDecodeError):
        return {}


def infer_owner(relative: str, owners: dict[str, list[str]]) -> list[str]:
    mapped = owners.get(relative)
    if mapped:
        return sorted(set(mapped))
    component = Path(relative).parts[1] if len(Path(relative).parts) > 1 else "PooToolsSource"
    return [f"UNMAPPED:{component}"]


def disposition(relative: str, signals: dict[str, int]) -> tuple[str, list[str]]:
    risk_ids = [name for name, count in signals.items() if count and name in RISK_SIGNALS]
    if risk_ids:
        return "test", [f"V11-{name.upper()}" for name in risk_ids]
    if "Compatibility" in relative or "Legacy" in relative:
        return "keep", ["V11-COMPATIBILITY-REVIEW"]
    return "keep", []


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, default=ROOT / "Data/pt601-v11-source-owner-audit.json")
    args = parser.parse_args()
    owners = owner_map()
    paths = sorted(path for path in (ROOT / "PooToolsSource").rglob("*.swift") if path.is_file())
    rows: list[dict[str, object]] = []
    for path in paths:
        relative = path.relative_to(ROOT).as_posix()
        text = path.read_text(encoding="utf-8", errors="replace")
        signals = {name: len(re.findall(pattern, text)) for name, pattern in PATTERNS.items()}
        row_disposition, risk_ids = disposition(relative, signals)
        rows.append({
            "path": relative,
            "ownerTargets": infer_owner(relative, owners),
            "publicDeclarationCount": signals.pop("publicDeclarations"),
            "signals": signals,
            "riskIDs": risk_ids,
            "disposition": row_disposition,
            "sourceStatus": "INVENTORIED_NOT_BEHAVIOR_VERIFIED",
            "publicReferenceStatus": "STATIC_REFERENCE_MAP",
        })
    output = args.output if args.output.is_absolute() else ROOT / args.output
    output.parent.mkdir(parents=True, exist_ok=True)
    payload = {
        "schema": "PT601-V11-Source-Owner-Audit/1",
        "version": (ROOT / "VERSION").read_text(encoding="utf-8").strip(),
        "scope": "PooToolsSource",
        "fileCount": len(rows),
        "dispositions": sorted(DISPOSITIONS),
        "rows": rows,
        "notes": [
            "The file count and owner map are generated from the current checkout.",
            "A disposition routes review; it is not proof that a signal is a defect or that behavior passed.",
            "Runtime, consumer, Archive and device evidence remain separate from this inventory.",
        ],
    }
    output.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"PASS [PT601_V11_SOURCE_AUDIT] files={len(rows)} output={output.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
