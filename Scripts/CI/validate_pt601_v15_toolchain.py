#!/usr/bin/env python3
"""Classify unavailable host validation tools as BLOCKED_ENV.

This is intentionally a preflight only. It does not claim an iOS consumer
build, Archive, runtime or device result.
"""

from __future__ import annotations

import shutil
import subprocess
import sys


def main() -> int:
    missing = [name for name in ("swift", "swiftc", "ruby", "xcrun") if shutil.which(name) is None]
    if missing:
        print(f"BLOCKED_ENV [PT601_V15_TOOLCHAIN] missing tools: {', '.join(missing)}", file=sys.stderr)
        return 78
    result = subprocess.run(
        ["xcrun", "--sdk", "iphonesimulator", "--show-sdk-path"],
        capture_output=True,
        text=True,
        check=False,
    )
    if result.returncode != 0 or not (result.stdout or "").strip():
        detail = (result.stderr or result.stdout).strip()
        print(f"BLOCKED_ENV [PT601_V15_TOOLCHAIN] iPhoneSimulator SDK is unavailable: {detail}", file=sys.stderr)
        return 78
    print("PASS [PT601_V15_TOOLCHAIN] swift=available swiftc=available ruby=available iPhoneSimulatorSDK=available")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
