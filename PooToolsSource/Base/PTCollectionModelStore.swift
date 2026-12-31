//
//  PTCollectionModelStore.swift
//  PooTools
//
//  English: Keep mutable collection content separate from the identity-only Diffable snapshot.
//  Español: Mantiene el contenido mutable separado del snapshot Diffable basado solo en identidad.
//  中文：将可变列表内容与纯身份 Diffable 快照分离。
//

import Foundation
import UIKit

/// Immutable, payload-free row metadata captured at a collection commit.
/// It deliberately does not retain the caller's data model.
struct PTCollectionRowReceipt: Sendable, Equatable {
    let contentRevision: UInt64
    let diffHash: Int
    let reuseID: String
    let cellClassSignature: String
    let nibName: String
}

/// Immutable geometry and supplementary metadata for one committed section.
/// Keeping this separate from the mutable PTSection prevents a receipt from
/// retaining any business object while still making no-op and reuse decisions
/// deterministic.
struct PTCollectionSectionReceipt: Sendable, Equatable {
    let layoutVersion: Int
    let headerTitle: String?
    let headerID: String?
    let footerID: String?
    let headerReuseID: String?
    let footerReuseID: String?
    let headerClassSignature: String?
    let footerClassSignature: String?
    let headerHeight: Double?
    let footerHeight: Double?
    let rowIdentifiers: [PTRowIdentifier]
    let layoutConfigurationSignature: String?
    let decorationSignature: String
    let hasUnknownMutableSupplementaryPayload: Bool
}

/// Immutable metadata for one committed logical collection state.
struct PTCollectionModelReceipt: Sendable, Equatable {
    let revision: UInt64
    let sectionIdentifiers: [PTSectionIdentifier]
    let rowIdentifiers: [PTRowIdentifier]
    let rowMetadata: [PTRowIdentifier: PTCollectionRowReceipt]
    let sectionLayoutVersions: [PTSectionIdentifier: Int]
    let sectionMetadata: [PTSectionIdentifier: PTCollectionSectionReceipt]

    /// A receipt is trusted for changed-only no-op decisions only when every
    /// logical section and row has a corresponding immutable metadata entry.
    /// A partial receipt must fall back to a conservative refresh.
    var isComplete: Bool {
        rowMetadata.count == rowIdentifiers.count
            && sectionMetadata.count == sectionIdentifiers.count
            && sectionMetadata.values.allSatisfy { !$0.hasUnknownMutableSupplementaryPayload }
    }

    /// Compare a prospective model against the committed logical state. The
    /// revision is deliberately ignored: a caller may rebuild equivalent model
    /// instances without forcing a Diffable transaction.
    @MainActor
    func matches(_ models: [PTSection]) -> Bool {
        guard isComplete else { return false }
        let nextSectionIDs = models.map { PTSectionIdentifier($0.identifier) }
        guard nextSectionIDs == sectionIdentifiers else { return false }

        let nextRowIDs = models.flatMap { ($0.rows ?? []).map { PTRowIdentifier($0.diffId) } }
        guard nextRowIDs == rowIdentifiers else { return false }

        for section in models {
            let sectionID = PTSectionIdentifier(section.identifier)
            guard let previous = sectionMetadata[sectionID] else { return false }
            let next = PTCollectionModelReceipt.sectionReceipt(for: section)
            guard previous == next else { return false }
            guard !next.hasUnknownMutableSupplementaryPayload else { return false }

            for row in section.rows ?? [] {
                let rowID = PTRowIdentifier(row.diffId)
                guard let previousRow = rowMetadata[rowID] else { return false }
                guard previousRow.diffHash == row.diffHash,
                      previousRow.reuseID == row.reuseID,
                      previousRow.cellClassSignature == PTCollectionModelReceipt.cellClassSignature(for: row),
                      previousRow.nibName == row.nibName else {
                    return false
                }
            }
        }
        return true
    }

    @MainActor
    static func cellClassSignature(for row: PTRows) -> String {
        guard let cellClass = row.cellClass else { return "" }
        return String(reflecting: cellClass)
    }

