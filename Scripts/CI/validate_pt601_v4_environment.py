#!/usr/bin/env python3
"""Report the fixed CI validation runtime contract without fabricating SDK access."""

from __future__ import annotations

import json
import platform
import shutil
import subprocess
import sys


def version(command: list[str]) -> str | None:
    try:
        result = subprocess.run(command, capture_output=True, text=True, check=False)
    except OSError:
        return None
    if result.returncode != 0:
        return None
    return (result.stdout or result.stderr).strip().splitlines()[0] if (result.stdout or result.stderr) else None


tools = {
    "python": version([sys.executable, "--version"]),
    "ruby": version(["ruby", "--version"]) if shutil.which("ruby") else None,
    "swift": version(["swift", "--version"]) if shutil.which("swift") else None,
}
missing = [name for name, value in tools.items() if value is None]
payload = {"schemaVersion": 1, "platform": platform.platform(), "tools": tools, "missing": missing}
print(json.dumps(payload, ensure_ascii=False, sort_keys=True))
if missing:
    print(f"BLOCKED_ENV [PT601_V4] missing tools: {', '.join(missing)}")
    raise SystemExit(78)
print("PASS [PT601_V4] Python/Ruby/Swift validation runtimes available")
