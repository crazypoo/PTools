#!/usr/bin/env python3
# English: Validate the external-host migration packet without modifying host repositories.
# Español: Valida el paquete de migración de hosts externos sin modificar sus repositorios.
# 中文：验证外部宿主迁移包，但不修改外部宿主仓库。

from __future__ import annotations

from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
PACKET = ROOT / "Docs/PT6/PT6_HOST_MIGRATION_PACKET.md"


def main() -> int:
    if not PACKET.is_file():
        print("FAIL: host migration packet is missing")
        return 1
    text = PACKET.read_text(encoding="utf-8")
    required = [
        "NeonOcean_iOS",
        "CrazyDashboard",
        "YD1688",
        "PTools-only",
        "42 / 42",
        "44",
        "BLE",
        "ride history",
        "Replay",
        "首页 Banner",
        "不链双份 PTools",
        "真机待 Jax",
    ]
    missing = [item for item in required if item not in text]
    if missing:
        for item in missing:
            print(f"FAIL: host packet missing {item}")
        return 1
    print("PASS: external host migration packet is complete and explicitly non-mutating")
    print("NOTE: host branches and host runtime validation remain outside the PTools checkout")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
