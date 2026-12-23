"""Shared SwiftPM command construction for PT6 audit scripts.

The helper deliberately keeps all generated package state below ``.build``.
``PT6_SWIFTPM_DISABLE_SANDBOX=0`` restores the normal SwiftPM sandbox when the
host supports it.
"""

from __future__ import annotations

import os
from pathlib import Path


def configure_environment(root: Path) -> None:
    root = root.resolve()
    swiftpm_root = Path(os.environ.get("PT6_SWIFTPM_ROOT", root / ".build/pt6-swiftpm"))
    paths = {
        "PT6_SWIFTPM_ROOT": swiftpm_root,
        "PT6_SWIFTPM_CACHE": Path(os.environ.get("PT6_SWIFTPM_CACHE", swiftpm_root / "cache")),
        "PT6_SWIFTPM_CONFIG": Path(os.environ.get("PT6_SWIFTPM_CONFIG", swiftpm_root / "config")),
        "PT6_SWIFTPM_SECURITY": Path(os.environ.get("PT6_SWIFTPM_SECURITY", swiftpm_root / "security")),
        "PT6_SWIFTPM_SCRATCH": Path(os.environ.get("PT6_SWIFTPM_SCRATCH", swiftpm_root / "scratch")),
        "PT6_CLANG_MODULE_CACHE": Path(os.environ.get("PT6_CLANG_MODULE_CACHE", swiftpm_root / "clang-module-cache")),
        "PT6_SWIFT_MODULE_CACHE": Path(os.environ.get("PT6_SWIFT_MODULE_CACHE", swiftpm_root / "swift-module-cache")),
    }
    for path in paths.values():
        path.mkdir(parents=True, exist_ok=True)
    for key, path in paths.items():
        os.environ.setdefault(key, str(path))
    os.environ.setdefault("CLANG_MODULE_CACHE_PATH", os.environ["PT6_CLANG_MODULE_CACHE"])
    os.environ.setdefault("SWIFT_MODULECACHE_PATH", os.environ["PT6_SWIFT_MODULE_CACHE"])


def swift_package_command(root: Path, *arguments: str) -> list[str]:
    configure_environment(root)
    command = [
        "swift",
        "package",
        "--cache-path",
        os.environ["PT6_SWIFTPM_CACHE"],
        "--config-path",
        os.environ["PT6_SWIFTPM_CONFIG"],
        "--security-path",
        os.environ["PT6_SWIFTPM_SECURITY"],
        "--scratch-path",
        os.environ["PT6_SWIFTPM_SCRATCH"],
    ]
    if os.environ.get("PT6_SWIFTPM_DISABLE_SANDBOX", "1") == "1":
        command.append("--disable-sandbox")
    command.extend(arguments)
    return command
