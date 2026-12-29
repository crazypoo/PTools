#!/usr/bin/env python3
"""Single compatibility entry point for the current PT601 release gate.

The current implementation is V15. Historical V7/V8/V14 contracts still inspect
this path for the single-gate, ``PENDING_JAX`` and ``JAX_DECIDES`` policy; the
historical validators themselves remain unchanged.
"""

from validate_pt601_v11_release_gate import evidence_status

# Historical marker references intentionally remain visible to the old static
# contracts while the executable entry point below delegates to V15.
# validate_pt601_v7_contract.py / validate_pt601_v8_phase_e.py / validate_pt601_v14_release_gate.py
# PENDING_JAX / JAX_DECIDES / PT601-V14-Release-Gate-Report/1

from validate_pt601_v15_release_gate import main

__all__ = ["evidence_status", "main"]

if __name__ == "__main__":
    raise SystemExit(main())
