# PT603 V4 handoff

PT603 V4 closes the minimal collection compatibility/performance path on top
of the immutable PT603 V3 anchor `5b09d16dfad0c6cf9f839b35271eedff6eb11763`
(`965ea25a0043199166c712024a942c6701bc5aa4`).

Static source work is complete for tasks PT603-V4-001..009. The current gate
is `Scripts/CI/validate_pt603_v4_release_gate.py`; working-tree mode is only
development feedback and is never release evidence. The A/B harness binds
raw external samples to the exact candidate SHA/tree, fixture/source hash,
host, seed, device, OS, SDK, Xcode and workload version. Missing or partial
samples remain `PENDING_JAX`; no synthetic measurements are accepted.

Jax still owns Xcode build/archive, simulator/real-device validation,
Instruments evidence, visual/interaction checks and the final 6.0.3 tag.
