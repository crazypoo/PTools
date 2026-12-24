#!/usr/bin/env python3
"""Generate the concrete PT6-P0-032 public API diff evidence.

The static API-freeze contract proves that the repository has an API inventory
and a migration manifest.  This command performs the release comparison as a
separate, reproducible step and refuses to turn an unreviewed removal into an
approved one.
"""

from __future__ import annotations

import hashlib
import json
import re
import subprocess
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo


ROOT = Path(__file__).resolve().parents[2]
OUTPUT = ROOT / "report/pt6-p0/api-diff-evidence.json"
LOG = ROOT / "report/pt6-p0/api-diff.log"


def now() -> str:
    return datetime.now(ZoneInfo("Asia/Shanghai")).isoformat(timespec="seconds")


def sha256(path: Path) -> str | None:
    if not path.is_file():
        return None
    return hashlib.sha256(path.read_bytes()).hexdigest()


def run(*command: str) -> tuple[int, str, str]:
    try:
        result = subprocess.run(
            list(command),
            cwd=ROOT,
            capture_output=True,
            text=True,
            timeout=900,
        )
    except (OSError, subprocess.TimeoutExpired) as error:
        return 127, "", f"{type(error).__name__}: {error}"
    return result.returncode, result.stdout, result.stderr


def git_revision() -> str:
    code, stdout, _ = run("git", "rev-parse", "HEAD")
    return stdout.strip() if code == 0 and stdout.strip() else "working-tree"


def input_digest() -> str:
    digest = hashlib.sha256()
    for relative in (
        "VERSION",
        "Package.swift",
        "Package.resolved",
        "PooTools.xcworkspace/xcshareddata/swiftpm/Package.resolved",
        "Podfile.lock",
        "report/current/public_api.json",
    ):
        digest.update(relative.encode())
        digest.update(b"\0")
        path = ROOT / relative
        if path.is_file():
            digest.update(path.read_bytes())
    return digest.hexdigest()


def working_tree_diff_digest() -> str:
    try:
        diff = subprocess.run(
            ["git", "diff", "--no-ext-diff", "--binary"],
            cwd=ROOT,
            capture_output=True,
            check=False,
        ).stdout
    except OSError:
        diff = b""
    return hashlib.sha256(diff).hexdigest()


def version_facts(command: str) -> tuple[str | None, str | None]:
    code, stdout, stderr = run("ruby", "Scripts/CI/version_facts.rb", command)
    if code != 0:
        return None, (stdout + stderr).strip() or f"version_facts exit={code}"
    value = stdout.strip()
    return value or None, None


def entries_from_allowlist(path: Path | None) -> set[str]:
    if path is None or not path.is_file():
        return set()
    return {
        line.strip()
        for line in path.read_text(encoding="utf-8").splitlines()
        if line.strip() and not line.lstrip().startswith("#")
    }


def diff_entries(stderr: str, prefix: str) -> set[str]:
    return {line[len(prefix):] for line in stderr.splitlines() if line.startswith(prefix)}


def summary_counts(stdout: str) -> dict[str, int]:
    counts: dict[str, int] = {}
    for key in ("old", "new", "added", "removed"):
        match = re.search(rf"^\s*{key}=(\d+)\s*$", stdout, re.MULTILINE)
        if match:
            counts[key] = int(match.group(1))
    return counts


