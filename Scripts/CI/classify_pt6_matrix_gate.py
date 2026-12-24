#!/usr/bin/env python3
"""Attribute an SPM matrix gate outcome without fabricating a build result."""

from __future__ import annotations

import argparse
import json
from datetime import datetime, timezone
from pathlib import Path


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--inventory-result", required=True)
    parser.add_argument("--consumer-result", required=True)
    parser.add_argument("--artifact-dir", type=Path, required=True)
    args = parser.parse_args()
    artifact = args.artifact_dir / "spm/onepass/manifest.json"
    if args.inventory_result in {"cancelled", "skipped"}:
        status, reason = "CANCELLED", f"inventory job result={args.inventory_result}"
    elif args.inventory_result != "success":
        status, reason = "BLOCKED", f"inventory job result={args.inventory_result}"
    elif args.consumer_result in {"cancelled", "skipped"}:
        status, reason = "CANCELLED", f"consumer-matrix job result={args.consumer_result}"
    elif args.consumer_result != "success":
        status, reason = "BLOCKED", f"consumer-matrix job result={args.consumer_result}"
    elif not artifact.is_file():
        status, reason = "BLOCKED", "inventory artifact is missing"
    else:
        status, reason = "READY", "inventory and consumer artifacts are available"
    payload = {
        "schemaVersion": 1,
        "generatedAt": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "inventoryResult": args.inventory_result,
        "consumerMatrixResult": args.consumer_result,
        "artifact": str(artifact),
        "status": status,
        "reason": reason,
    }
    output = args.artifact_dir / "spm/onepass/upstream-status.json"
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"PT6 matrix upstream status={status}: {reason}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
