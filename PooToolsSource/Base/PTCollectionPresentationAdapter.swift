//
//  PTCollectionPresentationAdapter.swift
//  PooTools
//
// English: Map logical rows to bounded physical identities for infinite presentation.
// Español: Mapea filas lógicas a identidades físicas acotadas para la presentación infinita.
// 中文：将逻辑 Row 映射为有界的物理身份，用于无限循环展示。
//

import Foundation

@MainActor
final class PTCollectionPresentationAdapter {
    private(set) var isActive = false
    private(set) var sectionID: PTSectionIdentifier?
    private(set) var logicalRows: [PTRowIdentifier] = []
    private(set) var physicalRows: [PTRowIdentifier] = []
    private(set) var logicalByPhysical: [PTRowIdentifier: PTRowIdentifier] = [:]
    private(set) var physicalByLogical: [PTRowIdentifier: [PTRowIdentifier]] = [:]
    private(set) var logicalIndexByPhysical: [PTRowIdentifier: Int] = [:]
    private(set) var physicalIndexByID: [PTRowIdentifier: Int] = [:]
    private(set) var initialPhysicalIndex = 0
    private(set) var currentLogicalPage = 0
    private(set) var currentPhysicalIndex = 0
    private(set) var isRebinding = false
    private(set) var projectionUsesThreeCopies = false
    private(set) var lastError: PTCollectionScrollError?
    private(set) var projectionGeneration: UInt64 = 0
    private var pendingRebindPage: Int?
    private var pendingRebindGeneration: UInt64?

    var logicalPageCount: Int { logicalRows.count }

    func reset() {
        projectionGeneration &+= 1
        if projectionGeneration == 0 { projectionGeneration = 1 }
        isActive = false
        sectionID = nil
        logicalRows = []
        physicalRows = []
        logicalByPhysical = [:]
        physicalByLogical = [:]
        logicalIndexByPhysical = [:]
        physicalIndexByID = [:]
        initialPhysicalIndex = 0
        currentLogicalPage = 0
        currentPhysicalIndex = 0
        isRebinding = false
        projectionUsesThreeCopies = false
        lastError = nil
        pendingRebindPage = nil
        pendingRebindGeneration = nil
    }

    func configure(sections: [PTSection],
                   configuration: PTCollectionScrollConfiguration) -> Result<PTCollectionIDSnapshot, PTCollectionScrollError> {
        reset()
        guard configuration.style.isInfinite else {
            return .success(snapshot(for: sections))
        }

        guard sections.count == 1 else {
            let error = PTCollectionScrollError.invalidConfiguration("无限循环只支持一个 Section")
            lastError = error
            return .failure(error)
        }
        guard let section = sections.first,
              let rows = section.rows,
              !rows.isEmpty else {
            return .success(snapshot(for: sections))
        }
        guard rows.count >= 2 else {
            // English: A single item has no meaningful loop and remains a normal one-item presentation.
            // Español: Un solo elemento no tiene un ciclo significativo y conserva una presentación normal.
            // 中文：单个元素没有实际循环意义，保持普通单元素展示。
            return .success(snapshot(for: sections))
        }

        var seen = Set<String>()
        for row in rows {
            guard !row.diffId.isEmpty, seen.insert(row.diffId).inserted else {
                let error = PTCollectionScrollError.legacyProviderNotLoopSafe
                lastError = error
                return .failure(error)
            }
        }

        sectionID = PTSectionIdentifier(section.identifier)
        logicalRows = rows.map { PTRowIdentifier($0.diffId) }
        isActive = true
        currentLogicalPage = min(configuration.paging.initialPage, max(0, logicalRows.count - 1))
        let projectedCount = logicalRows.count.multipliedReportingOverflow(by: 3)
        projectionUsesThreeCopies = !projectedCount.overflow && projectedCount.partialValue <= configuration.infinite.maxProjectedItems
        buildProjection(around: currentLogicalPage,
                        configuration: configuration)
        return .success(snapshot(for: sections))
    }

    func snapshot(for sections: [PTSection]) -> PTCollectionIDSnapshot {
        var snapshot = PTCollectionIDSnapshot()
        guard isActive,
              let sectionID,
              let _ = sections.first(where: { $0.identifier == sectionID.rawValue }) else {
            snapshot.appendSections(sections)
            for section in sections {
                if let rows = section.rows, !rows.isEmpty {
                    snapshot.appendItems(rows, toSection: section)
                }
            }
            return snapshot
        }
        snapshot.appendSections([sectionID])
        if !physicalRows.isEmpty {
            snapshot.appendItems(physicalRows, toSection: sectionID)
        }
        return snapshot
    }

    func logicalID(for physicalID: PTRowIdentifier) -> PTRowIdentifier {
        logicalByPhysical[physicalID] ?? physicalID
    }

    func physicalIDs(for logicalID: PTRowIdentifier) -> [PTRowIdentifier] {
        physicalByLogical[logicalID] ?? (isActive ? [] : [logicalID])
    }

    func logicalIndex(for physicalID: PTRowIdentifier) -> Int? {
        logicalIndexByPhysical[physicalID]
    }

    func physicalID(for logicalPage: Int) -> PTRowIdentifier? {
        guard !logicalRows.isEmpty else { return nil }
        let page = ((logicalPage % logicalRows.count) + logicalRows.count) % logicalRows.count
        return physicalByLogical[logicalRows[page]]?.first
    }

