# G2 staged rendering evidence

Base: 74ed8742c659fbbaddef9ac9a85c27ff74b6f744. Scope: TAB-004–006, 008–010, 014, 024, 025.
G0 is still BLOCKED, G1 live integration is still pending. No PR-triggered workflow or combined status evidence was returned for the base commit. Accordingly this is a **staged component implementation, not a live renderer activation or completed gate**.

| Task | Implementation | Remaining evidence |
|---|---|---|
| TAB-004 | DynamicSurface uses existing PTVisualStyleResolver for child surfaces and guarded UIGlassContainerEffect for fusion | Xcode SDK compilation, actual optical merge and video |
| TAB-005 | Existing material/classic fallback and Reduce Transparency resolver | iOS 17/18 and accessibility runtime; trait refresh wiring |
| TAB-006 | Existing shared mask receives slot-anchor mapping helper in SelectionCoordinator | Attach to actual dynamic row and animate/verify real frames |
| TAB-008 | Reused UITableView cells, stable ID rows, title/image/selected/badge, selection callback | Connect transaction and real overflow slot; verify long-list reachability |
| TAB-009 | Single growing bar/menu surface, bottom anchor, spring, presentation-height interruption | Real device visual comparison; animation performance, native fusion |
| TAB-010 | Separate UIControl and action content ownership, center/trailing geometry | Legacy center integration and actual center slot reservation, real index callback |
| TAB-014 | Lightweight menu media from systemImage/systemSelectedImage or fallback; reject action content owned elsewhere | Real tab media/inset reuse, Lottie lifecycle, cancellation |
| TAB-024 | Generation and single UIViewPropertyAnimator; reset; 100-cycle XCTest source | XCTest execution and actual state reducer/host interruption integration |
| TAB-025 | PTBadgeContent keyed store, exact real counts, saturated aggregate 99+, nonnumeric dot, identity removal | Live badge/drag callbacks, selected representative display, minimize, reordering integration |

All nine tasks remain IN_PROGRESS. No Xcode or iOS device run was performed. New tests are supplied, not passed. The standalone surface is internal and not installed by PTTabBarView; it is not a replacement for the existing controller. The host must supply a measured menu height, existing row and mask, actual action placement and stable ID selection callbacks. Center prototype geometry is not final: center slot reservation belongs to actual projection/row integration. Menu shows unread text in a lightweight row, not a final badge visual. Aggregate uses the documented single-badge alternative; no aggregate drag deletion. Existing legacy API and renderer unchanged.

Apple public API reference: https://developer.apple.com/documentation/uikit/uiglasscontainereffect and https://developer.apple.com/videos/play/wwdc2025/284/ (nested glass elements, spacing). SDK availability guard follows the existing resolver. Verify native effect layout, Reduce Motion/Transparency notification handling, mask and hit regions in actual host, then run G0/G1 and G2 tests on iOS. No merge or release.
