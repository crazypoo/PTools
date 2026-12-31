//
//  PTCollectionScrollIntegration.swift
//  PooTools
//
// English: Public scrolling APIs and the logical-to-physical presentation bridge.
// Español: API públicas de desplazamiento y puente de presentación lógico-físico.
// 中文：公开滚动 API 与逻辑身份到物理身份的展示桥接。
//

import UIKit

// English: Keep collection paging arithmetic finite before it reaches Int or modulo.
// Español: Mantiene finita la aritmética de paginación antes de convertirla a Int o aplicar módulo.
// 中文：在转换为 Int 或执行取模前，统一保证 Collection 分页数学是有限且有界的。
enum PTCollectionPagingMath {
    static func roundedIndex(offset: CGFloat, extent: CGFloat) -> Int? {
        guard offset.isFinite, extent.isFinite, extent > 0 else { return nil }
        let quotient = Double((offset / extent).rounded())
        guard quotient.isFinite else { return nil }
        if quotient >= Double(Int.max) { return Int.max }
        if quotient <= Double(Int.min) { return Int.min }
        return Int(quotient)
    }

    static func clampedIndex(_ value: Int, count: Int) -> Int? {
        guard count > 0 else { return nil }
        return min(max(value, 0), count - 1)
    }

    static func normalizedIndex(_ value: Int, count: Int) -> Int? {
        guard count > 0 else { return nil }
        let remainder = value % count
        return remainder >= 0 ? remainder : remainder + count
    }

    static func adding(_ value: Int, _ delta: Int) -> Int {
        let (result, overflow) = value.addingReportingOverflow(delta)
        guard overflow else { return result }
        return delta >= 0 ? Int.max : Int.min
    }
}

@MainActor
extension PTCollectionView {
    // English: Keep indicator visibility on the canonical scroll host so layout updates cannot re-enable it accidentally.
    // Español: Mantiene la visibilidad de los indicadores en el host canónico para que los cambios de layout no los reactiven por accidente.
    // 中文：将滚动条可见性收口到统一滚动宿主，避免布局更新时意外重新显示。
    @nonobjc public func setScrollIndicatorsHidden(_ hidden: Bool) {
        collectionView.showsHorizontalScrollIndicator = !hidden && viewConfig.showsHorizontalScrollIndicator
        collectionView.showsVerticalScrollIndicator = !hidden && viewConfig.showsVerticalScrollIndicator
    }

    // English: Expose a small compatibility bridge for legacy banner controls.
    // Español: Expone un pequeño puente de compatibilidad para los controles heredados del banner.
    // 中文：为旧版 Banner 控制入口提供轻量兼容桥接。
    public func pauseAutomaticScroll() {
        autoScrollCoordinator.pause()
    }

    public func resumeAutomaticScroll() {
        autoScrollCoordinator.resume()
    }

    public func stopAutomaticScroll() {
        autoScrollCoordinator.stop()
    }

    func emitDragLifecycle(phase: PTCollectionDragPhase,
                           outcome: PTCollectionDragOutcome,
                           proposed: IndexPath?,
                           final: IndexPath?) {
        guard let sessionID = dragCoordinator.sessionID else { return }
        let context = PTCollectionDragContext(sessionID: sessionID,
                                              phase: phase,
                                              outcome: outcome,
                                              sourceRowIDs: dragCoordinator.sourceRowIDs,
                                              sourceLogicalIndexPaths: dragCoordinator.sourceIndexPaths.map(logicalIndexPath(for:)),
                                              proposedDestination: proposed,
                                              finalDestination: final,
                                              isLocalSession: dragCoordinator.isLocalSession)
        onDragLifecycle?(context)
    }

