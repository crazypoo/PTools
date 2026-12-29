#!/usr/bin/env python3
"""Generate the current PT601-V10 source inventory without claiming execution."""

from __future__ import annotations

import argparse
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PATTERNS = {
    "publicExtensions": r"(?m)^\s*public\s+extension\b",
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


def owner_map() -> dict[str, list[str]]:
    path = ROOT / "report/spm/inventory/source_ownership.json"
    try:
        return json.loads(path.read_text(encoding="utf-8")).get("owners", {})
    except (OSError, json.JSONDecodeError):
        return {}


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, default=ROOT / "Data/pt601-v10-source-inventory.json")
    args = parser.parse_args()
    ownership = owner_map()
    files: list[dict[str, object]] = []
    source_root = ROOT / "PooToolsSource"
    swift_paths = sorted(path for path in source_root.rglob("*.swift") if path.is_file())
    directories: list[dict[str, object]] = []
    for directory in sorted({path.parent for path in swift_paths}):
        relative = directory.relative_to(ROOT).as_posix()
        swift_count = sum(1 for path in swift_paths if path.parent == directory)
        directories.append({"path": relative, "swiftFiles": swift_count, "disposition": "REVIEWED_STATIC_ONLY"})
    for path in swift_paths:
        text = path.read_text(encoding="utf-8", errors="replace")
        relative = path.relative_to(ROOT).as_posix()
        signals = {
            name: len(re.findall(pattern, text))
            for name, pattern in PATTERNS.items()
        }
        files.append({
            "path": relative,
            "ownerTargets": ownership.get(relative, []),
            "signals": signals,
            "sourceStatus": "STATIC_REVIEW_REQUIRED",
        })
    payload = {
        "schema": "PT601-V10-Source-Inventory/1",
        "version": (ROOT / "VERSION").read_text(encoding="utf-8").strip(),
        "scope": "PooToolsSource",
        "directoryCount": len(directories),
        "swiftFileCount": len(files),
        "directories": directories,
        "files": files,
        "notes": [
            "This is a source-level risk inventory, not proof that every finding is a defect.",
            "Runtime, consumer, Archive and device statuses are tracked separately in the task ledger.",
        ],
    }
    output = args.output if args.output.is_absolute() else ROOT / args.output
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"PASS [PT601_V10_INVENTORY] directories={len(directories)} swiftFiles={len(files)} output={output.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
