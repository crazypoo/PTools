# PTools 6.0.3 V2 — PTCollectionView handoff

Implementation scope: `PT603-V2-001..022` from the V2 plan. The 6.0.2
baseline remains immutable at commit `fd851d48b5be252cc1c2a5b67bf33c4ac257a1d6`,
tree `03b6b83b36e49626f9cbdfde87e79b09ed37cfba`, tag `6.0.2`.

## Source status

- A `001..007`: transaction command ownership, stale logical ID filtering,
  immutable commit receipts, reuse class/nib signatures, local model indexing,
  and binding fast-path parity are implemented.
- B `008..012`: native layout boundaries, Tag geometry alignment, Waterfall
  prefix proof, bounded LRU cache signatures, and local invalidation are
  implemented.
- C `013..016`: queued infinite projection rebind, slot reconfiguration,
  page geometry generation, auto-scroll task generation, and drag session
  ownership are implemented.
- D `017..019`: PhotoKit index-path leases and 256-entry cap, logical
  page-generation Smart Prefetch single-flight, and token-owned Skeleton
  completion/lifecycle release are implemented.
- E `020..022`: public-API A/B fixture, fail-closed candidate gate, negative
  checks, and this handoff are implemented.

## Evidence split

| Area | Current state | Meaning |
| --- | --- | --- |
| Source | `CODE_DONE` | V2 source changes are present in the working tree. |
| Static parser | `PASS` when `validate_pt603_v2_release_gate.py` completes | `swiftc -frontend -parse` only; not a typecheck or Xcode build. |
| Unit/XCTest | `NOT_RUN` | The user will run Xcode tests/host validation. |
| Xcode/Archive | `PENDING_JAX` | Not run by this implementation pass. |
| Device/visual/Instruments | `PENDING_JAX` | Not run and no performance claim is made. |
| Tag | Not created | Jax decides after external validation. |

## Local static gate

Run against the current uncommitted checkout:

```bash
python3 Scripts/CI/validate_pt603_v2_release_gate.py --working-tree
```

Run against a committed candidate instead:

```bash
python3 Scripts/CI/validate_pt603_v2_release_gate.py --candidate <sha>
```

The gate validates the immutable baseline tag, V1 60-task closure, V2
001..022 ledger, scope, A/B fixture, candidate binding, required source paths,
and changed Swift parser status. It returns `78` for a missing parser tool and
`1` for a source/contract failure. It never converts missing device evidence
into a pass.

## A/B run handoff

The same source at
`Tests/Fixtures/PT603CollectionAB/PT603CollectionABHost.swift` is used for
both `PT603-AB-6.0.2` and `PT603-AB-6.0.3-candidate`. The minimum workloads are
10k fixed Normal first-screen, public single-row update, and Item Snap
drag/deceleration. `Scripts/CI/pt603_v2_ab_harness.py` prepares the run
manifest; it does not fabricate samples.

Preserve, for every raw sample: baseline/candidate SHA, fixture hash, device,
OS build, Xcode/SDK, Release configuration, workload/mode, elapsed time,
hitch ratio, CPU, memory peak and status. Mixed SHA/device/fixture samples are
invalid. Missing evidence remains `PENDING_JAX`.

## V1 residual crosswalk

The machine-readable crosswalk is in `Data/pt603-v2-scope.json`. In short:

- V1 `001..008` → V2 `020..022` (runnable fixture and candidate-aware gate)
- V1 `009..020` → V2 `001..007` (transactions and binding correctness)
- V1 `021..032` → V2 `008..012` (geometry and cache correctness)
- V1 `033..042` → V2 `013..016` (projection, snap, auto-scroll, drag)
- V1 `043..052` → V2 `017..019` (PhotoKit, pagination, Skeleton lifecycle)
- V1 `053..060` → V2 `020..022` (release evidence and handoff)
