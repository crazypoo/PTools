#!/usr/bin/env python3
"""Generate the evidence-driven PT6-V5 001..144 ledger and handoff document."""

from __future__ import annotations

import hashlib
import json
import subprocess
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo

from pt6_v5_catalog import TASKS


ROOT = Path(__file__).resolve().parents[2]
OUTPUT = ROOT / "Data/pt6-v5-status.json"
DOC_OUTPUT = ROOT / "docs/PT6/PT6_V5_001_144_IMPLEMENTATION_STATUS.md"
EVIDENCE = ROOT / "report/pt6-v5/task-evidence.json"


def git(*args: str) -> str:
    try:
        result = subprocess.run(["git", "-C", str(ROOT), *args], capture_output=True, text=True, check=False)
    except OSError:
        return ""
    return result.stdout.strip()


def source_digest() -> str:
    digest = hashlib.sha256()
    for relative in ("VERSION", "Package.swift", "Package.resolved", "Podfile", "Podfile.lock"):
        digest.update(relative.encode())
        digest.update(b"\0")
        path = ROOT / relative
        if path.is_file():
            digest.update(path.read_bytes())
    return digest.hexdigest()


def load_evidence() -> dict[str, dict[str, object]]:
    if not EVIDENCE.is_file():
        return {}
    try:
        payload = json.loads(EVIDENCE.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return {}
    return {
        str(item["taskID"]): item
        for item in payload.get("tasks", [])
        if isinstance(item, dict) and item.get("taskID")
    }


def counts(rows: list[dict[str, object]], field: str, values: tuple[str, ...]) -> dict[str, int]:
    return {value: sum(row.get(field) == value for row in rows) for value in values}


def write_doc(payload: dict[str, object]) -> None:
    summary = payload["summary"]
    lines = [
        "# PT6-V5-001～144 实施状态",
        "",
        f"- 版本：`{payload['version']}`",
        f"- 生成时间：`{payload['generatedAt']}`（Asia/Shanghai）",
        f"- source revision：`{payload['sourceRevision']}`",
        f"- sourceInputsDigest：`{payload['sourceInputsDigest']}`",
        f"- 工作树：`{payload['workingTree']}`；dirty 不是候选通过证据。",
        "- 真机、签名、Archive、相机/相片/BLE/权限/音频/Face ID/多 Scene 由 Jax 验证；`PENDING_JAX` 不计通过。",
        "- 本阶段不创建 commit、tag 或 release。",
        "",
        "## 总体汇总",
        "",
        f"- 实施：`{summary['implementation']['CODE_DONE']}/144 CODE_DONE`，`{summary['implementation']['NO_CHANGE_VERIFIED']} NO_CHANGE_VERIFIED`，`{summary['implementation']['BLOCKED']} BLOCKED`，`{summary['implementation']['TODO']} TODO`",
        f"- 静态：`{summary['static']['PASS']} PASS`，`{summary['static']['FAIL']} FAIL`，`{summary['static']['BLOCKED_ENV']} BLOCKED_ENV`，`{summary['static']['NOT_RUN']} NOT_RUN`",
        f"- 单元/集成：`{summary['unit']['PASS']} PASS`，`{summary['unit']['FAIL']} FAIL`，`{summary['unit']['BLOCKED_ENV']} BLOCKED_ENV`，`{summary['unit']['NOT_RUN']} NOT_RUN`，`{summary['unit']['NOT_APPLICABLE']} NOT_APPLICABLE`",
        f"- Consumer：`{summary['consumerBuild']['PASS']} PASS`，`{summary['consumerBuild']['FAIL']} FAIL`，`{summary['consumerBuild']['BLOCKED_ENV']} BLOCKED_ENV`，`{summary['consumerBuild']['NOT_RUN']} NOT_RUN`",
        f"- 真机：`{summary['device']['PENDING_JAX']} PENDING_JAX`，`{summary['device']['PASS']} PASS`，`{summary['device']['FAIL']} FAIL`。",
        "",
        "## 分阶段进度",
        "",
        "| 阶段 | 任务范围 | 代码闭环 | 静态 PASS/总数 | 单元/集成 PASS/适用数 | Consumer PASS/适用数 | 真机待 Jax |",
        "| --- | --- | ---: | ---: | ---: | ---: | ---: |",
    ]
    for phase in "ABCDEFGHIJ":
        rows = [row for row in payload["tasks"] if row["phase"] == phase]
        applicable_unit = [row for row in rows if row["unit"] != "NOT_APPLICABLE"]
        applicable_consumer = [row for row in rows if row["consumerBuild"] != "NOT_APPLICABLE"]
        lines.append(
            f"| {phase} | `{rows[0]['taskID']}～{rows[-1]['taskID']}` | "
            f"{sum(row['implementation'] in {'CODE_DONE', 'NO_CHANGE_VERIFIED'} for row in rows)}/{len(rows)} | "
            f"{sum(row['static'] == 'PASS' for row in rows)}/{len(rows)} | "
            f"{sum(row['unit'] == 'PASS' for row in applicable_unit)}/{len(applicable_unit) or 0} | "
            f"{sum(row['consumerBuild'] == 'PASS' for row in applicable_consumer)}/{len(applicable_consumer) or 0} | "
            f"{sum(row['device'] == 'PENDING_JAX' for row in rows)} |"
        )
    lines.extend([
        "",
        "## 逐项 ledger",
        "",
        "| 任务 | 优先级 | 实施 | 静态 | 单元/集成 | Consumer | 真机 | 证据/阻塞 |",
        "| --- | --- | --- | --- | --- | --- | --- | --- |",
    ])
    for row in payload["tasks"]:
        evidence = row.get("evidence", [])
        detail = "; ".join(row.get("blockers", [])) or "; ".join(evidence[:2]) or "待实施"
        lines.append(
            f"| `{row['taskID']}` | {row['priority']} | {row['implementation']} | {row['static']} | "
            f"{row['unit']} | {row['consumerBuild']} | {row['device']} | {detail} |"
        )
    lines.extend([
        "",
        "## 结论",
        "",
        "只有同一 source revision、同一 sourceInputsDigest 的原始 evidence 才能进入 release candidate。`NOT_RUN`、`BLOCKED_ENV`、`PENDING_JAX` 和 dirty tree 均不等于通过。",
        "",
    ])
    DOC_OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    DOC_OUTPUT.write_text("\n".join(lines), encoding="utf-8")


def main() -> int:
    evidence = load_evidence()
    revision = git("rev-parse", "HEAD") or "working-tree"
    dirty = git("status", "--short")
    digest = source_digest()
    rows: list[dict[str, object]] = []
    for task in TASKS:
        item = evidence.get(task["taskID"], {})
        implementation = item.get("implementation", "TODO")
        if implementation not in {"TODO", "IN_PROGRESS", "CODE_DONE", "NO_CHANGE_VERIFIED", "BLOCKED"}:
            implementation = "TODO"
        row = {
            **task,
            "implementation": implementation,
            "static": item.get("static", "NOT_RUN"),
            "unit": item.get("unit", "NOT_APPLICABLE"),
            "consumerBuild": item.get("consumerBuild", "NOT_RUN"),
            "device": item.get("device", "NOT_APPLICABLE"),
            "sourceRevision": revision,
            "sourceInputsDigest": digest,
            "changedFiles": item.get("changedFiles", []),
            "evidence": item.get("evidence", []),
            "blockers": item.get("blockers", []),
            "notes": item.get("notes", ""),
        }
        rows.append(row)

    payload = {
        "schemaVersion": 1,
        "plan": "PT6-V5-001..144",
        "version": (ROOT / "VERSION").read_text(encoding="utf-8").strip(),
        "generatedAt": datetime.now(ZoneInfo("Asia/Shanghai")).isoformat(timespec="seconds"),
        "sourceRevision": revision,
        "sourceInputsDigest": digest,
        "workingTree": "CLEAN" if not dirty else "DIRTY",
        "tasks": rows,
        "summary": {
            "implementation": counts(rows, "implementation", ("CODE_DONE", "NO_CHANGE_VERIFIED", "BLOCKED", "TODO", "IN_PROGRESS")),
            "static": counts(rows, "static", ("PASS", "FAIL", "BLOCKED_ENV", "NOT_RUN", "NOT_APPLICABLE")),
            "unit": counts(rows, "unit", ("PASS", "FAIL", "BLOCKED_ENV", "NOT_RUN", "NOT_APPLICABLE")),
            "consumerBuild": counts(rows, "consumerBuild", ("PASS", "FAIL", "BLOCKED_ENV", "NOT_RUN", "NOT_APPLICABLE")),
            "device": counts(rows, "device", ("PENDING_JAX", "PASS", "FAIL", "NOT_RUN", "NOT_APPLICABLE")),
        },
    }
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    write_doc(payload)
    print(json.dumps(payload["summary"], ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