    // English: Apply a scroll contract atomically before changing UIKit layout state.
    // Español: Aplica el contrato de desplazamiento de forma atómica antes de cambiar el layout de UIKit.
    // 中文：在修改 UIKit 布局前原子化应用滚动契约。
    @discardableResult
    func applyScrollConfiguration(_ configuration: PTCollectionScrollConfiguration,
                                  rebuildLayout: Bool) -> Result<Void, PTCollectionScrollError> {
        guard let error = PTCollectionScrollValidator.validate(configuration, viewConfig: viewConfig) else {
            requestedScrollConfiguration = configuration
            effectiveScrollStyle = effectiveStyle(for: configuration,
                                                  itemCount: modelStore.sectionIdentifiers().count == 1
                                                    ? modelStore.rowIdentifiers(in: modelStore.sectionIdentifiers()[0]).count
                                                    : 0)
            lastScrollError = nil
            totalPages = pageCount(for: configuration,
                                   sections: modelStore.resolvedSections(modelStore.sectionIdentifiers()))
            autoScrollCoordinator.configure(configuration.autoScroll) { [weak self] in
                self?.nextPage(animated: true)
            }
            if rebuildLayout, self.collectionView.superview != nil {
                runtimeLayoutRevision &+= 1
                clearLayoutCaches()
                self.collectionView.setCollectionViewLayout(self.comboLayout(), animated: false)
                collectionView.layoutIfNeeded()
                updatePageGeometry(reason: .geometryChanged)
            }
            return .success(())
        }

        lastScrollError = error
        effectiveScrollStyle = .normal
        autoScrollCoordinator.stop()
        return .failure(error)
    }

    @discardableResult
    public func updateScrollConfiguration(_ configuration: PTCollectionScrollConfiguration,
                                          animated: Bool = false) -> Result<Void, PTCollectionScrollError> {
        guard !isLayoutTransitionActive else {
            lastScrollError = .transitionInProgress
            return .failure(.transitionInProgress)
        }
        let result = applyScrollConfiguration(configuration, rebuildLayout: false)
        guard case .success = result else { return result }
        viewConfig.scrollConfiguration = configuration
        runtimeLayoutRevision &+= 1
        clearLayoutCaches()
        let layout = comboLayout()
        if animated {
            collectionView.setCollectionViewLayout(layout, animated: true) { [weak self] _ in
                self?.updatePageGeometry(reason: .geometryChanged)
            }
        } else {
            collectionView.setCollectionViewLayout(layout, animated: false)
            updatePageGeometry(reason: .geometryChanged)
        }
        return .success(())
    }

    @discardableResult
    public func setScrollStyle(_ style: PTCollectionScrollStyle,
                               animated: Bool = false) -> Result<Void, PTCollectionScrollError> {
        var configuration = viewConfig.scrollConfiguration
        configuration.style = style
        return updateScrollConfiguration(configuration, animated: animated)
    }

    @discardableResult
    func configurePresentation(for sections: [PTSection],
                               preservingRowID: PTRowIdentifier? = nil,
                               fallbackPage: Int? = nil) -> PTCollectionIDSnapshot {
        var configuration = viewConfig.scrollConfiguration
        if configuration.paging.preservesVisibleRowOnUpdates,
           let preservedPage = preservedPage(for: sections,
                                             configuration: configuration,
                                             rowID: preservingRowID,
                                             fallbackPage: fallbackPage) {
            configuration.paging.initialPage = preservedPage
        }
        requestedScrollConfiguration = configuration
        let itemCount = sections.count == 1 ? sections.first?.rows?.count ?? 0 : 0
        if let validationError = PTCollectionScrollValidator.validate(configuration, viewConfig: viewConfig) {
            lastScrollError = validationError
            effectiveScrollStyle = .normal
            presentationAdapter.reset()
            totalPages = pageCount(for: configuration, sections: sections)
            return normalSnapshot(for: sections)
        }

        if configuration.style.isInfinite, cellInCollectionV2 == nil, cellInCollection != nil {
            let error = PTCollectionScrollError.legacyProviderNotLoopSafe
            lastScrollError = error
            effectiveScrollStyle = .normal
            presentationAdapter.reset()
            totalPages = pageCount(for: configuration, sections: sections)
            return normalSnapshot(for: sections)
        }

        switch presentationAdapter.configure(sections: sections, configuration: configuration) {
        case .success(let snapshot):
            effectiveScrollStyle = effectiveStyle(for: configuration, itemCount: itemCount)
            lastScrollError = presentationAdapter.lastError
            totalPages = pageCount(for: configuration, sections: sections)
            didSetInitialPage = false
            autoScrollCoordinator.configure(configuration.autoScroll) { [weak self] in
                self?.nextPage(animated: true)
            }
            return snapshot
        case .failure(let error):
            lastScrollError = error
            effectiveScrollStyle = .normal
            presentationAdapter.reset()
            totalPages = pageCount(for: configuration, sections: sections)
            return normalSnapshot(for: sections)
        }
    }

