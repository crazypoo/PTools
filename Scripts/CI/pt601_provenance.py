#!/usr/bin/env python3
"""Shared, deterministic provenance helpers for PT601 release ledgers.

The candidate digest is calculated from the release-input snapshot visible in
the checkout: indexed paths plus non-ignored staged/untracked paths.  Reading
the candidate bytes from the working tree is intentional for the pre-commit
mode, where the implementation is commonly being reviewed before a commit is
created.  A post-commit attestation must be produced from a clean checkout and
bind the same digest to the exact candidate revision.

Ignored build products, DerivedData and local caches stay out of the snapshot.
Generated ledgers are excluded so a ledger cannot prove its own contents.
"""

from __future__ import annotations

import hashlib
import os
import subprocess
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]

# Tracked reports are historical/generated evidence, not source inputs.  Keep
# this list explicit: adding a new generated artifact must be a deliberate
# change instead of an accidental digest exemption.
GENERATED_PATHS = {
    "Data/pt601-v2-status.json",
    "Data/pt601-v2-provenance.json",
    "Data/pt601-v2-live-manifest-evidence.json",
    "Data/pt601-v2-phase-f-attestation.json",
    "Data/pt601-v5-status.json",
    "Data/pt601-v5-provenance.json",
    "Data/pt601-v5-phase-f-attestation.json",
    "Data/pt601-v2-live-manifest-evidence.json",
    "Data/pt601-v7-status.json",
    "Data/pt601-v7-provenance.json",
    "Data/pt601-v7-phase-f-attestation.json",
    "docs/PT601/PT601_V7_PHASE_A_STATUS.md",
    "docs/PT601/PT601_V7_PHASE_B_STATUS.md",
    "docs/PT601/PT601_V7_PHASE_C_STATUS.md",
    "docs/PT601/PT601_V7_PHASE_D_STATUS.md",
    "docs/PT601/PT601_V7_PHASE_E_STATUS.md",
    "docs/PT601/PT601_V7_PHASE_F_STATUS.md",
    "docs/PT601/PT601_V7_PHASE_K_STATUS.md",
    "report/pt601-v7/release-gate-static.json",
    "report/pt601-v8/release-gate-static.json",
    "report/pt601-v8/manifest.json",
    "report/pt601-v8/manifest.provenance.json",
    "docs/PT601/PT601_V2_TRACKING.md",
    "docs/PT601/PT601_V2_PHASE_F_STATUS.md",
    "docs/PT601/PT601_V5_TRACKING.md",
    "docs/PT601/PT601_V5_PHASE_F_STATUS.md",
}

IGNORED_COMPONENTS = {
    ".git",
    ".build",
    ".swiftpm",
    "DerivedData",
    "__pycache__",
    ".pytest_cache",
    ".mypy_cache",
    ".xcresult",
    "node_modules",
}
IGNORED_SUFFIXES = {".pyc", ".swiftdoc", ".swiftmodule", ".swiftsourceinfo"}

EXPLICIT_FILES = {
    "VERSION",
    "Package.swift",
    "Package.resolved",
    "README.md",
    "ROADMAP.md",
    "CHANGELOG.md",
    "RELEASE.md",
    "Podfile",
    "Podfile.lock",
}
CANONICAL_ROOTS = (
    "PooToolsSource",
    "PooTools",
    "PooTools.xcodeproj",
    "Tests",
    "Scripts/CI",
    ".github/workflows",
    "docs/PT601",
    "docs/guides",
    "report/spm/inventory",
    "Data/pt601-v4-",
    "Data/pt601-v5-",
    "report/pt601-v7",
    "Data/pt601-v8-",
    "report/pt601-v8",
    "Data/pt601-v9-",
    "Data/pt601-v10-",
    "Data/pt601-v11-",
    "Scripts/Example",
    "Example",
)


def relative(path: Path) -> str:
    return str(path.absolute().relative_to(ROOT.absolute()))


def is_ignored_relative(path: str) -> bool:
    parts = Path(path).parts
    if any(component in IGNORED_COMPONENTS for component in parts):
        return True
    if Path(path).suffix in IGNORED_SUFFIXES:
        return True
    if path == "report" or path.startswith("report/"):
        return True
    return path in GENERATED_PATHS


def _git(*args: str) -> str:
    result = subprocess.run(
        ["git", *args], cwd=ROOT, capture_output=True, text=True, check=False
    )
    return result.stdout


def git_identity() -> tuple[str, str]:
    """Return the exact candidate revision and tree, failing closed."""

    revision = _git("rev-parse", "HEAD").strip()
    tree = _git("rev-parse", "HEAD^{tree}").strip()
    if not revision or not tree:
        raise RuntimeError("git candidate identity is unavailable")
    return revision, tree