    func physicalIndex(for logicalPage: Int,
                       preferredDirection: Int? = nil) -> Int? {
        guard !logicalRows.isEmpty else { return nil }
        let page = ((logicalPage % logicalRows.count) + logicalRows.count) % logicalRows.count
        let candidates = (physicalByLogical[logicalRows[page]] ?? [])
            .compactMap { physicalIndexByID[$0] }
        guard !candidates.isEmpty else { return nil }

        if currentPhysicalIndex < physicalRows.count,
           logicalIndexByPhysical[physicalRows[currentPhysicalIndex]] == page {
            return currentPhysicalIndex
        }

        let forwardDistance = (page - currentLogicalPage + logicalRows.count) % logicalRows.count
        let backwardDistance = (currentLogicalPage - page + logicalRows.count) % logicalRows.count
        let prefersForward = preferredDirection.map { $0 > 0 }
            ?? (forwardDistance <= backwardDistance)
        let directionalCandidates = candidates.filter {
            prefersForward ? $0 > currentPhysicalIndex : $0 < currentPhysicalIndex
        }
        if prefersForward, let candidate = directionalCandidates.min() {
            return candidate
        }
        if !prefersForward, let candidate = directionalCandidates.max() {
            return candidate
        }

        return candidates.min {
            abs($0 - currentPhysicalIndex) < abs($1 - currentPhysicalIndex)
        }
    }

    func logicalPage(for physicalIndex: Int) -> Int? {
        guard physicalRows.indices.contains(physicalIndex),
              let page = logicalIndexByPhysical[physicalRows[physicalIndex]] else { return nil }
        currentPhysicalIndex = physicalIndex
        currentLogicalPage = page
        return page
    }

    func shouldRebind(physicalIndex: Int) -> Bool {
        guard isActive, !isRebinding, !physicalRows.isEmpty else { return false }
        return physicalIndex <= 1 || physicalIndex >= physicalRows.count - 2
    }

    func rebind(around logicalPage: Int,
                configuration: PTCollectionScrollConfiguration) -> Bool {
        guard isActive, !isRebinding, !logicalRows.isEmpty else { return false }
        let page = ((logicalPage % logicalRows.count) + logicalRows.count) % logicalRows.count
        isRebinding = true
        buildProjection(around: page, configuration: configuration)
        return true
    }

    /// Admit a rebind intent without changing the physical-to-logical mapping.
    /// The mapping is committed only by `commitPendingRebind` inside the
    /// collection update queue, so UIKit never observes a half-applied slot
    /// projection.
    func requestRebind(around logicalPage: Int) -> Bool {
        guard isActive, !isRebinding, !logicalRows.isEmpty else { return false }
        let page = ((logicalPage % logicalRows.count) + logicalRows.count) % logicalRows.count
        isRebinding = true
        pendingRebindPage = page
        pendingRebindGeneration = projectionGeneration
        return true
    }

    func commitPendingRebind(configuration: PTCollectionScrollConfiguration) -> Bool {
        guard let page = pendingRebindPage,
              pendingRebindGeneration == projectionGeneration,
              isActive,
              !logicalRows.isEmpty else {
            cancelPendingRebind()
            return false
        }
        buildProjection(around: page, configuration: configuration)
        pendingRebindPage = nil
        pendingRebindGeneration = nil
        return true
    }

    func cancelPendingRebind() {
        pendingRebindPage = nil
        pendingRebindGeneration = nil
        isRebinding = false
    }

    func finishRebind() {
        pendingRebindPage = nil
        pendingRebindGeneration = nil
        isRebinding = false
    }

    private func buildProjection(around logicalPage: Int,
                                 configuration: PTCollectionScrollConfiguration) {
        physicalRows.removeAll(keepingCapacity: true)
        logicalByPhysical.removeAll(keepingCapacity: true)
        physicalByLogical.removeAll(keepingCapacity: true)
        logicalIndexByPhysical.removeAll(keepingCapacity: true)
        physicalIndexByID.removeAll(keepingCapacity: true)

        let count = projectionUsesThreeCopies ? logicalRows.count * 3 : 7
        let start = projectionUsesThreeCopies
            ? logicalRows.count + logicalPage
            : logicalPage - 3
        for offset in 0..<count {
            let logicalIndex = ((start + offset) % logicalRows.count + logicalRows.count) % logicalRows.count
            let logicalID = logicalRows[logicalIndex]
            // English: Physical identity is a bounded slot, not a rebind
            // generation. Rebinding now updates the logical mapping without
            // replacing every visible Diffable item.
            // 中文：物理身份只代表有界 Slot，不携带重绑定代数；重绑定只更新映射，不替换全部 Diffable Item。
            var physicalRawValue = "__ptools.infinite.slot.\(offset)"
            while logicalRows.contains(PTRowIdentifier(physicalRawValue)) {
                physicalRawValue.append(".")
            }
            let physicalID = PTRowIdentifier(physicalRawValue)
            physicalRows.append(physicalID)
            logicalByPhysical[physicalID] = logicalID
            physicalByLogical[logicalID, default: []].append(physicalID)
            logicalIndexByPhysical[physicalID] = logicalIndex
            physicalIndexByID[physicalID] = offset
        }
        initialPhysicalIndex = projectionUsesThreeCopies ? logicalRows.count + logicalPage : 3
        currentLogicalPage = logicalPage
        currentPhysicalIndex = initialPhysicalIndex
        projectionGeneration &+= 1
        if projectionGeneration == 0 { projectionGeneration = 1 }
    }
}