    // English: Resolve a refresh position by stable row identity first, then by the previous logical page.
    // Español: Resuelve la posición de refresco primero por identidad estable y después por la página lógica anterior.
    // 中文：刷新时优先按稳定 Row ID 保留位置，找不到时再按之前的逻辑页兜底。
    private func preservedPage(for sections: [PTSection],
                               configuration: PTCollectionScrollConfiguration,
                               rowID: PTRowIdentifier?,
                               fallbackPage: Int?) -> Int? {
        let pageCount = pageCount(for: configuration, sections: sections)
        guard pageCount > 0 else { return nil }

        let rows = sections.flatMap { $0.rows ?? [] }
        if let rowID,
           let index = rows.firstIndex(where: { $0.diffId == rowID.rawValue }) {
            return min(index, pageCount - 1)
        }
        guard let fallbackPage else { return nil }
        return min(max(fallbackPage, 0), pageCount - 1)
    }

    // English: A zero/one-item infinite request keeps its intent but uses a finite presentation until looping is meaningful.
    // Español: Una solicitud infinita con cero o un elemento conserva su intención, pero usa una presentación finita hasta que el ciclo sea posible.
    // 中文：无限配置在 0/1 条数据时保留配置意图，但在循环具备意义前使用普通分页展示。
    private func effectiveStyle(for configuration: PTCollectionScrollConfiguration,
                               itemCount: Int) -> PTCollectionScrollStyle {
        guard configuration.style.isInfinite, itemCount < 2 else { return configuration.style }
        return configuration.style.isHorizontal ? .horizontalPaging : .verticalPaging
    }

    private func pageCount(for configuration: PTCollectionScrollConfiguration,
                           sections: [PTSection]) -> Int {
        guard configuration.style != .normal else { return 0 }
        if configuration.paging.snapMode == .item && !configuration.style.isInfinite {
            return sections.reduce(0) { $0 + ($1.rows?.count ?? 0) }
        }
        return sections.count == 1 ? sections.first?.rows?.count ?? 0 : 0
    }

    func normalSnapshot(for sections: [PTSection]) -> PTCollectionIDSnapshot {
        var snapshot = PTCollectionIDSnapshot()
        snapshot.appendSections(sections)
        for section in sections {
            if let rows = section.rows, !rows.isEmpty {
                snapshot.appendItems(rows, toSection: section)
            }
        }
        return snapshot
    }

    func presentationSnapshotFromModelStore() -> PTCollectionIDSnapshot {
        let sections = modelStore.resolvedSections(modelStore.sectionIdentifiers())
        return presentationAdapter.isActive
            ? presentationAdapter.snapshot(for: sections)
            : normalSnapshot(for: sections)
    }

    func logicalRowIdentifier(for identifier: PTRowIdentifier) -> PTRowIdentifier {
        presentationAdapter.logicalID(for: identifier)
    }

    func logicalIndexPath(for physicalIndexPath: IndexPath) -> IndexPath {
        guard presentationAdapter.isActive,
              let logicalIndex = presentationAdapter.logicalIndex(for: diffableDataSource.itemIdentifier(for: physicalIndexPath) ?? PTRowIdentifier("")) else {
            return physicalIndexPath
        }
        return IndexPath(item: logicalIndex, section: physicalIndexPath.section)
    }