def _candidate_paths() -> list[str]:
    output = subprocess.run(
        ["git", "ls-files", "--cached", "--others", "--exclude-standard", "-z"],
        cwd=ROOT,
        capture_output=True,
        check=False,
    ).stdout
    return [item.decode("utf-8", "surrogateescape") for item in output.split(b"\0") if item]


def _is_canonical_path(path: str) -> bool:
    if is_ignored_relative(path):
        return False
    if path in EXPLICIT_FILES:
        return True
    if path.startswith("Data/pt601-v2-phase-") and path.endswith("-fixtures.json"):
        return True
    if path.startswith("Data/pt601-v4-") or path.startswith("Data/pt601-v5-"):
        return True
    if path.startswith("Data/pt601-v7-"):
        return True
    if path.startswith("Data/pt601-v8-"):
        return True
    if path.startswith("Data/pt601-v9-"):
        return True
    if path.startswith("Data/pt601-v10-"):
        return True
    if path.startswith("Data/pt601-v11-"):
        return True
    return any(path == root or path.startswith(root + "/") for root in CANONICAL_ROOTS)


def canonical_input_paths() -> list[Path]:
    """Return canonical paths in the candidate snapshot.

    The case-fold collision check is deliberately fail-closed.  A source
    rename that is distinct on a case-sensitive checkout can otherwise resolve
    to the same path in the macOS/Xcode environment and make the digest
    dependent on filesystem order.
    """

    # A pre-commit rename appears as a cached old path plus an untracked new
    # path.  The source digest describes the live checkout, so deleted cached
    # paths are intentionally omitted instead of making a valid rename
    # impossible to attest.  The porcelain status remains in the report and
    # the clean post-commit gate still binds the exact tree.
    selected = sorted({path for path in _candidate_paths()
                       if _is_canonical_path(path) and (ROOT / path).exists()})
    folded: dict[str, str] = {}
    for path in selected:
        key = path.casefold()
        previous = folded.setdefault(key, path)
        if previous != path:
            raise RuntimeError(f"case-colliding canonical paths: {previous} and {path}")
    return [ROOT / path for path in selected]


def _canonical_record(path: Path) -> bytes:
    rel = relative(path)
    try:
        info = path.lstat()
    except FileNotFoundError as error:
        raise RuntimeError(f"canonical input is missing: {rel}") from error

    if path.is_symlink():
        target = os.readlink(path)
        payload = target.encode("utf-8", "surrogateescape")
        return b"SYMLINK\0" + rel.encode("utf-8", "surrogateescape") + b"\0" + str(len(payload)).encode() + b"\0" + payload + b"\0"
    if not path.is_file():
        return b"NONREGULAR\0" + rel.encode("utf-8", "surrogateescape") + b"\0" + str(info.st_mode).encode() + b"\0"

    data = path.read_bytes()
    return (
        b"FILE\0"
        + rel.encode("utf-8", "surrogateescape")
        + b"\0"
        + str(len(data)).encode("ascii")
        + b"\0"
        + data
        + b"\0"
    )


def source_inputs_digest(paths: list[Path] | None = None) -> str:
    digest = hashlib.sha256()
    for path in paths or canonical_input_paths():
        digest.update(_canonical_record(path))
    return digest.hexdigest()


def _status_paths(record: str) -> list[str]:
    """Extract paths from one porcelain-v1 status record."""

    if len(record) < 3:
        return []
    value = record[3:]
    if " -> " in value:
        return [part.strip().strip('"') for part in value.split(" -> ")]
    return [value.strip().strip('"')]


def source_worktree_entries() -> list[str]:
    output = _git("status", "--porcelain=v1", "--untracked-files=all")
    entries: list[str] = []
    for record in output.splitlines():
        paths = _status_paths(record)
        if any(not is_ignored_relative(path) for path in paths):
            entries.append(record)
    return entries


def source_worktree_status() -> str:
    return "DIRTY" if source_worktree_entries() else "CLEAN"


def sha256_path(path: Path) -> str:
    """Hash a task source without traversing build/cache directories."""

    if path.is_file():
        return hashlib.sha256(path.read_bytes()).hexdigest()
    if path.is_dir():
        digest = hashlib.sha256()
        children = sorted(
            child for child in path.rglob("*")
            if child.is_file() and not is_ignored_relative(relative(child))
        )
        for child in children:
            digest.update(_canonical_record(child))
        return digest.hexdigest()
    raise FileNotFoundError(relative(path))
