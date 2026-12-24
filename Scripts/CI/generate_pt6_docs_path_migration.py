#!/usr/bin/env python3
"""Produce the PT6 case-only documentation migration map and conflicts."""

from __future__ import annotations

import hashlib
import json
import subprocess
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo


ROOT = Path(__file__).resolve().parents[2]
JSON_OUTPUT = ROOT / "report/docs/PT6_DOCS_PATH_MIGRATION.json"
MD_OUTPUT = ROOT / "report/docs/PT6_DOCS_PATH_MIGRATION.md"


def git(*args: str) -> str:
    result = subprocess.run(["git", "-C", str(ROOT), *args], capture_output=True, check=True)
    return result.stdout.decode("utf-8", errors="replace")


def canonical_path(path: str) -> str:
    if path.startswith("Docs/Migration/"):
        return "docs/migration/" + path.removeprefix("Docs/Migration/")
    return "docs/" + path.removeprefix("Docs/")


def blob(revision: str, path: str) -> bytes | None:
    result = subprocess.run(["git", "-C", str(ROOT), "show", f"{revision}:{path}"], capture_output=True)
    return result.stdout if result.returncode == 0 else None


def main() -> int:
    revision = git("rev-parse", "HEAD").strip()
    paths = [path for path in git("ls-files").splitlines() if path.startswith("Docs/")]
    mappings = []
    conflicts = []
    for source in paths:
        destination = canonical_path(source)
        source_blob = blob(revision, source)
        destination_blob = blob(revision, destination)
        same_content = source_blob == destination_blob if source_blob is not None and destination_blob is not None else None
        item = {
            "source": source,
            "destination": destination,
            "sourceSha256": hashlib.sha256(source_blob).hexdigest() if source_blob is not None else None,
            "destinationSha256": hashlib.sha256(destination_blob).hexdigest() if destination_blob is not None else None,
            "sameContent": same_content,
            "action": "case_only_rename" if same_content is True else ("add_lowercase" if destination_blob is None else "review_conflict"),
        }
        mappings.append(item)
        if same_content is False:
            conflicts.append(item)

    payload = {
        "schemaVersion": 1,
        "canonicalRoot": "docs/",
        "sourceRevision": revision,
        "generatedAt": datetime.now(ZoneInfo("Asia/Shanghai")).isoformat(timespec="seconds"),
        "legacyIndexCount": len(paths),
        "mappingCount": len(mappings),
        "conflictCount": len(conflicts),
        "mappings": mappings,
        "conflicts": conflicts,
        "note": "A case-insensitive checkout may expose Docs/ and docs/ as one directory; Git index paths still require a case-only rename on a case-sensitive checkout.",
    }
    JSON_OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    JSON_OUTPUT.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    lines = [
        "# PT6 documentation path migration",
        "",
        f"- Canonical root: `{payload['canonicalRoot']}`",
        f"- Source revision: `{revision}`",
        f"- Legacy index entries: `{payload['legacyIndexCount']}`",
        f"- Mappings: `{payload['mappingCount']}`",
        f"- Content conflicts: `{payload['conflictCount']}`",
        "",
        "`case_only_rename` entries have identical source/destination content. On a case-insensitive macOS checkout, stage the rename on a case-sensitive checkout or with a temporary intermediate name.",
        "",
    ]
    if conflicts:
        lines.extend(["## Conflicts", "", *[f"- `{item['source']}` → `{item['destination']}`" for item in conflicts], ""])
    MD_OUTPUT.write_text("\n".join(lines), encoding="utf-8")
    if conflicts:
        print(f"FAIL: documentation path migration has {len(conflicts)} content conflicts")
        return 1
    print(f"PASS: documentation path migration mappings={len(mappings)} conflicts=0 output={JSON_OUTPUT}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