    @MainActor
    static func sectionReceipt(for section: PTSection) -> PTCollectionSectionReceipt {
        PTCollectionSectionReceipt(
            layoutVersion: section.layoutVersion,
            headerTitle: section.headerTitle,
            headerID: section.headerID,
            footerID: section.footerID,
            headerReuseID: section.headerReuseID,
            footerReuseID: section.footerReuseID,
            headerClassSignature: section.headerClass.map { String(reflecting: $0) },
            footerClassSignature: section.footerClass.map { String(reflecting: $0) },
            headerHeight: section.headerHeight.map(Double.init),
            footerHeight: section.footerHeight.map(Double.init),
            rowIdentifiers: (section.rows ?? []).map { PTRowIdentifier($0.diffId) },
            layoutConfigurationSignature: layoutConfigurationSignature(for: section.layoutConfiguration),
            decorationSignature: decorationSignature(for: section),
            hasUnknownMutableSupplementaryPayload: section.headerDataModel != nil || section.footerDataModel != nil
        )
    }

    @MainActor
    private static func layoutConfigurationSignature(for configuration: PTSectionLayoutConfiguration?) -> String? {
        guard let configuration else { return nil }
        let itemHeight: String
        switch configuration.itemHeight {
        case .fixed(let value): itemHeight = "fixed:\(value)"
        case .estimated(let value): itemHeight = "estimated:\(value)"
        case nil: itemHeight = "nil"
        }
        return [
            String(describing: configuration.contentInsets),
            String(describing: configuration.interGroupSpacing),
            String(describing: configuration.topSpacing),
            String(describing: configuration.bottomSpacing),
            String(describing: configuration.headerSpacing),
            String(describing: configuration.footerSpacing),
            itemHeight
        ].joined(separator: "|")
    }

    @MainActor
    private static func decorationSignature(for section: PTSection) -> String {
        let color = section.decorationBackgroundColor.map { colorSignature($0) } ?? "nil"
        let image = section.decorationBackgroundImage.map { String(ObjectIdentifier($0).hashValue) } ?? "nil"
        let cornerRadius = String(describing: Double(section.decorationCornerRadius))
        let shadowOpacity = String(describing: Double(section.decorationShadowOpacity))
        return [color, cornerRadius, image, shadowOpacity].joined(separator: "|")
    }