def main() -> int:
    version = (ROOT / "VERSION").read_text(encoding="utf-8").strip()
    latest_formal_tag, formal_error = version_facts("latest-formal-tag")
    baseline_tag, baseline_error = version_facts("latest-api-baseline-tag")

    baseline = ROOT / "api-baseline" / str(baseline_tag) / "public_api.json" if baseline_tag else None
    current = ROOT / "report/current/public_api.json"
    exact_allowlist = ROOT / f"api-baseline/removals_{version}.txt"
    development_allowlist = ROOT / f"api-baseline/removals_{version}-dev.txt"
    allowlist = exact_allowlist if exact_allowlist.is_file() else (
        development_allowlist if development_allowlist.is_file() else None
    )

    errors: list[str] = []
    for label, path in (("baseline", baseline), ("current API report", current)):
        if path is None or not path.is_file():
            errors.append(f"missing {label}: {path or 'not resolved'}")
    if formal_error:
        errors.append(f"latest formal tag lookup failed: {formal_error}")
    if baseline_error:
        errors.append(f"latest API baseline lookup failed: {baseline_error}")
    if allowlist is None:
        errors.append(f"missing reviewed removal allowlist for {version}")

    payload: dict[str, object] = {
        "schemaVersion": 1,
        "plan": "PT6-P0-032",
        "version": version,
        "generatedAt": now(),
        "sourceRevision": git_revision(),
        "sourceInputsDigest": input_digest(),
        "workingTreeDiffSHA256": working_tree_diff_digest(),
        "latestFormalTag": latest_formal_tag,
        "latestFrozenBaselineTag": baseline_tag,
        "baselineFallback": bool(latest_formal_tag and baseline_tag and latest_formal_tag != baseline_tag),
        "baseline": str(baseline.relative_to(ROOT)) if baseline else None,
        "current": str(current.relative_to(ROOT)),
        "allowlist": str(allowlist.relative_to(ROOT)) if allowlist else None,
        "baselineSHA256": sha256(baseline) if baseline else None,
        "currentSHA256": sha256(current),
        "allowlistSHA256": sha256(allowlist) if allowlist else None,
        "status": "BLOCKED_INPUT" if errors else "NOT_RUN",
        "comparison": {},
        "unexpectedRemovals": [],
        "staleAllowlistEntries": [],
        "errors": errors,
    }

    if not errors:
        assert baseline is not None
        assert allowlist is not None
        command = [
            "ruby",
            "Scripts/compare_public_api.rb",
            str(baseline.relative_to(ROOT)),
            str(current.relative_to(ROOT)),
            f"--allow-removals-file={allowlist.relative_to(ROOT)}",
        ]
        code, stdout, stderr = run(*command)
        # compare_public_api.rb prints every removed declaration before it
        # validates the allowlist, so one invocation retains the full diff and
        # avoids making the release gate parse two independently generated
        # reports.
        removed = diff_entries(stderr, "- ")
        allowlisted = entries_from_allowlist(allowlist)
        unexpected = sorted(removed - allowlisted)
        stale = sorted(allowlisted - removed)
        payload["command"] = command
        payload["comparison"] = summary_counts(stdout)
        payload["comparisonExitCode"] = code
        payload["removedDeclarationCount"] = len(removed)
        payload["approvedRemovalCount"] = len(removed & allowlisted)
        payload["unexpectedRemovals"] = unexpected
        payload["staleAllowlistEntries"] = stale
        payload["status"] = "PASS" if code == 0 else "FAIL"
        log = "\n".join(
            [
                "$ " + " ".join(command),
                stdout.rstrip(),
                stderr.rstrip(),
                "",
                f"removed={len(removed)} approved={len(removed & allowlisted)} unexpected={len(unexpected)} stale={len(stale)}",
            ]
        )
    else:
        log = "\n".join(["PT6-P0-032 input errors:", *errors])

    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    LOG.write_text(log.rstrip() + "\n", encoding="utf-8")

    print(
        f"PT6-P0-032 status={payload['status']} baseline={baseline_tag or 'unresolved'} "
        f"removed={payload.get('removedDeclarationCount', 0)} "
        f"unexpected={len(payload.get('unexpectedRemovals', []))} "
        f"stale={len(payload.get('staleAllowlistEntries', []))}"
    )
    if payload["status"] != "PASS":
        for item in list(payload.get("unexpectedRemovals", []))[:10]:
            print(f"UNAPPROVED_REMOVAL: {item}")
        for item in list(payload.get("staleAllowlistEntries", []))[:10]:
            print(f"STALE_ALLOWLIST_ENTRY: {item}")
        return 1
    print(f"PASS: API diff evidence written to {OUTPUT.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
