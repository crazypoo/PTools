# PTLayout 5.67.1 migration checklist

<!-- English: Migrate one ownership boundary at a time; do not mechanically replace every layout call. -->
<!-- Español: Migra un límite de propiedad cada vez; no reemplaces todas las llamadas mecánicamente. -->
<!-- 中文：按所有权边界逐步迁移，不要机械替换全部布局调用。 -->

## Before changing a file

- [ ] Record `.snp`, `NSLayoutConstraint.activate`, manual constraint constructors, and anchor constraints in `report/layout/Full_Layout_Inventory.csv`.
- [ ] Confirm the file is a PTools-owned Auto Layout consumer, not a CollectionView layout algorithm, drawing path, frame animation, or third-party compatibility boundary.
- [ ] Add the appropriate consumer dependency (`PToolsConstraintLayout`) without making the standalone target depend on the umbrella target.

## Translation table

| Legacy | PTLayout |
| --- | --- |
| `view.snp.makeConstraints` | `view.ptLayout.makeConstraints` |
| `view.snp.updateConstraints` | `view.ptLayout.updateConstraints` |
| `view.snp.remakeConstraints` | `view.ptLayout.remakeConstraints` |
| `view.snp.prepareConstraints` | `view.ptLayout.prepareConstraints` |
| `view.snp.removeConstraints` | `view.ptLayout.removeConstraints` |
| `Constraint` | `PTLayoutConstraint` |
| `ConstraintGroup` | `PTLayoutConstraintGroup` |

`updateConstraints` intentionally does not upsert an unknown signature. Use `upsertConstraints` only when the caller explicitly wants that behavior.

## Required checks per migrated file

- [ ] The view is added to its intended hierarchy before positional constraints are made.
- [ ] Width/height-only constants remain legal for standalone views.
- [ ] Safe-area, keyboard, layout-margin, readable-content, scroll-view, and RTL guides use the actual UIKit guide.
- [ ] `remake` failure leaves the old PTLayout group active.
- [ ] Foreign SnapKit/storyboard constraints are not removed by PTLayout.
- [ ] New comments use English, Spanish, and Chinese.
- [ ] Run the file's Swift parse/type-check and the iOS Simulator Debug/Release Xcode build.
- [ ] Run the dedicated runtime XCTest and attach its `.xcresult`; a type-check or fixture count is not runtime parity.
- [ ] Attach visual screenshots, unsatisfiable-constraint output, and the current simulator/OS/commit metadata.

## Explicit exemptions

The following remain outside PTLayout ownership and need a row in the inventory with a reason and regression path:

- `PooToolsLayout` / CollectionViewPagingLayout and collection layout algorithms.
- `layoutSubviews` geometry, drawing, shadow paths, transforms, camera/player frame calculations.
- UIStackView's arranged-subview internals.
- Third-party and legacy `.snp` compatibility code.

## Release evidence

Run:

```text
python3 Scripts/CI/audit_layout.py
python3 Scripts/CI/validate_layout_negative_fixtures.py
bash Scripts/CI/run_ptlayout_differential_tests.sh
# Set both report paths to the files generated for the candidate being reviewed.
bash Scripts/CI/validate_ptlayout_release.sh "$PTLAYOUT_EXECUTION_REPORT" "$PTLAYOUT_VISUAL_REPORT"
```

The static scripts do not replace Xcode Simulator, CocoaPods consumer, accessibility, visual, or physical-device validation.

## 5.67.1 incident recovery rules

- Keep existing `.snp` consumers unchanged unless the file is listed in the opt-in manifest and its runtime fixture passes.
- `ptLayout.updateConstraints` follows SnapKit's first-update make behavior; `updateIfExists` remains strict.
- A failed prepare/remake must leave the old view state and autoresizing-mask ownership unchanged.
- Use [the opt-in migration manifest](PTLAYOUT_OPT_IN_MIGRATION_MANIFEST.md) as the source of truth for every future migration.

中文：5.67.1 只修复 PTLayout 引擎与验证链路，不重新执行全仓替换。
Español: 5.67.1 solo corrige el motor PTLayout y sus puertas de validación; no repite una sustitución global.
