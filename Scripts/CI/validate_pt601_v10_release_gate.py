#!/usr/bin/env python3
"""Historical filename routed to the current PT601-V11 release gate.

V10 ledgers and checks remain historical evidence. The active release entry is
V11 and retains the JAX_DECIDES/PENDING_JAX hand-off policy.
"""

from __future__ import annotations

from validate_pt601_v11_release_gate import evidence_status, main

__all__ = ["evidence_status", "main"]


if __name__ == "__main__":
    raise SystemExit(main())
