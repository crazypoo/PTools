#!/usr/bin/env python3
"""Classify unavailable host validation tools as BLOCKED_ENV.

This is intentionally a preflight only. It does not claim an iOS consumer
build, Archive, runtime or device result.
"""

from __future__ import annotations

import shutil
import subprocess
import sys
import argparse


def main() -> int:
    parser = argparse.ArgumentParser(description="Classify PT601 source or Apple release toolchain availability")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument(
        "--portable",
        action="store_true",
        help="require only tools needed by portable source/static validation",
    )
    mode.add_argument(
        "--apple",
        action="store_true",
        help="require the Apple simulator SDK for full release validation",
    )
    args = parser.parse_args()
    apple_mode = args.apple
    required_tools = ("swift", "swiftc", "ruby", "xcrun") if apple_mode else ("swift", "swiftc", "ruby")
    missing = [name for name in required_tools if shutil.which(name) is None]
    if missing:
        print(f"BLOCKED_ENV [PT601_V15_TOOLCHAIN] missing tools: {', '.join(missing)}", file=sys.stderr)
        return 78
    if not apple_mode:
        print("PASS [PT601_V15_TOOLCHAIN] mode=portable swift=available swiftc=available ruby=available AppleSDK=NOT_APPLICABLE")
        return 0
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
    print("PASS [PT601_V15_TOOLCHAIN] mode=apple swift=available swiftc=available ruby=available iPhoneSimulatorSDK=available")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
