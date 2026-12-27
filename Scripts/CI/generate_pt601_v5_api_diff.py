#!/usr/bin/env python3
"""Generate a deterministic PT601-V5 public API diff report.

Only declaration comparison and immutable input hashes are written.  No clock,
host, checkout revision or other local provenance is stored in the report.
"""

from __future__ import annotations

import hashlib
import json
import re
import shutil
import subprocess
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
BASELINE = ROOT / "api-baseline/6.0.0/public_api.json"
CURRENT = ROOT / "report/current/public_api.json"
ALLOWLIST = ROOT / "api-baseline/removals_6.0.1.txt"
OUTPUT = ROOT / "report/pt601-v5/api-diff.json"


def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def allowlisted_entries() -> set[str]:
    return {
        line.strip()
        for line in ALLOWLIST.read_text(encoding="utf-8").splitlines()
        if line.strip() and not line.lstrip().startswith("#")
    }


def main() -> int:
    missing = [str(path.relative_to(ROOT)) for path in (BASELINE, CURRENT, ALLOWLIST) if not path.is_file()]
    if missing:
        raise SystemExit("FAIL [PT601_V5_API_DIFF] missing input: " + ", ".join(missing))

    if shutil.which("ruby") is None:
        payload = {
            "schema": "PT601-V5-API-Diff/1",
            "baseline": str(BASELINE.relative_to(ROOT)),
            "current": str(CURRENT.relative_to(ROOT)),
            "removalManifest": str(ALLOWLIST.relative_to(ROOT)),
            "status": "BLOCKED_ENV",
            "reason": "Ruby is required for Scripts/compare_public_api.rb",
        }
        OUTPUT.parent.mkdir(parents=True, exist_ok=True)
        OUTPUT.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        print("BLOCKED_ENV [PT601_V5_API_DIFF] ruby is unavailable")
        return 78

    command = [
        "ruby",
        "Scripts/compare_public_api.rb",
        str(BASELINE.relative_to(ROOT)),
        str(CURRENT.relative_to(ROOT)),
        f"--allow-removals-file={ALLOWLIST.relative_to(ROOT)}",
    ]
    result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, check=False)
    combined = result.stdout + result.stderr
    removed = sorted(
        line[2:]
        for line in combined.splitlines()
        if line.startswith("- ")
    )
    counts = {
        key: int(match.group(1))
        for key in ("old", "new", "added", "removed")
        if (match := re.search(rf"^\s*{key}=(\d+)\s*$", result.stdout, re.MULTILINE))
    }
    approved = sorted(set(removed) & allowlisted_entries())
    unexpected = sorted(set(removed) - allowlisted_entries())
    stale = sorted(allowlisted_entries() - set(removed))
    payload = {
        "schema": "PT601-V5-API-Diff/1",
        "baseline": str(BASELINE.relative_to(ROOT)),
        "baselineSHA256": digest(BASELINE),
        "current": str(CURRENT.relative_to(ROOT)),
        "currentSHA256": digest(CURRENT),
        "removalManifest": str(ALLOWLIST.relative_to(ROOT)),
        "removalManifestSHA256": digest(ALLOWLIST),
        "comparison": counts,
        "removedDeclarations": removed,
        "approvedRemovals": approved,
        "unexpectedRemovals": unexpected,
        "staleAllowlistEntries": stale,
        "status": "PASS" if result.returncode == 0 and not unexpected and not stale else "FAIL",
    }
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"{payload['status']} [PT601_V5_API_DIFF] removed={len(removed)} added={counts.get('added', 0)}")
    return 0 if payload["status"] == "PASS" else 1


if __name__ == "__main__":
    raise SystemExit(main())
