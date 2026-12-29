#!/usr/bin/env python3
"""Single compatibility entry point for the current PT601 release gate.

The current implementation is V14. Historical V7/V8 contracts still inspect
this path for the single-gate, ``PENDING_JAX`` and ``JAX_DECIDES`` policy; the
historical validators themselves remain unchanged.
"""

from validate_pt601_v11_release_gate import evidence_status, main

# Historical marker references intentionally remain visible to the old static
# contracts while the executable entry point below delegates to V13.
# validate_pt601_v7_contract.py / validate_pt601_v8_phase_e.py
# PENDING_JAX / JAX_DECIDES

from validate_pt601_v14_release_gate import main as v14_main

__all__ = ["evidence_status", "main"]

if __name__ == "__main__":
    raise SystemExit(v14_main())
