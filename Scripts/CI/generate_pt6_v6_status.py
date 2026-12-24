#!/usr/bin/env python3
"""Generate the PT6-V6-001..088 implementation ledger and handoff report."""

from __future__ import annotations

import hashlib
import json
import subprocess
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo

from pt6_v6_catalog import PHASES, TASKS


ROOT = Path(__file__).resolve().parents[2]
EVIDENCE = ROOT / "report/pt6-v6/task-evidence.json"
OUTPUT = ROOT / "Data/pt6-v6-status.json"
DOC_OUTPUT = ROOT / "docs/PT6/PT6_V6_001_088_IMPLEMENTATION_STATUS.md"


def git(*args: str) -> str:
    result = subprocess.run(["git", "-C", str(ROOT), *args], capture_output=True, text=True, check=False)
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


def count(rows: list[dict[str, object]], field: str, value: str) -> int:
    return sum(row.get(field) == value for row in rows)


def row_for(task: dict[str, str], evidence: dict[str, object], revision: str, digest: str) -> dict[str, object]:
    implementation = evidence.get("implementation", "TODO")
    valid_implementation = {"TODO", "IN_PROGRESS", "CODE_DONE", "NO_CHANGE_VERIFIED", "BLOCKED"}
    if implementation not in valid_implementation:
        implementation = "TODO"
    return {
        **task,
        "implementation": implementation,
        "static": evidence.get("static", "NOT_RUN"),
        "unit": evidence.get("unit", "NOT_APPLICABLE"),
        "consumerBuild": evidence.get("consumerBuild", "NOT_RUN"),
        "device": evidence.get("device", "PENDING_JAX"),
        "sourceRevision": revision,
        "sourceInputsDigest": digest,
        "changedFiles": evidence.get("changedFiles", []),
        "evidence": evidence.get("evidence", []),
        "blockers": evidence.get("blockers", []),
        "notes": evidence.get("notes", ""),
    }


