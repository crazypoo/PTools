//
//  PTCollectionModelStore.swift
//  PooTools
//
//  English: Keep mutable collection content separate from the identity-only Diffable snapshot.
//  Español: Mantiene el contenido mutable separado del snapshot Diffable basado solo en identidad.
//  中文：将可变列表内容与纯身份 Diffable 快照分离。
//

import Foundation

/// Immutable, payload-free row metadata captured at a collection commit.
/// It deliberately does not retain the caller's data model.
struct PTCollectionRowReceipt: Sendable, Equatable {
    let contentRevision: UInt64
    let diffHash: Int
    let reuseID: String
}
/// Immutable metadata for one committed logical collection state.
struct PTCollectionModelReceipt: Sendable, Equatable {
    let revision: UInt64
    let sectionIdentifiers: [PTSectionIdentifier]
    let rowIdentifiers: [PTRowIdentifier]
    let rowMetadata: [PTRowIdentifier: PTCollectionRowReceipt]
    let sectionLayoutVersions: [PTSectionIdentifier: Int]
}

// English: The MainActor store is the single mutable content source for PTCollectionView.
// Español: El store de MainActor es la única fuente mutable de contenido de PTCollectionView.
// 中文：MainActor ModelStore 是 PTCollectionView 唯一的可变内容源。
@MainActor
final class PTCollectionModelStore {
    private struct RowLocation {
        let section: PTSectionIdentifier
        let position: Int
    }

    private var sectionOrder: [PTSectionIdentifier] = []
    private var sectionPositions: [PTSectionIdentifier: Int] = [:]
    private var sections: [PTSectionIdentifier: PTSection] = [:]
    private var rowOrder: [PTSectionIdentifier: [PTRowIdentifier]] = [:]
    private var rows: [PTRowIdentifier: PTRows] = [:]
    private var rowLocations: [PTRowIdentifier: RowLocation] = [:]
    // English: Keep a flat logical-page index so paging and callbacks never
    // rescan every section to translate a page into a stable row.
    // 中文：维护扁平逻辑页索引，让分页和回调无需重新遍历所有 Section。
    private var rowGlobalPositions: [PTRowIdentifier: Int] = [:]
    private var rowIdentifiersByGlobalPosition: [PTRowIdentifier] = []
    private var rowRevisions: [PTRowIdentifier: UInt64] = [:]
    private var sectionRevisions: [PTSectionIdentifier: UInt64] = [:]
    private(set) var revision: UInt64 = 0

    func replace(_ models: [PTSection]) {
        bumpRevision()
        sectionOrder.removeAll(keepingCapacity: true)
        sectionPositions.removeAll(keepingCapacity: true)
        sections.removeAll(keepingCapacity: true)
        rowOrder.removeAll(keepingCapacity: true)
        rows.removeAll(keepingCapacity: true)
        rowLocations.removeAll(keepingCapacity: true)
        rowGlobalPositions.removeAll(keepingCapacity: true)
        rowIdentifiersByGlobalPosition.removeAll(keepingCapacity: true)
        rowRevisions.removeAll(keepingCapacity: true)
        sectionRevisions.removeAll(keepingCapacity: true)

        for section in models {
            let sectionID = PTSectionIdentifier(section.identifier)
            guard !sectionID.rawValue.isEmpty, sections[sectionID] == nil else { continue }
            sectionOrder.append(sectionID)
            sections[sectionID] = section
            sectionRevisions[sectionID] = revision

            var identifiers: [PTRowIdentifier] = []
            var acceptedRows: [PTRows] = []
            for row in section.rows ?? [] {
                let rowID = PTRowIdentifier(row.diffId)
                guard !rowID.rawValue.isEmpty, rows[rowID] == nil else { continue }
                rows[rowID] = row
                rowLocations[rowID] = RowLocation(section: sectionID, position: identifiers.count)
                rowRevisions[rowID] = revision
                identifiers.append(rowID)
                acceptedRows.append(row)
            }
            rowOrder[sectionID] = identifiers
            section.rows = acceptedRows
        }
        rebuildSectionPositions()
    }