    func applyInitialPageIfNeeded() {
        guard !didSetInitialPage,
              effectiveScrollStyle.isPaging || effectiveScrollStyle.isInfinite,
              totalPages > 0 else { return }
        let targetIndex = presentationAdapter.isActive
            ? presentationAdapter.initialPhysicalIndex
            : max(0, min(requestedScrollConfiguration.paging.initialPage, max(0, totalPages - 1)))
        if isItemSnap {
            guard let point = itemContentOffset(forPage: targetIndex) else { return }
            collectionView.setContentOffset(point, animated: false)
            didSetInitialPage = true
            updatePageGeometry(reason: .initial)
            return
        }
        guard let extent = pageExtent, extent > 0 else { return }
        let offset = extent * CGFloat(targetIndex)
        if effectiveScrollStyle.isHorizontal {
            collectionView.setContentOffset(CGPoint(x: offset - collectionView.adjustedContentInset.left,
                                                     y: collectionView.contentOffset.y), animated: false)
        } else {
            collectionView.setContentOffset(CGPoint(x: collectionView.contentOffset.x,
                                                     y: offset - collectionView.adjustedContentInset.top), animated: false)
        }
        didSetInitialPage = true
        updatePageGeometry(reason: .initial)
    }

    @discardableResult
    public func scrollToPage(index: Int, animated: Bool = true) -> Bool {
        scrollToPage(index: index, animated: animated, preferredDirection: nil)
    }

    @discardableResult
    private func scrollToPage(index: Int,
                              animated: Bool,
                              preferredDirection: Int?) -> Bool {
        guard totalPages > 0 else { return false }
        if !effectiveScrollStyle.isInfinite, !(0..<totalPages).contains(index) {
            lastScrollError = .invalidPageGeometry
            return false
        }
        guard let target = physicalPageIndex(for: index,
                                             preferredDirection: preferredDirection) else {
            lastScrollError = .invalidPageGeometry
            return false
        }
        if isItemSnap {
            guard let point = itemContentOffset(forPage: target) else {
                lastScrollError = .invalidPageGeometry
                return false
            }
            if !animated {
                collectionView.setContentOffset(point, animated: false)
                updatePageGeometry(reason: .programmatic)
            } else {
                collectionView.setContentOffset(point, animated: true)
            }
            return true
        }
        guard let extent = pageExtent, extent > 0 else {
            lastScrollError = .invalidPageGeometry
            return false
        }
        let offset = CGFloat(target) * extent
        let point = effectiveScrollStyle.isHorizontal
            ? CGPoint(x: offset - collectionView.adjustedContentInset.left, y: collectionView.contentOffset.y)
            : CGPoint(x: collectionView.contentOffset.x, y: offset - collectionView.adjustedContentInset.top)
        if !animated {
            collectionView.setContentOffset(point, animated: false)
            updatePageGeometry(reason: .programmatic)
        } else {
            collectionView.setContentOffset(point, animated: true)
        }
        return true
    }

    @discardableResult
    public func scrollToPage(at page: Int, animated: Bool = true) -> Bool {
        scrollToPage(index: page, animated: animated)
    }

    @discardableResult
    public func nextPage(animated: Bool = true) -> Bool {
        guard totalPages > 0 else { return false }
        let current = PTCollectionPagingMath.normalizedIndex(currentPage, count: totalPages) ?? 0
        if effectiveScrollStyle.isInfinite {
            return scrollToPage(index: PTCollectionPagingMath.normalizedIndex(
                PTCollectionPagingMath.adding(current, 1),
                count: totalPages) ?? 0,
                                animated: animated,
                                preferredDirection: 1)
        } else {
            return scrollToPage(index: min(PTCollectionPagingMath.adding(current, 1), totalPages - 1),
                                animated: animated,
                                preferredDirection: 1)
        }
    }