    @MainActor
    private static func colorSignature(_ color: UIColor) -> String {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        if color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) {
            return [red, green, blue, alpha].map(String.init).joined(separator: ",")
        }
        return String(reflecting: color)
    }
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

    @discardableResult
    func replace(_ models: [PTSection]) -> Bool {
        guard validate(models) else { return false }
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
        return true
    }

    // English: Replace mutable row values while preserving section order and stable identities.
    // Español: Reemplaza los valores mutables de las filas y conserva el orden de las secciones y sus identidades estables.
    // 中文：更新可变 Row 内容，同时保留 Section 顺序和稳定身份。
    @discardableResult
    func update(rows updatedRows: [PTRows]) -> Bool {
        guard !updatedRows.isEmpty else { return false }

        // Group by section first. This keeps each section's value-type payload
        // copied at most once instead of once per row in a batch update.
        var updatesBySection: [PTSectionIdentifier: [(position: Int, rowID: PTRowIdentifier, row: PTRows)]] = [:]
        var incomingIDs = Set<PTRowIdentifier>()
        for row in updatedRows {
            let rowID = PTRowIdentifier(row.diffId)
            guard incomingIDs.insert(rowID).inserted,
                  let location = rowLocations[rowID] else { return false }
            updatesBySection[location.section, default: []].append((location.position, rowID, row))
        }
        guard !updatesBySection.isEmpty else { return false }

        bumpRevision()
        for (sectionID, updates) in updatesBySection {
            guard let section = sections[sectionID], var values = section.rows else { continue }
            for update in updates where values.indices.contains(update.position) {
                guard PTRowIdentifier(values[update.position].diffId) == update.rowID else { continue }
                values[update.position] = update.row
                rows[update.rowID] = update.row
                rowRevisions[update.rowID] = revision
            }
            section.rows = values
        }
        return true
    }

    @discardableResult
    func update(row: PTRows) -> Bool {
        update(rows: [row])
    }

    @discardableResult
    func update(section: PTSection) -> Bool {
        let sectionID = PTSectionIdentifier(section.identifier)
        let incomingRows = section.rows ?? []
        guard !sectionID.rawValue.isEmpty,
              validateRows(incomingRows, allowingExistingRowsOwnedBy: sectionID) else { return false }
        bumpRevision()

        if sections[sectionID] == nil {
            sectionOrder.append(sectionID)
        } else {
            removeRowsOwnedBySection(sectionID)
        }
        sections[sectionID] = section
        sectionRevisions[sectionID] = revision
        installRows(incomingRows, in: sectionID)
        rebuildSectionPositions()
        return true
    }

    func updateItemContent(at indexPath: IndexPath, using row: PTRows) {
        guard let expectedID = rowIdentifier(at: indexPath),
              expectedID == PTRowIdentifier(row.diffId) else { return }
        update(row: row)
    }

    @discardableResult
    func insert(rows insertedRows: [PTRows], in sectionID: PTSectionIdentifier, at index: Int?) -> Bool {
        guard sections[sectionID] != nil,
              !insertedRows.isEmpty,
              validateRows(insertedRows, allowingExistingRowsOwnedBy: nil) else { return false }
        bumpRevision()

        let newIDs = insertedRows.map { PTRowIdentifier($0.diffId) }
        var current = rowOrder[sectionID] ?? []
        let insertionIndex = min(max(index ?? current.count, 0), current.count)
        current.insert(contentsOf: newIDs, at: insertionIndex)
        rowOrder[sectionID] = current
        for row in insertedRows {
            let rowID = PTRowIdentifier(row.diffId)
            rows[rowID] = row
            rowRevisions[rowID] = revision
        }
        sections[sectionID]?.layoutVersion += 1
        rebuildRowsAndLocations(for: sectionID)
        rebuildSectionPositions()
        return true
    }

    @discardableResult
    func insert(sections insertedSections: [PTSection], at index: Int?) -> Bool {
        guard !insertedSections.isEmpty,
              validateInsertedSections(insertedSections) else { return false }
        let insertionIndex = min(max(index ?? sectionOrder.count, 0), sectionOrder.count)
        bumpRevision()
        for (offset, section) in insertedSections.enumerated() {
            let sectionID = PTSectionIdentifier(section.identifier)
            sectionOrder.insert(sectionID, at: min(insertionIndex + offset, sectionOrder.count))
            sections[sectionID] = section
            sectionRevisions[sectionID] = revision
            installRows(section.rows ?? [], in: sectionID)
        }
        rebuildSectionPositions()
        return true
    }

    @discardableResult
    func remove(rows removedRows: [PTRowIdentifier], from sectionID: PTSectionIdentifier) -> Bool {
        guard let current = rowOrder[sectionID], !removedRows.isEmpty else { return false }
        let removed = Set(removedRows)
        guard removed.count == removedRows.count else { return false }
        let actual = current.filter(removed.contains)
        guard actual.count == removed.count else { return false }
        bumpRevision()
        rowOrder[sectionID] = current.filter { !removed.contains($0) }
        sections[sectionID]?.layoutVersion += 1
        for rowID in actual {
            rows.removeValue(forKey: rowID)
            rowLocations.removeValue(forKey: rowID)
            rowRevisions.removeValue(forKey: rowID)
        }
        rebuildRowsAndLocations(for: sectionID)
        if rowOrder[sectionID]?.isEmpty ?? true {
            sectionOrder.removeAll { $0 == sectionID }
            rowOrder.removeValue(forKey: sectionID)
            sections.removeValue(forKey: sectionID)
            sectionRevisions.removeValue(forKey: sectionID)
        }
        rebuildSectionPositions()
        return true
    }

    @discardableResult
    func remove(rowsBySection: [PTSectionIdentifier: [PTRowIdentifier]]) -> Bool {
        guard !rowsBySection.isEmpty else { return false }
        var removals: [(PTSectionIdentifier, Set<PTRowIdentifier>)] = []
        for (sectionID, rowIDs) in rowsBySection {
            guard let current = rowOrder[sectionID], !rowIDs.isEmpty else { return false }
            let unique = Set(rowIDs)
            guard unique.count == rowIDs.count, rowIDs.allSatisfy(current.contains) else { return false }
            removals.append((sectionID, unique))
        }
        bumpRevision()
        var emptySections: [PTSectionIdentifier] = []
        for (sectionID, removed) in removals {
            guard let current = rowOrder[sectionID] else { continue }
            rowOrder[sectionID] = current.filter { !removed.contains($0) }
            sections[sectionID]?.layoutVersion += 1
            for rowID in removed {
                rows.removeValue(forKey: rowID)
                rowLocations.removeValue(forKey: rowID)
                rowRevisions.removeValue(forKey: rowID)
            }
            rebuildRowsAndLocations(for: sectionID)
            if rowOrder[sectionID]?.isEmpty ?? true { emptySections.append(sectionID) }
        }
        for sectionID in emptySections {
            sectionOrder.removeAll { $0 == sectionID }
            rowOrder.removeValue(forKey: sectionID)
            sections.removeValue(forKey: sectionID)
            sectionRevisions.removeValue(forKey: sectionID)
        }
        rebuildSectionPositions()
        return true
    }

    @discardableResult
    func remove(sections removedSections: [PTSectionIdentifier]) -> Bool {
        let removed = Set(removedSections)
        guard !removed.isEmpty, removed.count == removedSections.count else { return false }
        let actual = sectionOrder.filter(removed.contains)
        guard actual.count == removed.count else { return false }
        bumpRevision()
        sectionOrder.removeAll { removed.contains($0) }
        for sectionID in actual {
            removeRowsOwnedBySection(sectionID)
            rowOrder.removeValue(forKey: sectionID)
            sections.removeValue(forKey: sectionID)
            sectionRevisions.removeValue(forKey: sectionID)
        }
        rebuildSectionPositions()
        return true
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

    func rowReceipt(for identifier: PTRowIdentifier) -> PTCollectionRowReceipt? {
        guard let row = rows[identifier] else { return nil }
        return PTCollectionRowReceipt(contentRevision: rowRevisions[identifier] ?? 0,
                                      diffHash: row.diffHash,
                                      reuseID: row.reuseID,
                                      cellClassSignature: PTCollectionModelReceipt.cellClassSignature(for: row),
                                      nibName: row.nibName)
    }

    func sectionReceipt(for identifier: PTSectionIdentifier) -> PTCollectionSectionReceipt? {
        guard let section = sections[identifier] else { return nil }
        return PTCollectionModelReceipt.sectionReceipt(for: section)
    }

    func makeReceipt() -> PTCollectionModelReceipt {
        var metadata: [PTRowIdentifier: PTCollectionRowReceipt] = [:]
        metadata.reserveCapacity(rows.count)
        for rowID in sectionOrder.flatMap({ rowOrder[$0] ?? [] }) {
            guard let receipt = rowReceipt(for: rowID) else { continue }
            metadata[rowID] = receipt
        }
        let layoutVersions = Dictionary<PTSectionIdentifier, Int>(uniqueKeysWithValues: sectionOrder.compactMap { sectionID in
            guard let section = sections[sectionID] else { return nil }
            return (sectionID, section.layoutVersion)
        })
        let sectionMetadata = Dictionary<PTSectionIdentifier, PTCollectionSectionReceipt>(uniqueKeysWithValues: sectionOrder.compactMap { sectionID in
            guard let section = sections[sectionID] else { return nil }
            return (sectionID, PTCollectionModelReceipt.sectionReceipt(for: section))
        })
        return PTCollectionModelReceipt(revision: revision,
                                        sectionIdentifiers: sectionOrder,
                                        rowIdentifiers: sectionOrder.flatMap({ rowOrder[$0] ?? [] }),
                                        rowMetadata: metadata,
                                        sectionLayoutVersions: layoutVersions,
                                        sectionMetadata: sectionMetadata)
    }

    private func bumpRevision() {
        revision &+= 1
        if revision == 0 { revision = 1 }
    }

    private func validate(_ models: [PTSection]) -> Bool {
        var sectionIDs = Set<PTSectionIdentifier>()
        var rowIDs = Set<PTRowIdentifier>()
        for section in models {
            let sectionID = PTSectionIdentifier(section.identifier)
            guard !sectionID.rawValue.isEmpty, sectionIDs.insert(sectionID).inserted else { return false }
            for row in section.rows ?? [] {
                let rowID = PTRowIdentifier(row.diffId)
                guard !rowID.rawValue.isEmpty, rowIDs.insert(rowID).inserted else { return false }
            }
        }
        return true
    }

    private func validateRows(_ values: [PTRows],
                              allowingExistingRowsOwnedBy owner: PTSectionIdentifier?) -> Bool {
        var incoming = Set<PTRowIdentifier>()
        for row in values {
            let rowID = PTRowIdentifier(row.diffId)
            guard !rowID.rawValue.isEmpty, incoming.insert(rowID).inserted else { return false }
            if let existingLocation = rowLocations[rowID] {
                guard let owner, existingLocation.section == owner else { return false }
            }
        }
        return true
    }

    private func validateInsertedSections(_ values: [PTSection]) -> Bool {
        var incomingSections = Set<PTSectionIdentifier>()
        var incomingRows = Set<PTRowIdentifier>()
        for section in values {
            let sectionID = PTSectionIdentifier(section.identifier)
            guard !sectionID.rawValue.isEmpty,
                  incomingSections.insert(sectionID).inserted,
                  sections[sectionID] == nil else { return false }
            for row in section.rows ?? [] {
                let rowID = PTRowIdentifier(row.diffId)
                guard !rowID.rawValue.isEmpty,
                      incomingRows.insert(rowID).inserted,
                      rows[rowID] == nil else { return false }
            }
        }
        return true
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