    // English: Replace mutable row values while preserving section order and stable identities.
    // Español: Reemplaza los valores mutables de las filas y conserva el orden de las secciones y sus identidades estables.
    // 中文：更新可变 Row 内容，同时保留 Section 顺序和稳定身份。
    func update(rows updatedRows: [PTRows]) {
        guard !updatedRows.isEmpty else { return }
        bumpRevision()
        for row in updatedRows {
            let rowID = PTRowIdentifier(row.diffId)
            guard let location = rowLocations[rowID] else { continue }
            rows[rowID] = row
            rowRevisions[rowID] = revision
            replaceRowInSection(row, rowID: rowID, location: location)
        }
    }

    func update(row: PTRows) {
        update(rows: [row])
    }

    func update(section: PTSection) {
        let sectionID = PTSectionIdentifier(section.identifier)
        guard !sectionID.rawValue.isEmpty else { return }
        bumpRevision()

        if sections[sectionID] == nil {
            sectionOrder.append(sectionID)
        } else {
            removeRowsOwnedBySection(sectionID)
        }
        sections[sectionID] = section
        sectionRevisions[sectionID] = revision
        installRows(section.rows ?? [], in: sectionID)
        rebuildSectionPositions()
    }

    func updateItemContent(at indexPath: IndexPath, using row: PTRows) {
        guard let expectedID = rowIdentifier(at: indexPath),
              expectedID == PTRowIdentifier(row.diffId) else { return }
        update(row: row)
    }

    func insert(rows insertedRows: [PTRows], in sectionID: PTSectionIdentifier, at index: Int?) {
        guard sections[sectionID] != nil, !insertedRows.isEmpty else { return }
        let uniqueRows = insertedRows.filter { row in
            let rowID = PTRowIdentifier(row.diffId)
            return !rowID.rawValue.isEmpty && rows[rowID] == nil
        }
        guard !uniqueRows.isEmpty else { return }
        bumpRevision()

        let newIDs = uniqueRows.map { PTRowIdentifier($0.diffId) }
        var current = rowOrder[sectionID] ?? []
        let insertionIndex = min(max(index ?? current.count, 0), current.count)
        current.insert(contentsOf: newIDs, at: insertionIndex)
        rowOrder[sectionID] = current
        for row in uniqueRows {
            let rowID = PTRowIdentifier(row.diffId)
            rows[rowID] = row
            rowRevisions[rowID] = revision
        }
        rebuildRowsAndLocations(for: sectionID)
        rebuildSectionPositions()
    }

    func insert(sections insertedSections: [PTSection], at index: Int?) {
        guard !insertedSections.isEmpty else { return }
        let insertionIndex = min(max(index ?? sectionOrder.count, 0), sectionOrder.count)
        var offset = 0
        for section in insertedSections {
            let sectionID = PTSectionIdentifier(section.identifier)
            guard !sectionID.rawValue.isEmpty, sections[sectionID] == nil else { continue }
            update(section: section)
            guard let appendedIndex = sectionOrder.firstIndex(of: sectionID) else { continue }
            sectionOrder.remove(at: appendedIndex)
            sectionOrder.insert(sectionID, at: min(insertionIndex + offset, sectionOrder.count))
            offset += 1
        }
        rebuildSectionPositions()
    }

    func remove(rows removedRows: [PTRowIdentifier], from sectionID: PTSectionIdentifier) {
        guard let current = rowOrder[sectionID], !removedRows.isEmpty else { return }
        let removed = Set(removedRows)
        let actual = current.filter(removed.contains)
        guard !actual.isEmpty else { return }
        bumpRevision()
        rowOrder[sectionID] = current.filter { !removed.contains($0) }
        for rowID in actual {
            rows.removeValue(forKey: rowID)
            rowLocations.removeValue(forKey: rowID)
            rowRevisions.removeValue(forKey: rowID)
        }
        rebuildRowsAndLocations(for: sectionID)
        rebuildSectionPositions()
    }

    func remove(sections removedSections: [PTSectionIdentifier]) {
        let removed = Set(removedSections)
        guard !removed.isEmpty else { return }
        let actual = sectionOrder.filter(removed.contains)
        guard !actual.isEmpty else { return }
        bumpRevision()
        sectionOrder.removeAll { removed.contains($0) }
        for sectionID in actual {
            removeRowsOwnedBySection(sectionID)
            rowOrder.removeValue(forKey: sectionID)
            sections.removeValue(forKey: sectionID)
            sectionRevisions.removeValue(forKey: sectionID)
        }
        rebuildSectionPositions()
    }