    @discardableResult
    public func previousPage(animated: Bool = true) -> Bool {
        guard totalPages > 0 else { return false }
        let current = PTCollectionPagingMath.normalizedIndex(currentPage, count: totalPages) ?? 0
        if effectiveScrollStyle.isInfinite {
            return scrollToPage(index: PTCollectionPagingMath.normalizedIndex(
                PTCollectionPagingMath.adding(current, -1),
                count: totalPages) ?? 0,
                                animated: animated,
                                preferredDirection: -1)
        } else {
            return scrollToPage(index: max(PTCollectionPagingMath.adding(current, -1), 0),
                                animated: animated,
                                preferredDirection: -1)
        }
    }

    // English: Apply a mutation to a copied configuration and report one atomic result.
    // Español: Aplica una mutación a una copia de la configuración y devuelve un único resultado atómico.
    // 中文：先修改配置副本，再以一次原子事务返回结果。
    @discardableResult
    public func updateScrollConfiguration(
        animated: Bool = false,
        _ mutate: @MainActor (inout PTCollectionScrollConfiguration) -> Void,
        completion: (@MainActor (Result<Void, PTCollectionScrollError>) -> Void)? = nil
    ) -> Result<Void, PTCollectionScrollError> {
        var configuration = viewConfig.scrollConfiguration
        mutate(&configuration)
        let result = updateScrollConfiguration(configuration, animated: animated)
        completion?(result)
        return result
    }

    @discardableResult
    public func setScrollStyle(
        _ style: PTCollectionScrollStyle,
        animated: Bool = false,
        completion: (@MainActor (Result<Void, PTCollectionScrollError>) -> Void)? = nil
    ) -> Result<Void, PTCollectionScrollError> {
        var configuration = viewConfig.scrollConfiguration
        configuration.style = style
        let result = updateScrollConfiguration(configuration, animated: animated)
        completion?(result)
        return result
    }

    func updatePageGeometry(reason: PTCollectionPageChangeReason) {
        guard effectiveScrollStyle.isPaging || effectiveScrollStyle.isInfinite,
              totalPages > 0 else { return }
        let rawOffset = effectiveScrollStyle.isHorizontal
            ? collectionView.contentOffset.x + collectionView.adjustedContentInset.left
            : collectionView.contentOffset.y + collectionView.adjustedContentInset.top
        guard rawOffset.isFinite else { return }
        let physicalIndex: Int
        let logicalPage: Int?
        let physicalIndexPath: IndexPath?
        if isItemSnap {
            guard let nearest = nearestItemPage(for: rawOffset) else { return }
            physicalIndex = nearest.physicalIndex
            logicalPage = nearest.logicalPage
            physicalIndexPath = nearest.indexPath
        } else {
            guard let extent = pageExtent,
                  extent.isFinite,
                  extent > 0 else { return }
            let physicalCount = presentationAdapter.isActive
                ? presentationAdapter.physicalRows.count
                : totalPages
            guard let roundedIndex = PTCollectionPagingMath.roundedIndex(offset: rawOffset,
                                                                           extent: extent),
                  let safePhysicalIndex = PTCollectionPagingMath.clampedIndex(roundedIndex,
                                                                                count: physicalCount) else {
                return
            }
            physicalIndex = safePhysicalIndex
            logicalPage = presentationAdapter.isActive
                ? presentationAdapter.logicalPage(for: physicalIndex)
                : min(physicalIndex, totalPages - 1)
            physicalIndexPath = nil
        }
        guard let logicalPage else { return }
        let changed = logicalPage != currentPage
        currentPage = logicalPage
        if let entry = pageEntry(for: logicalPage) {
            let sectionID = entry.sectionID
            let rowID = entry.rowID
            let displayedRowID: PTRowIdentifier
            if presentationAdapter.isActive {
                guard presentationAdapter.physicalRows.indices.contains(physicalIndex) else { return }
                displayedRowID = presentationAdapter.physicalRows[physicalIndex]
            } else {
                displayedRowID = rowID
            }
            let resolvedPhysicalIndexPath = physicalIndexPath
                ?? diffableDataSource.indexPath(for: displayedRowID)
            guard resolvedPhysicalIndexPath != nil else { return }
            let context = PTCollectionPageContext(page: logicalPage,
                                                   pageCount: totalPages,
                                                   sectionID: sectionID,
                                                   rowID: rowID,
                                                   logicalIndexPath: entry.indexPath,
                                                   reason: reason)
            currentPageContext = context
            if changed || reason == .initial || reason == .programmatic {
                onPageChanged?(context)
            }
        }

        if presentationAdapter.shouldRebind(physicalIndex: physicalIndex),
           presentationAdapter.requestRebind(around: logicalPage) {
            // English: Rebinding changes only the physical projection. Submit
            // its Diffable snapshot through the same serial owner as all other
            // collection mutations, so a user update cannot race this apply.
            // 中文：重绑定只改变物理投影；快照必须走同一个串行 owner，避免和用户更新竞争。
            updateCoordinator.enqueue(name: "infiniteProjectionRebind", kind: .structure) { [weak self] finish in
                guard let self else {
                    finish()
                    return
                }
                guard self.presentationAdapter.commitPendingRebind(configuration: self.requestedScrollConfiguration) else {
                    finish()
                    return
                }
                let sections = self.modelStore.resolvedSections(self.modelStore.sectionIdentifiers())
                let snapshot = self.presentationAdapter.snapshot(for: sections)
                // Physical slot identities stay bounded across a rebind; the
                // slot-to-logical mapping changed, so every slot must be
                // reconfigured even though Diffable sees the same IDs.
                let physicalIDs = Set(snapshot.itemIdentifiers)
                self.didSetInitialPage = false
                self.applySnapshot(
                    snapshot,
                    animatingDifferences: false,
                    intent: PTCollectionSnapshotApplyIntent(
                        reconfigurePhysicalRowIDs: physicalIDs
                    )
                ) { [weak self] in
                    guard let self else {
                        finish()
                        return
                    }
                    self.applyInitialPageIfNeeded()
                    self.presentationAdapter.finishRebind()
                    finish()
                }
            }
        }
    }