def write_doc(payload: dict[str, object]) -> None:
    rows = payload["tasks"]
    summary = payload["summary"]
    lines = [
        "# PT6-V6-001～088 实施状态",
        "",
        f"- 版本：`{payload['version']}`",
        f"- source revision：`{payload['sourceRevision']}`",
        f"- sourceInputsDigest：`{payload['sourceInputsDigest']}`",
        f"- 生成时间：`{payload['generatedAt']}`（Asia/Shanghai）",
        f"- 工作树：`{payload['workingTree']}`；dirty tree 不构成 release candidate 通过证据。",
        "- 真机、签名、Archive、权限、相机/音频/BLE/Face ID、多 Scene 和最终 Xcode consumer build 由 Jax 验证；本台账统一记为 `PENDING_JAX` 或 `NOT_RUN`。",
        "- PT6-V6-088 只记录授权边界，本轮不自动 commit、tag、push 或 publish。",
        "",
        "## 总体汇总",
        "",
        f"- 实施：`{summary['implementation']['CODE_DONE']}` CODE_DONE，`{summary['implementation']['NO_CHANGE_VERIFIED']}` NO_CHANGE_VERIFIED，`{summary['implementation']['BLOCKED']}` BLOCKED，`{summary['implementation']['TODO']}` TODO",
        f"- 静态：`{summary['static']['PASS']}` PASS，`{summary['static']['FAIL']}` FAIL，`{summary['static']['BLOCKED_ENV']}` BLOCKED_ENV，`{summary['static']['NOT_RUN']}` NOT_RUN",
        f"- 单元/集成：`{summary['unit']['PASS']}` PASS，`{summary['unit']['FAIL']}` FAIL，`{summary['unit']['BLOCKED_ENV']}` BLOCKED_ENV，`{summary['unit']['NOT_RUN']}` NOT_RUN",
        f"- Consumer：`{summary['consumerBuild']['PASS']}` PASS，`{summary['consumerBuild']['FAIL']}` FAIL，`{summary['consumerBuild']['BLOCKED_ENV']}` BLOCKED_ENV，`{summary['consumerBuild']['NOT_RUN']}` NOT_RUN",
        f"- 真机：`{summary['device']['PENDING_JAX']}` PENDING_JAX，`{summary['device']['PASS']}` PASS，`{summary['device']['FAIL']}` FAIL",
        "",
        "## 分阶段进度",
        "",
        "| 阶段 | 范围 | 实施闭环 | 静态 PASS/任务数 | Consumer PASS/任务数 | 真机待 Jax |",
        "| --- | --- | ---: | ---: | ---: | ---: |",
    ]
    for phase, metadata in PHASES.items():
        phase_rows = [row for row in rows if row["phase"] == phase]
        lines.append(
            f"| {phase} · {metadata['title']} | `{metadata['first']}～{metadata['last']}` | "
            f"{sum(row['implementation'] in {'CODE_DONE', 'NO_CHANGE_VERIFIED'} for row in phase_rows)}/{len(phase_rows)} | "
            f"{count(phase_rows, 'static', 'PASS')}/{len(phase_rows)} | "
            f"{count(phase_rows, 'consumerBuild', 'PASS')}/{len(phase_rows)} | "
            f"{count(phase_rows, 'device', 'PENDING_JAX')} |"
        )
    lines.extend(["", "## 逐项 ledger", "", "| 任务 | 优先级 | 实施 | 静态 | 单元/集成 | Consumer | 真机 | 证据/阻塞 |", "| --- | --- | --- | --- | --- | --- | --- | --- |"])
    for row in rows:
        evidence = row.get("evidence", [])
        blockers = row.get("blockers", [])
        detail = "; ".join(blockers or evidence or [row["scope"]])
        lines.append(
            f"| `{row['taskID']}` | {row['priority']} | {row['implementation']} | {row['static']} | "
            f"{row['unit']} | {row['consumerBuild']} | {row['device']} | {detail} |"
        )
    lines.extend(["", "## 结论", "", "只有同一 source revision、同一 sourceInputsDigest 的原始 evidence 才能进入 release candidate。NOT_RUN、BLOCKED_ENV、PENDING_JAX 和 dirty tree 均不等于通过。", ""])
    DOC_OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    DOC_OUTPUT.write_text("\n".join(lines), encoding="utf-8")


def main() -> int:
    evidence = load_evidence()
    revision = git("rev-parse", "HEAD") or "working-tree"
    digest = source_digest()
    rows = [row_for(task, evidence.get(task["taskID"], {}), revision, digest) for task in TASKS]
    statuses = {
        "PASS": 0, "FAIL": 0, "BLOCKED_ENV": 0, "NOT_RUN": 0,
    }
    summary = {
        "implementation": {key: count(rows, "implementation", key) for key in ("CODE_DONE", "NO_CHANGE_VERIFIED", "BLOCKED", "TODO", "IN_PROGRESS")},
        "static": {key: count(rows, "static", key) for key in statuses},
        "unit": {key: count(rows, "unit", key) for key in (*statuses, "NOT_APPLICABLE")},
        "consumerBuild": {key: count(rows, "consumerBuild", key) for key in statuses},
        "device": {key: count(rows, "device", key) for key in ("PENDING_JAX", "PASS", "FAIL", "NOT_RUN", "NOT_APPLICABLE")},
    }
    payload = {
        "schemaVersion": 1,
        "plan": "PT6-V6-001..088",
        "version": (ROOT / "VERSION").read_text(encoding="utf-8").strip(),
        "generatedAt": datetime.now(ZoneInfo("Asia/Shanghai")).isoformat(timespec="seconds"),
        "sourceRevision": revision,
        "sourceInputsDigest": digest,
        "workingTree": "CLEAN" if not git("status", "--short") else "DIRTY",
        "tasks": rows,
        "summary": summary,
    }
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    write_doc(payload)
    print(json.dumps(summary, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