    func move(row rowID: PTRowIdentifier,
              from sourceSectionID: PTSectionIdentifier,
              to destinationSectionID: PTSectionIdentifier,
              at destinationIndex: Int) {
        guard var sourceRows = rowOrder[sourceSectionID],
              let sourceIndex = sourceRows.firstIndex(of: rowID),
              sections[destinationSectionID] != nil else { return }
        bumpRevision()
        sourceRows.remove(at: sourceIndex)
        rowOrder[sourceSectionID] = sourceRows
        var destinationRows = rowOrder[destinationSectionID] ?? []
        let index = min(max(destinationIndex, 0), destinationRows.count)
        destinationRows.insert(rowID, at: index)
        rowOrder[destinationSectionID] = destinationRows
        rebuildRowsAndLocations(for: sourceSectionID)
        if sourceSectionID != destinationSectionID {
            rebuildRowsAndLocations(for: destinationSectionID)
        }
        sections[sourceSectionID]?.layoutVersion += 1
        if sourceSectionID != destinationSectionID {
            sections[destinationSectionID]?.layoutVersion += 1
        }
        rebuildSectionPositions()
    }

    func synchronize(with snapshot: PTCollectionIDSnapshot) {
        bumpRevision()
        let snapshotSections = snapshot.sectionIdentifiers
        let liveSections = Set(snapshotSections)
        sectionOrder = snapshotSections
        sections = sections.filter { liveSections.contains($0.key) }
        rowOrder = rowOrder.filter { liveSections.contains($0.key) }
        let liveRows = Set(snapshot.itemIdentifiers)
        rows = rows.filter { liveRows.contains($0.key) }
        rowLocations.removeAll(keepingCapacity: true)
        for sectionID in snapshotSections {
            rowOrder[sectionID] = snapshot.itemIdentifiers(inSection: sectionID)
            rebuildRowsAndLocations(for: sectionID)
        }
        rowRevisions = rowRevisions.filter { liveRows.contains($0.key) }
        sectionRevisions = sectionRevisions.filter { liveSections.contains($0.key) }
        rebuildSectionPositions()
    }

    func sectionIdentifiers() -> [PTSectionIdentifier] { sectionOrder }

    func rowIdentifiers(in sectionID: PTSectionIdentifier) -> [PTRowIdentifier] {
        rowOrder[sectionID] ?? []
    }

    func sectionIndex(for identifier: PTSectionIdentifier) -> Int? {
        sectionPositions[identifier]
    }

    func rowLocation(for identifier: PTRowIdentifier) -> (section: PTSectionIdentifier, position: Int)? {
        guard let location = rowLocations[identifier] else { return nil }
        return (location.section, location.position)
    }

    func contentRevision(for identifier: PTRowIdentifier) -> UInt64 {
        rowRevisions[identifier] ?? 0
    }

    func globalRowCount() -> Int {
        rowIdentifiersByGlobalPosition.count
    }

    func globalIndex(for identifier: PTRowIdentifier) -> Int? {
        rowGlobalPositions[identifier]
    }

    func rowIdentifier(atGlobalIndex index: Int) -> PTRowIdentifier? {
        guard rowIdentifiersByGlobalPosition.indices.contains(index) else { return nil }
        return rowIdentifiersByGlobalPosition[index]
    }

    func indexPath(for identifier: PTRowIdentifier) -> IndexPath? {
        guard let location = rowLocations[identifier],
              let section = sectionPositions[location.section] else { return nil }
        return IndexPath(item: location.position, section: section)
    }

    func rowIdentifier(at indexPath: IndexPath) -> PTRowIdentifier? {
        guard sectionOrder.indices.contains(indexPath.section) else { return nil }
        let sectionID = sectionOrder[indexPath.section]
        guard let identifiers = rowOrder[sectionID], identifiers.indices.contains(indexPath.item) else { return nil }
        return identifiers[indexPath.item]
    }

    func section(for identifier: String) -> PTSection? { section(for: PTSectionIdentifier(identifier)) }

    func section(for identifier: PTSectionIdentifier) -> PTSection? { sections[identifier] }

    func row(for identifier: String) -> PTRows? { row(for: PTRowIdentifier(identifier)) }

    func row(for identifier: PTRowIdentifier) -> PTRows? { rows[identifier] }

    func resolvedSection(_ section: PTSection) -> PTSection {
        resolvedSection(PTSectionIdentifier(section.identifier)) ?? section
    }

