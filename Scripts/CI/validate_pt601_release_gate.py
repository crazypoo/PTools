#!/usr/bin/env python3
"""Single compatibility entry point for the current PT601 release gate.

V7/V8 historical contracts still reference this path. The current
implementation is V11, with PENDING_JAX external evidence and JAX_DECIDES tag
policy preserved.
"""

from validate_pt601_v11_release_gate import evidence_status, main

__all__ = ["evidence_status", "main"]

if __name__ == "__main__":
    raise SystemExit(main())
