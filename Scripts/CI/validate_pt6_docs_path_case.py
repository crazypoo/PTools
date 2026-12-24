#!/usr/bin/env python3
"""Guard the PT6 documentation tree against case-only path drift.

The repository's canonical documentation root is ``docs/``.  macOS can expose
``Docs`` and ``docs`` as the same directory, so the default check validates the
working tree and links while ``--strict-index`` is available to CI on a
case-sensitive checkout to reject legacy index entries explicitly.
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
from collections import defaultdict
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
LINK_RE = re.compile(r"\[[^\]]*\]\(<([^>]+)>|\[[^\]]*\]\(([^)\s]+)")


def git_files() -> list[str]:
    result = subprocess.run(
        ["git", "-C", str(ROOT), "ls-files", "-z"],
        check=True,
        capture_output=True,
    )
    return [item.decode("utf-8") for item in result.stdout.split(b"\0") if item]


def casefold_collisions(paths: list[str]) -> dict[str, list[str]]:
    groups: dict[str, list[str]] = defaultdict(list)
    for path in paths:
        groups[path.casefold()].append(path)
    return {key: sorted(values) for key, values in groups.items() if len(values) > 1}


def local_links() -> list[tuple[Path, str]]:
    result: list[tuple[Path, str]] = []
    candidates = [ROOT / "README.md", ROOT / "CHANGELOG.md", ROOT / "ROADMAP.md"]
    docs_root = ROOT / "docs"
    if docs_root.is_dir():
        candidates.extend(docs_root.rglob("*.md"))
    for path in candidates:
        if not path.is_file():
            continue
        text = path.read_text(encoding="utf-8", errors="replace")
        for match in LINK_RE.finditer(text):
            result.append((path, next(value for value in match.groups() if value is not None)))
    return result


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--strict-index",
        action="store_true",
        help="also reject legacy Docs/ paths in the Git index",
    )
    args = parser.parse_args()
    failures: list[str] = []

    canonical = ROOT / "docs"
    legacy = ROOT / "Docs"
    if not canonical.is_dir():
        failures.append("canonical docs/ directory is missing")
    elif legacy.exists():
        try:
            same_directory = legacy.samefile(canonical)
        except OSError:
            same_directory = False
        if not same_directory:
            failures.append("a distinct legacy Docs/ directory remains")

    paths = git_files()
    collisions = casefold_collisions(paths)
    for values in collisions.values():
        if any(value.startswith(("docs/", "Docs/")) for value in values):
            failures.append("Git tree case-fold collision: " + ", ".join(values))
    uppercase_index_paths = [path for path in paths if path.startswith("Docs/")]
    if args.strict_index and uppercase_index_paths:
        failures.append(
            "legacy Docs/ paths remain in the Git index: "
            + ", ".join(uppercase_index_paths[:8])
            + (" ..." if len(uppercase_index_paths) > 8 else "")
        )

    # A case-sensitive link that only works on the developer's macOS checkout is
    # precisely the failure this gate is meant to catch.  Missing links are
    # reported only when the target exists under a different case, leaving the
    # broader documentation inventory responsible for ordinary missing links.
    all_files = [path for path in ROOT.rglob("*") if path.is_file() and ".git" not in path.parts]
    by_folded_path = {path.relative_to(ROOT).as_posix().casefold(): path for path in all_files}
    for source, raw_link in local_links():
        link = raw_link.split("#", 1)[0].split("?", 1)[0]
        if not link or link.startswith(("http:", "https:", "mailto:", "/", "#")):
            continue
        target = (source.parent / link).resolve()
        if target.exists():
            continue
        folded = str(target.relative_to(ROOT)).casefold() if target.is_relative_to(ROOT) else ""
        if folded in by_folded_path:
            actual = by_folded_path[folded].relative_to(ROOT).as_posix()
            failures.append(
                f"link case mismatch: {source.relative_to(ROOT)} -> {link} (actual {actual})"
            )

    fixture = ROOT / "Tests/Fixtures/PT6DocsPathCase/expected.json"
    if not fixture.is_file():
        failures.append("case-guard fixture is missing")
    else:
        payload = json.loads(fixture.read_text(encoding="utf-8"))
        fixture_collisions = casefold_collisions(payload.get("paths", []))
        if len(fixture_collisions) != payload.get("expectedCollisionGroups"):
            failures.append("case-guard fixture no longer exercises a case-only collision")

    if failures:
        for failure in failures:
            print(f"FAIL: {failure}")
        return 1

    print(
        f"PASS: PT6 documentation path/case guard (canonical={canonical.relative_to(ROOT)}, "
        f"strict_index={'on' if args.strict_index else 'off'})"
    )
    if uppercase_index_paths and not args.strict_index:
        print(
            f"NOTE: {len(uppercase_index_paths)} legacy Docs/ index entries require a case-only "
            "git add/rename on a case-sensitive checkout"
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
