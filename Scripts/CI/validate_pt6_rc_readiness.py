#!/usr/bin/env python3
# English: Keep RC/GA authorization separate from code-side readiness.
# Español: Mantiene la autorización RC/GA separada de la preparación del código.
# 中文：将 RC/GA 授权与代码侧 readiness 分开，避免自动创建发布标签。

from __future__ import annotations

import argparse
import json
import subprocess
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--require-ready", action="store_true", help="require runtime evidence and explicit approval")
    args = parser.parse_args()

    required = [
        "docs/PT6/PT6_RELEASE_POLICY.md",
        "docs/PT6/PT6_RC_READINESS.md",
        "docs/PT6/PT6_HOST_MIGRATION_PACKET.md",
        "report/current/public_api.json",
        "Scripts/public_api_freeze.json",
    ]
    missing = [path for path in required if not (ROOT / path).is_file()]
    if missing:
        for path in missing:
            print(f"FAIL: RC readiness input is missing: {path}")
        return 1

    readiness = (ROOT / "docs/PT6/PT6_RC_READINESS.md").read_text(encoding="utf-8")
    if "不自动创建或推送 tag" not in readiness:
        print("FAIL: RC readiness must explicitly prohibit automatic tag creation")
        return 1
    if "Jax" not in readiness:
        print("FAIL: RC readiness must identify Jax as the final release authority")
        return 1

    if args.require_ready:
        approval = ROOT / "report/pt6/rc/approval.json"
        if not approval.is_file():
            print("FAIL: explicit RC approval artifact is missing")
            return 1
        try:
            payload = json.loads(approval.read_text(encoding="utf-8"))
        except json.JSONDecodeError as error:
            print(f"FAIL: RC approval artifact is invalid JSON: {error}")
            return 1
        if not isinstance(payload, dict):
            print("FAIL: RC approval artifact root must be an object")
            return 1
        current_sha = subprocess.run(
            ["git", "rev-parse", "HEAD"], cwd=ROOT, text=True, capture_output=True, check=False
        ).stdout.strip()
        required_fields = ("status", "sha", "authorizedBy", "consumerEvidence", "hostEvidence")
        missing = [field for field in required_fields if not payload.get(field)]
        if missing:
            print("FAIL: RC approval artifact is missing " + ", ".join(missing))
            return 1
        if payload.get("status") != "approved" or payload.get("authorizedBy") != "Jax":
            print("FAIL: RC approval artifact must be status=approved and authorizedBy=Jax")
            return 1
        if current_sha and payload.get("sha") != current_sha:
            print(f"FAIL: RC approval SHA mismatch; expected={current_sha} actual={payload.get('sha')}")
            return 1
        print(f"PASS: strict RC readiness approved at {current_sha}")
        return 0

    print("PASS: RC readiness contract is present; status=PENDING_EXTERNAL_VALIDATION")
    print("NOTE: no RC or GA tag was created; runtime evidence and Jax authorization are still required")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