    var isItemSnap: Bool {
        viewConfig.scrollConfiguration.paging.snapMode == .item
            && !effectiveScrollStyle.isInfinite
    }

    private func pageEntry(for page: Int) -> (sectionID: PTSectionIdentifier,
                                               rowID: PTRowIdentifier,
                                               indexPath: IndexPath)? {
        guard let rowID = modelStore.rowIdentifier(atGlobalIndex: page),
              let location = modelStore.rowLocation(for: rowID),
              let sectionIndex = modelStore.sectionIndex(for: location.section) else { return nil }
        return (location.section,
                rowID,
                IndexPath(item: location.position, section: sectionIndex))
    }

    func itemContentOffset(forPage page: Int) -> CGPoint? {
        guard let entry = pageEntry(for: page),
              let attributes = collectionView.layoutAttributesForItem(at: entry.indexPath) else { return nil }
        let alignment = viewConfig.scrollConfiguration.paging.itemAlignment
        if effectiveScrollStyle.isHorizontal {
            let coordinate: CGFloat = alignment == .center
                ? attributes.center.x - collectionView.bounds.width / 2
                : attributes.frame.minX
            return CGPoint(x: coordinate - collectionView.adjustedContentInset.left,
                           y: collectionView.contentOffset.y)
        }
        let coordinate: CGFloat = alignment == .center
            ? attributes.center.y - collectionView.bounds.height / 2
            : attributes.frame.minY
        return CGPoint(x: collectionView.contentOffset.x,
                       y: coordinate - collectionView.adjustedContentInset.top)
    }

