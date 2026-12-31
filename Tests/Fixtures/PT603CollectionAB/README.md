# PT603 Collection A/B fixture

This fixture is a host overlay, not a Demo dependency. It uses only the
public `PTCollectionView`, `PTCollectionViewConfig`, `PTSection`, `PTRows` and
`PTCollectionScrollConfiguration` APIs, so the exact same source can be used
against the immutable `6.0.2` tag and the 6.0.3 candidate.

## Three required workloads

1. `fixed-normal-10k-first-screen`: call `loadFixedNormal10K(completion:)` and
   measure from the start of `showCollectionDetail` until the completion after
   the first visible cell is available.
2. `public-single-row-update`: after the first workload is stable, call
   `updatePublicSingleRow(completion:)` and assert that
   `firstVisibleCellTitle()` becomes `PT603 updated row`. Also run
   `updatePublicInvisibleRow(completion:)` as a separate non-visible update.
3. `item-snap-drag-deceleration`: call `enableItemSnap()`, then perform the
   same scripted drag/deceleration gesture on the returned finite horizontal
   paging configuration and record hitch ratio and main thread work.

The host, seed, row count, layout, gesture script, build configuration and
device must remain identical. Do not add candidate-only diagnostics to the
6.0.2 checkout. The fixture manifest and sample schema are in
`Data/pt603-v4-ab-manifest.json` and `Data/pt603-v4-acceptance-matrix.json`.

## Two explicit schemes

Use the same fixture overlay with these two scheme labels:

- `PT603-AB-6.0.2`: checkout/tag `6.0.2`, production Release configuration.
- `PT603-AB-6.0.3-candidate`: candidate SHA or the current working tree,
  production Release configuration.

For an existing iOS host, add this single fixture file to the host target in
both checkouts and run the same three workload IDs. The helper below prepares
the two source overlays and emits a machine-readable run manifest; it does
not create samples or claim a performance result:

```bash
python3 Scripts/CI/pt603_v4_ab_harness.py \
  --baseline 6.0.2 \
  --candidate <candidate-sha> \
  --fixture Tests/Fixtures/PT603CollectionAB/PT603CollectionABHost.swift \
  --write-manifest /tmp/pt603-v4-ab-run.json
```

The resulting JSON is only an execution plan. Raw device samples must be
entered by Jax with `status=PASS`; absent or incomplete evidence stays
`PENDING_JAX`/`NOT_RUN`.
