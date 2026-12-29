#!/usr/bin/env python3
"""Validate the SwiftPM layer graph without building UIKit products.

The graph contract is intentionally small and explicit: Foundation-only
owners must not depend on the umbrella target, and the theme/security leaves
must not acquire feature/UI cycles through a convenience dependency.
"""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def fail(message: str) -> None:
    raise SystemExit(f"FAIL [PT601_SPM_GRAPH] {message}")


def main() -> int:
    swift = shutil.which("swift")
    if not swift:
        print("BLOCKED_ENV [PT601_SPM_GRAPH] swift executable is unavailable", file=sys.stderr)
        return 78
    with tempfile.TemporaryDirectory(prefix="pt601-spm-graph-") as cache:
        env = os.environ.copy()
        env["CLANG_MODULE_CACHE_PATH"] = str(Path(cache) / "clang")
        env["SWIFT_MODULECACHE_PATH"] = str(Path(cache) / "swift")
        Path(env["CLANG_MODULE_CACHE_PATH"]).mkdir()
        Path(env["SWIFT_MODULECACHE_PATH"]).mkdir()
        result = subprocess.run(
            [swift, "package", "--disable-sandbox", "dump-package", "--package-path", str(ROOT)],
            cwd=ROOT,
            capture_output=True,
            text=True,
            check=False,
            env=env,
        )
    if result.returncode != 0:
        print(
            f"BLOCKED_ENV [PT601_SPM_GRAPH] dump-package failed: {(result.stderr or result.stdout).strip()}",
            file=sys.stderr,
        )
        return 78
    try:
        package = json.loads(result.stdout)
    except json.JSONDecodeError as error:
        fail(f"dump-package returned invalid JSON: {error}")
    targets = {target["name"]: target for target in package.get("targets", [])}
    for name in (
        "PToolsCore",
        "PToolsModelCore",
        "PToolsTheme",
        "PToolsSecurityCore",
        "PToolsDebugInspectorUI",
        "ptools",
    ):
        if name not in targets:
            fail(f"missing target {name}")

    def deps(name: str) -> set[str]:
        values: set[str] = set()
        for dependency in targets[name].get("dependencies", []):
            if isinstance(dependency, str):
                values.add(dependency)
            elif isinstance(dependency, dict) and dependency.get("byName"):
                values.add(dependency["byName"][0])
            elif isinstance(dependency, dict) and dependency.get("product"):
                values.add(dependency["product"][0])
        return values

    for foundation in ("PToolsCore", "PToolsModelCore", "PToolsSecurityCore"):
        if "ptools" in deps(foundation):
            fail(f"Foundation target {foundation} depends on umbrella target ptools")
    if deps("PToolsTheme") != {"PToolsUIFoundation"}:
        fail(f"PToolsTheme ownership drift: {sorted(deps('PToolsTheme'))}")
    if "PToolsSecurityCore" not in deps("ptools"):
        fail("ptools does not explicitly own PToolsSecurityCore")
    if "PToolsTheme" not in deps("ptools"):
        fail("ptools does not explicitly own PToolsTheme")

    names = set(targets)

    # Inspector UI is a first-class debug product now.  It may consume the
    # narrow Runtime/Core/UIFoundation owners, but it must not reintroduce the
    # all-in-one umbrella either directly or through a transitive edge.
    def reaches(name: str, wanted: str, seen: set[str] | None = None) -> bool:
        seen = set() if seen is None else seen
        if name == wanted:
            return True
        if name in seen:
            return False
        seen.add(name)
        return any(reaches(dependency, wanted, seen) for dependency in deps(name) & names)

    if reaches("PToolsDebugInspectorUI", "ptools"):
        fail("PToolsDebugInspectorUI transitively depends on umbrella target ptools")

    inspector_root = ROOT / "PooToolsSource" / "Inspector"
    imported_umbrellas = [
        str(path.relative_to(ROOT))
        for path in inspector_root.glob("*.swift")
        if "import ptools" in path.read_text(encoding="utf-8", errors="ignore")
    ]
    if imported_umbrellas:
        fail("Inspector UI still imports umbrella ptools: " + ", ".join(imported_umbrellas))

    visiting: set[str] = set()
    visited: set[str] = set()

    def visit(name: str, path: tuple[str, ...] = ()) -> None:
        if name in visiting:
            fail("SwiftPM dependency cycle: " + " -> ".join((*path, name)))
        if name in visited:
            return
        visiting.add(name)
        for dependency in deps(name) & names:
            visit(dependency, (*path, name))
        visiting.remove(name)
        visited.add(name)

    for name in names:
        visit(name)
    print(f"PASS [PT601_SPM_GRAPH] targets={len(targets)} acyclic=true foundation-boundaries=true")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