    func nearestItemPage(for rawOffset: CGFloat) -> (logicalPage: Int,
                                                     physicalIndex: Int,
                                                     indexPath: IndexPath)? {
        guard totalPages > 0 else { return nil }
        let horizontal = effectiveScrollStyle.isHorizontal
        let viewportExtent = horizontal ? collectionView.bounds.width : collectionView.bounds.height
        let safeViewportExtent = viewportExtent.isFinite && viewportExtent > 0 ? viewportExtent : 1
        let target = viewConfig.scrollConfiguration.paging.itemAlignment == .center
            ? rawOffset + safeViewportExtent / 2
            : rawOffset

        // Query the layout around the real target coordinate. The previous
        // implementation only inspected a fixed logical-page window, which
        // could miss the nearest 50pt item after a long fling. UIKit's layout
        // query is spatial and remains independent of the total row count.
        let queryExtent = max(safeViewportExtent * 2, 512)
        let queryRect: CGRect
        if horizontal {
            queryRect = CGRect(x: target - queryExtent / 2,
                               y: collectionView.bounds.minY,
                               width: queryExtent,
                               height: max(collectionView.bounds.height, 1))
        } else {
            queryRect = CGRect(x: collectionView.bounds.minX,
                               y: target - queryExtent / 2,
                               width: max(collectionView.bounds.width, 1),
                               height: queryExtent)
        }

        let spatialAttributes = collectionView.collectionViewLayout.layoutAttributesForElements(in: queryRect) ?? []
        var candidates: [(distance: CGFloat, page: Int, indexPath: IndexPath)] = []
        candidates.reserveCapacity(spatialAttributes.count)
        for attributes in spatialAttributes where attributes.representedElementCategory == .cell {
            guard let rowID = modelStore.rowIdentifier(at: attributes.indexPath),
                  let page = modelStore.globalIndex(for: rowID) else { continue }
            performanceDiagnostics.increment(.geometryAttributeQuery)
            let coordinate = viewConfig.scrollConfiguration.paging.itemAlignment == .center
                ? (horizontal ? attributes.center.x : attributes.center.y)
                : (horizontal ? attributes.frame.minX : attributes.frame.minY)
            candidates.append((abs(coordinate - target), page, attributes.indexPath))
        }

        // A layout may not have materialized a far target yet. In that case,
        // use a bounded fallback around the current/estimated page; it never
        // falls back to scanning the whole logical model.
        if candidates.isEmpty {
            let estimatedPage = pageExtent.flatMap {
                PTCollectionPagingMath.roundedIndex(offset: rawOffset, extent: $0)
            }
            var fallbackPages = Set<Int>([
                max(0, min(currentPage, totalPages - 1)),
                max(0, min(estimatedPage ?? currentPage, totalPages - 1))
            ])
            for seed in Array(fallbackPages) {
                let lower = max(0, seed - 8)
                let upper = min(totalPages - 1, seed + 8)
                fallbackPages.formUnion(lower...upper)
            }
            for page in fallbackPages {
                guard let entry = pageEntry(for: page),
                      let attributes = collectionView.layoutAttributesForItem(at: entry.indexPath) else { continue }
                performanceDiagnostics.increment(.geometryAttributeQuery)
                let coordinate = viewConfig.scrollConfiguration.paging.itemAlignment == .center
                    ? (horizontal ? attributes.center.x : attributes.center.y)
                    : (horizontal ? attributes.frame.minX : attributes.frame.minY)
                candidates.append((abs(coordinate - target), page, entry.indexPath))
            }
        }

        guard let nearest = candidates.min(by: { lhs, rhs in
            if lhs.distance == rhs.distance { return lhs.page < rhs.page }
            return lhs.distance < rhs.distance
        }) else { return nil }
        return (nearest.page, nearest.page, nearest.indexPath)
    }

    var pageExtent: CGFloat? {
        let value = effectiveScrollStyle.isHorizontal ? collectionView.bounds.width : collectionView.bounds.height
        return value.isFinite && value > 0 ? value : nil
    }

    private func physicalPageIndex(for logicalPage: Int,
                                   preferredDirection: Int? = nil) -> Int? {
        guard totalPages > 0 else { return nil }
        let normalized = effectiveScrollStyle.isInfinite
            ? PTCollectionPagingMath.normalizedIndex(logicalPage, count: totalPages)
            : PTCollectionPagingMath.clampedIndex(logicalPage, count: totalPages)
        guard let normalized else { return nil }
        if presentationAdapter.isActive {
            return presentationAdapter.physicalIndex(for: normalized,
                                                     preferredDirection: preferredDirection)
        }
        return normalized
    }
}
