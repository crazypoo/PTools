#!/usr/bin/env python3
"""Validate the single PT601-V8 handoff boundary for task 054."""

from __future__ import annotations

import argparse
import hashlib
import json
import subprocess
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
GOVERNANCE = ROOT / "Data/pt601-v8-release-governance.json"
HANDOFF = ROOT / "docs/PT601/PT601_V8_PHASE_F_HANDOFF.md"
EXTERNAL_KEYS = ("consumerMatrix", "archive", "runtime", "device")


def fail(message: str) -> None:
    raise SystemExit(f"FAIL [PT601_V8_HANDOFF] {message}")


def git(*args: str) -> str:
    result = subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True, check=False)
    if result.returncode != 0:
        fail(f"git {' '.join(args)} failed: {result.stderr.strip()}")
    return result.stdout.strip()


def working_tree_digest() -> str:
    paths = set(git("diff", "--name-only", "HEAD").splitlines())
    paths.update(git("ls-files", "--others", "--exclude-standard").splitlines())
    digest = hashlib.sha256()
    for relative in sorted(path for path in paths if path):
        path = ROOT / relative
        if not path.is_file():
            continue
        digest.update(relative.encode("utf-8"))
        digest.update(b"\0")
        digest.update(path.read_bytes())
        digest.update(b"\0")
    return digest.hexdigest()


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--report-path", type=Path)
    args = parser.parse_args()

    try:
        governance = json.loads(GOVERNANCE.read_text(encoding="utf-8"))
    except (FileNotFoundError, json.JSONDecodeError) as error:
        fail(f"cannot load governance: {error}")
    if governance.get("schema") != "PT601-V8-Release-Governance/1":
        fail("governance schema mismatch")
    phases = governance.get("phases", {})
    if any(phases.get(phase) != "CODE_DONE" for phase in ("A", "B", "C", "D", "E", "F")):
        fail("all A..F phases must be CODE_DONE at handoff")
    external = governance.get("externalEvidence")
    if not isinstance(external, dict) or any(external.get(key) != "PENDING_JAX" for key in EXTERNAL_KEYS):
        fail("handoff cannot self-attest external evidence")
    if governance.get("tagPolicy") != "JAX_DECIDES" or governance.get("policy", {}).get("noAutomaticCommitPushTag") is not True:
        fail("handoff tag/commit policy drifted")
    if not HANDOFF.is_file():
        fail("handoff document is missing")
    gate = (ROOT / "Scripts/CI/validate_pt601_release_gate.py").read_text(encoding="utf-8")
    if "validate_pt601_v8_phase_e.py" not in gate:
        fail("single release gate is not wired to Phase E")
    if git("rev-parse", "6.0.0") == "":
        fail("protected 6.0.0 tag is missing")

    revision = git("rev-parse", "HEAD")
    tree = git("rev-parse", "HEAD^{tree}")
    status = git("status", "--porcelain")
    dirty_digest = working_tree_digest() if status else None
    report = {
        "schema": "PT601-V8-Handoff/1",
        "plan": "PT601-V8-001..054",
        "headRevision": revision,
        "headTree": tree,
        "candidateRevision": revision if not status else f"{revision}+DIRTY",
        "candidateTree": tree if not status else None,
        "workingTreeDigest": dirty_digest,
        "worktree": "DIRTY" if status else "CLEAN",
        "phases": phases,
        "externalEvidence": {key: "PENDING_JAX" for key in EXTERNAL_KEYS},
        "tagPolicy": "JAX_DECIDES",
        "protectedTag": "6.0.0",
        "automaticMutation": False,
    }
    if args.report_path:
        path = args.report_path if args.report_path.is_absolute() else ROOT / args.report_path
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(
        f"PASS [PT601_V8_HANDOFF] tasks=54 head={revision} headTree={tree} "
        f"worktree={report['worktree']} workingTreeDigest={dirty_digest or tree} "
        f"external=PENDING_JAX tagPolicy=JAX_DECIDES"
    )
    print("NOTE: Xcode consumer build, Archive, runtime, performance, accessibility and device verification remain PENDING_JAX")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
