#!/usr/bin/env python3
"""Generate the deterministic Swift 6/lifecycle risk inventory for PT601-V1.

The output is an inventory, not a defect count. Every record needs a human or
module-level follow-up before it can be treated as a bug.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import subprocess
from collections import Counter
from pathlib import Path


PATTERNS = (
    ("unchecked-sendable", "@unchecked Sendable", "verify lock/actor invariant"),
    ("unsafe-nonisolated", "nonisolated(unsafe)", "verify ownership and mutation boundary"),
    ("detached-task", "Task.detached", "verify cancellation and Sendable capture"),
    ("continuation", "withCheckedContinuation", "verify exactly-once resume"),
    ("throwing-continuation", "withCheckedThrowingContinuation", "verify exactly-once resume"),
    ("timer", "Timer.", "verify owner, pause/resume and invalidation"),
    ("display-link", "CADisplayLink", "verify run-loop ownership and teardown"),
    ("main-sync", "DispatchQueue.main.sync", "verify deadlock-free async handoff"),
    ("force-failure", "fatalError(", "verify intentional programmer-invariant failure"),
    ("precondition-failure", "preconditionFailure(", "verify intentional programmer-invariant failure"),
    ("global-screen", "UIScreen.main", "verify scene/view-local context or document device-wide use"),
    ("global-application", "UIApplication.shared", "verify scene/extension safety"),
)


def git_revision(root: Path) -> str:
    result = subprocess.run(
        ["git", "rev-parse", "HEAD"], cwd=root, text=True, capture_output=True, check=True
    )
    return result.stdout.strip()


def source_digest(files: list[Path], root: Path) -> str:
    digest = hashlib.sha256()
    for path in files:
        digest.update(str(path.relative_to(root)).encode("utf-8"))
        digest.update(b"\0")
        digest.update(path.read_bytes())
        digest.update(b"\0")
    return digest.hexdigest()


def owner_for(relative_path: str) -> str:
    parts = relative_path.split("/")
    return parts[1] if len(parts) > 1 else "root"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parents[2])
    parser.add_argument(
        "--output",
        type=Path,
        default=Path("Data/pt601-v1-risk-inventory.json"),
    )
    args = parser.parse_args()
    root = args.root.resolve()
    output = args.output if args.output.is_absolute() else root / args.output

    files = sorted((root / "PooToolsSource").rglob("*.swift"))
    records: list[dict[str, object]] = []
    counts: Counter[str] = Counter()
    for path in files:
        relative = str(path.relative_to(root))
        lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
        for line_number, line in enumerate(lines, start=1):
            for category, needle, follow_up in PATTERNS:
                if needle not in line:
                    continue
                counts[category] += 1
                records.append(
                    {
                        "category": category,
                        "path": relative,
                        "line": line_number,
                        "owner": owner_for(relative),
                        "followUp": follow_up,
                        "source": line.strip()[:240],
                    }
                )

    payload = {
        "schema": "PT601-V1-RiskInventory/1",
        "sourceRevision": git_revision(root),
        "sourceDigest": source_digest(files, root),
        "sourceFileCount": len(files),
        "counts": dict(sorted(counts.items())),
        "recordCount": len(records),
        "records": records,
        "runtimeEvidence": "PENDING_JAX",
    }
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(
        f"PASS [PT601_V1_RISK_INVENTORY] files={len(files)} "
        f"records={len(records)} categories={len(counts)} runtime=PENDING_JAX"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