    func resolvedSection(_ identifier: PTSectionIdentifier) -> PTSection? { section(for: identifier) }

    func resolvedRow(_ row: PTRows) -> PTRows {
        resolvedRow(PTRowIdentifier(row.diffId)) ?? row
    }

    func resolvedRow(_ identifier: PTRowIdentifier) -> PTRows? { rows[identifier] }

    func resolvedSections(_ snapshotSections: [PTSectionIdentifier]) -> [PTSection] {
        snapshotSections.compactMap(resolvedSection)
    }

    func resolvedRows(_ snapshotRows: [PTRowIdentifier]) -> [PTRows] {
        snapshotRows.compactMap(resolvedRow)
    }

    func makeReceipt() -> PTCollectionModelReceipt {
        var metadata: [PTRowIdentifier: PTCollectionRowReceipt] = [:]
        metadata.reserveCapacity(rows.count)
        for rowID in rowOrder.flatMap(\.value) {
            guard let row = rows[rowID] else { continue }
            metadata[rowID] = PTCollectionRowReceipt(contentRevision: rowRevisions[rowID] ?? 0,
                                                     diffHash: row.diffHash,
                                                     reuseID: row.reuseID)
        }
        let layoutVersions = Dictionary<PTSectionIdentifier, Int>(uniqueKeysWithValues: sectionOrder.compactMap { sectionID in
            guard let section = sections[sectionID] else { return nil }
            return (sectionID, section.layoutVersion)
        })
        return PTCollectionModelReceipt(revision: revision,
                                        sectionIdentifiers: sectionOrder,
                                        rowIdentifiers: rowOrder.flatMap(\.value),
                                        rowMetadata: metadata,
                                        sectionLayoutVersions: layoutVersions)
    }

    private func bumpRevision() {
        revision &+= 1
        if revision == 0 { revision = 1 }
    }

    private func installRows(_ values: [PTRows], in sectionID: PTSectionIdentifier) {
        var identifiers: [PTRowIdentifier] = []
        var accepted: [PTRows] = []
        for row in values {
            let rowID = PTRowIdentifier(row.diffId)
            guard !rowID.rawValue.isEmpty, rows[rowID] == nil else { continue }
            rows[rowID] = row
            rowRevisions[rowID] = revision
            identifiers.append(rowID)
            accepted.append(row)
        }
        rowOrder[sectionID] = identifiers
        sections[sectionID]?.rows = accepted
        rebuildRowsAndLocations(for: sectionID)
    }

    private func removeRowsOwnedBySection(_ sectionID: PTSectionIdentifier) {
        for rowID in rowOrder[sectionID] ?? [] {
            rows.removeValue(forKey: rowID)
            rowLocations.removeValue(forKey: rowID)
            rowRevisions.removeValue(forKey: rowID)
        }
        rowOrder[sectionID] = []
    }

    private func replaceRowInSection(_ row: PTRows,
                                     rowID: PTRowIdentifier,
                                     location: RowLocation) {
        guard let section = sections[location.section],
              var values = section.rows,
              values.indices.contains(location.position),
              PTRowIdentifier(values[location.position].diffId) == rowID else {
            rebuildRowsAndLocations(for: location.section)
            return
        }
        values[location.position] = row
        section.rows = values
    }

    private func rebuildRowsAndLocations(for sectionID: PTSectionIdentifier) {
        let identifiers = rowOrder[sectionID] ?? []
        var values: [PTRows] = []
        values.reserveCapacity(identifiers.count)
        for (position, rowID) in identifiers.enumerated() {
            guard let row = rows[rowID] else { continue }
            rowLocations[rowID] = RowLocation(section: sectionID, position: position)
            values.append(row)
        }
        sections[sectionID]?.rows = values
    }

    private func rebuildSectionPositions() {
        sectionPositions.removeAll(keepingCapacity: true)
        rowGlobalPositions.removeAll(keepingCapacity: true)
        rowIdentifiersByGlobalPosition.removeAll(keepingCapacity: true)
        for (index, sectionID) in sectionOrder.enumerated() {
            sectionPositions[sectionID] = index
            for rowID in rowOrder[sectionID] ?? [] {
                rowGlobalPositions[rowID] = rowIdentifiersByGlobalPosition.count
                rowIdentifiersByGlobalPosition.append(rowID)
            }
        }
    }
}
