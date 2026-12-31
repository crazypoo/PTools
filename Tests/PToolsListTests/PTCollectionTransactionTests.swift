import XCTest
@testable import ptools

@MainActor
final class PTCollectionTransactionTests: XCTestCase {
    func testModelStoreMaintainsStableSectionAndRowIndexes() {
        let first = PTRows(title: "first", diffId: "tx-first")
        let second = PTRows(title: "second", diffId: "tx-second")
        let sectionA = PTSection(identifier: "tx-a", rows: [first, second])
        let sectionB = PTSection(identifier: "tx-b", rows: [])
        let store = PTCollectionModelStore()
        store.replace([sectionA, sectionB])

        XCTAssertEqual(store.sectionIndex(for: "tx-b"), 1)
        XCTAssertEqual(store.rowLocation(for: "tx-second")?.position, 1)
        XCTAssertEqual(store.rowIdentifier(at: IndexPath(item: 0, section: 0)), "tx-first")

        let replacement = PTRows(title: "updated", diffId: "tx-second")
        store.update(row: replacement)

        XCTAssertTrue(store.resolvedRow("tx-second") === replacement)
        XCTAssertTrue(store.resolvedSection("tx-a")?.rows?.first === first)
        XCTAssertEqual(store.resolvedSection("tx-a")?.rows?.last?.title, "updated")
    }

    func testModelReceiptDoesNotRetainBusinessPayload() {
        let row = PTRows(title: "receipt", ID: "PT603Cell", diffId: "receipt-row", diffHash: 7)
        let section = PTSection(identifier: "receipt-section", rows: [row])
        let store = PTCollectionModelStore()
        store.replace([section])
        let receipt = store.makeReceipt()

        XCTAssertEqual(receipt.sectionIdentifiers, ["receipt-section"])
        XCTAssertEqual(receipt.rowIdentifiers, ["receipt-row"])
        XCTAssertEqual(receipt.rowMetadata["receipt-row"]?.diffHash, 7)
        XCTAssertEqual(receipt.rowMetadata["receipt-row"]?.reuseID, "PT603Cell")
    }

    func testModelStoreProvidesFlatGlobalPageIndexes() {
        let first = PTRows(title: "first", diffId: "global-first")
        let second = PTRows(title: "second", diffId: "global-second")
        let third = PTRows(title: "third", diffId: "global-third")
        let store = PTCollectionModelStore()
        store.replace([
            PTSection(identifier: "global-a", rows: [first, second]),
            PTSection(identifier: "global-b", rows: [third])
        ])

        XCTAssertEqual(store.globalRowCount(), 3)
        XCTAssertEqual(store.globalIndex(for: "global-third"), 2)
        XCTAssertEqual(store.rowIdentifier(atGlobalIndex: 1), "global-second")
        XCTAssertEqual(store.indexPath(for: "global-third"), IndexPath(item: 0, section: 1))
    }

    func testInfiniteProjectionReusesBoundedPhysicalSlots() {
        let rows = (0..<4).map { PTRows(title: "row-\($0)", diffId: "projection-\($0)") }
        let section = PTSection(identifier: "projection-section", rows: rows)
        let adapter = PTCollectionPresentationAdapter()
        let configuration = PTCollectionScrollConfiguration(
            style: .horizontalInfinite,
            infinite: PTCollectionInfiniteConfiguration(maxProjectedItems: 12)
        )

        XCTAssertNoThrow(try XCTUnwrap(adapter.configure(sections: [section], configuration: configuration).get()))
        let initialIDs = adapter.physicalRows
        XCTAssertLessThanOrEqual(initialIDs.count, 12)
        XCTAssertTrue(initialIDs.allSatisfy { $0.rawValue.hasPrefix("__ptools.infinite.slot.") })

        XCTAssertTrue(adapter.rebind(around: 2, configuration: configuration))
        XCTAssertEqual(Set(initialIDs), Set(adapter.physicalRows))
        adapter.finishRebind()
    }

    func testInfiniteProjectionRebindCommitsMappingOnlyAtQueueBoundary() throws {
        let rows = (0..<4).map { PTRows(title: "row-\($0)", diffId: "atomic-projection-\($0)") }
        let section = PTSection(identifier: "atomic-projection-section", rows: rows)
        let adapter = PTCollectionPresentationAdapter()
        let configuration = PTCollectionScrollConfiguration(
            style: .horizontalInfinite,
            infinite: PTCollectionInfiniteConfiguration(maxProjectedItems: 12)
        )
        _ = try adapter.configure(sections: [section], configuration: configuration).get()
        let physicalID = try XCTUnwrap(adapter.physicalRows.first)
        let before = adapter.logicalID(for: physicalID)

        XCTAssertTrue(adapter.requestRebind(around: 2))
        XCTAssertEqual(adapter.logicalID(for: physicalID), before)
        XCTAssertTrue(adapter.commitPendingRebind(configuration: configuration))
        XCTAssertNotEqual(adapter.logicalID(for: physicalID), before)
        adapter.finishRebind()
    }

    func testRefreshRevisionInvalidatesPrefetchAdmissionWithoutChangingRowIdentity() {
        let row = PTRows(title: "prefetch", diffId: "prefetch-row")
        let store = PTCollectionModelStore()
        store.replace([PTSection(identifier: "prefetch-section", rows: [row])])
        let firstRevision = store.revision
        let firstContentRevision = store.contentRevision(for: "prefetch-row")

        store.update(row: PTRows(title: "prefetch-updated", diffId: "prefetch-row"))

        XCTAssertGreaterThan(store.revision, firstRevision)
        XCTAssertGreaterThan(store.contentRevision(for: "prefetch-row"), firstContentRevision)
        XCTAssertEqual(store.globalIndex(for: "prefetch-row"), 0)
    }

    func testPerformanceDiagnosticsAreZeroCostWhenDisabledAndBoundedWhenEnabled() {
        let diagnostics = PTCollectionPerformanceDiagnostics()
        XCTAssertFalse(diagnostics.isEnabled)
        XCTAssertNil(diagnostics.begin(.lookup))
        XCTAssertEqual(diagnostics.snapshot(), PTCollectionPerformanceSnapshot())

        diagnostics.setEnabled(true)
        let token = diagnostics.begin(.snapshotBuild)
        diagnostics.increment(.lookup, by: 3)
        diagnostics.end(token)
        let snapshot = diagnostics.snapshot()
        XCTAssertEqual(snapshot.snapshotBuildCount, 1)
        XCTAssertEqual(snapshot.lookupCount, 3)

        diagnostics.setEnabled(false)
        XCTAssertEqual(diagnostics.snapshot(), PTCollectionPerformanceSnapshot())
    }

    func testModelStoreRejectsDuplicateInsertBatchAtomically() {
        let existing = PTRows(title: "existing", diffId: "atomic-existing")
        let section = PTSection(identifier: "atomic-section", rows: [existing])
        let store = PTCollectionModelStore()
        XCTAssertTrue(store.replace([section]))
        let revision = store.revision

        let first = PTRows(title: "first", diffId: "atomic-first")
        let duplicate = PTRows(title: "duplicate", diffId: "atomic-first")
        XCTAssertFalse(store.insert(rows: [first, duplicate],
                                    in: PTSectionIdentifier("atomic-section"),
                                    at: nil))
        XCTAssertEqual(store.revision, revision)
        XCTAssertNil(store.resolvedRow("atomic-first"))
        XCTAssertEqual(store.rowIdentifiers(in: "atomic-section"),
                       [PTRowIdentifier("atomic-existing")])
    }

    func testModelReceiptMatchesLogicalGeometryAndContentSignature() {
        let row = PTRows(title: "receipt", ID: "ReceiptCell", diffId: "receipt-signature", diffHash: 1)
        let section = PTSection(identifier: "receipt-signature-section",
                                headerTitle: "Header",
                                headerID: "HeaderID",
                                rows: [row])
        let store = PTCollectionModelStore()
        XCTAssertTrue(store.replace([section]))
        let receipt = store.makeReceipt()

        XCTAssertTrue(receipt.matches([section]))
        row.diffHash = 2
        XCTAssertFalse(receipt.matches([section]))
    }

    func testModelReceiptPreservesSectionOrderAndConservativeDecorationChanges() {
        let first = PTSection(identifier: "receipt-order-a", rows: [PTRows(diffId: "receipt-order-a-row")])
        let second = PTSection(identifier: "receipt-order-b", rows: [PTRows(diffId: "receipt-order-b-row")])
        second.decorationCornerRadius = 18
        let store = PTCollectionModelStore()
        XCTAssertTrue(store.replace([first, second]))
        let receipt = store.makeReceipt()

        XCTAssertEqual(receipt.sectionIdentifiers, ["receipt-order-a", "receipt-order-b"])
        XCTAssertEqual(receipt.rowIdentifiers,
                       ["receipt-order-a-row", "receipt-order-b-row"])

        second.decorationCornerRadius = 24
        XCTAssertFalse(receipt.matches([first, second]))
    }

    func testModelStoreRejectsInvalidStructuralRemovalAtomically() {
        let first = PTRows(diffId: "remove-existing")
        let store = PTCollectionModelStore()
        XCTAssertTrue(store.replace([PTSection(identifier: "remove-section", rows: [first])]))
        let revision = store.revision

        XCTAssertFalse(store.remove(rows: ["missing-row"], from: "remove-section"))
        XCTAssertEqual(store.revision, revision)
        XCTAssertEqual(store.rowIdentifiers(in: "remove-section"), ["remove-existing"])
    }

    func testStableAndPositionalContentCommandsDoNotMerge() async {
        let diagnostics = PTCollectionUpdateDiagnostics { (sections: 0, items: 0) }
        let coordinator = PTCollectionUpdateCoordinator(diagnostics: diagnostics)
        var releaseStructure: (() -> Void)?
        let structureExpectation = expectation(description: "structure finished")
        let bodyExpectation = expectation(description: "both content bodies")
        bodyExpectation.expectedFulfillmentCount = 2
        let completionExpectation = expectation(description: "both content completions")
        completionExpectation.expectedFulfillmentCount = 2

        coordinator.enqueue(name: "hold") { finish in
            releaseStructure = {
                finish()
                structureExpectation.fulfill()
            }
        }
        coordinator.enqueueContent(name: "positional", body: { _, _, _, finish in
            bodyExpectation.fulfill()
            finish()
        }, completion: {
            completionExpectation.fulfill()
        })
        coordinator.enqueueContentByID(name: "stable",
                                       rowIDs: ["stable-row"],
                                       body: { _, rowIDs, _, finish in
            XCTAssertEqual(rowIDs, ["stable-row"])
            bodyExpectation.fulfill()
            finish()
        }, completion: {
            completionExpectation.fulfill()
        })

        releaseStructure?()
        await fulfillment(of: [structureExpectation, bodyExpectation, completionExpectation], timeout: 2)
        XCTAssertEqual(coordinator.pendingOperationCount, 0)
    }

    func testDragSessionRejectsAStaleModelGeneration() {
        let coordinator = PTCollectionDragCoordinator()
        coordinator.begin(sourceRowIDs: ["drag-row"],
                          sourceIndexPaths: [IndexPath(item: 0, section: 0)],
                          isLocalSession: true,
                          modelGeneration: 4) { _, _, _, _ in }
        XCTAssertTrue(coordinator.isCurrent(modelGeneration: 4))
        XCTAssertFalse(coordinator.isCurrent(modelGeneration: 5))
        coordinator.end(phase: .cancelled, outcome: .cancelled) { _, _, _, _ in }
        XCTAssertNil(coordinator.sessionID)
        XCTAssertNil(coordinator.modelGeneration)
    }

    func testStableContentQueueKeepsLogicalIDsAcrossAQueuedStructureBarrier() async {
        let diagnostics = PTCollectionUpdateDiagnostics { (sections: 0, items: 0) }
        let coordinator = PTCollectionUpdateCoordinator(diagnostics: diagnostics)
        var releaseStructure: (() -> Void)?
        let structureExpectation = expectation(description: "structure finished")
        let contentExpectation = expectation(description: "stable content finished")

        coordinator.enqueue(name: "structure") { finish in
            releaseStructure = {
                finish()
                structureExpectation.fulfill()
            }
        }
        coordinator.enqueueContentByID(name: "content",
                                       sectionIDs: ["section"],
                                       rowIDs: ["stable-row"],
                                       body: { sectionIDs, rowIDs, _, finish in
            XCTAssertEqual(sectionIDs, ["section"])
            XCTAssertEqual(rowIDs, ["stable-row"])
            contentExpectation.fulfill()
            finish()
        })

        releaseStructure?()
        await fulfillment(of: [structureExpectation, contentExpectation], timeout: 2)
        XCTAssertEqual(coordinator.pendingOperationCount, 0)
    }

    func testCancelPendingDrainsStructuralCancellationCompletion() {
        let diagnostics = PTCollectionUpdateDiagnostics { (sections: 0, items: 0) }
        let coordinator = PTCollectionUpdateCoordinator(diagnostics: diagnostics)
        var releaseStructure: (() -> Void)?
        var cancelled = false

        coordinator.enqueue(name: "hold") { finish in
            releaseStructure = finish
        }
        coordinator.enqueue(name: "queued",
                            cancellationCompletion: { cancelled = true }) { finish in
            finish()
        }

        coordinator.cancelPending()
        XCTAssertTrue(cancelled)
        releaseStructure?()
        XCTAssertEqual(coordinator.pendingOperationCount, 0)
    }

    func testInfiniteProjectionPhysicalNamespaceCannotCollideWithLogicalID() throws {
        let collision = PTRows(diffId: "__ptools.infinite.slot.0")
        let other = PTRows(diffId: "projection-namespace-other")
        let section = PTSection(identifier: "projection-namespace", rows: [collision, other])
        let adapter = PTCollectionPresentationAdapter()
        let configuration = PTCollectionScrollConfiguration(
            style: .horizontalInfinite,
            infinite: PTCollectionInfiniteConfiguration(maxProjectedItems: 8)
        )
        _ = try adapter.configure(sections: [section], configuration: configuration).get()

        XCTAssertTrue(Set(adapter.physicalRows).isDisjoint(with: [
            PTRowIdentifier(collision.diffId),
            PTRowIdentifier(other.diffId)
        ]))
    }

    func testWaterfallIncrementalGeometryPreservesExistingPrefix() {
        let data: [AnyObject] = (0..<5).map { _ in NSObject() }
        let heights = [CGFloat(40), 56, 48, 72, 44]
        let full = PTCollectionLayoutGeometry.waterfall(data: data,
                                                        width: 320,
                                                        rowCount: 2,
                                                        itemOriginalX: 8,
                                                        topContentSpace: 8,
                                                        bottomContentSpace: 8,
                                                        itemSpace: 8,
                                                        itemTrailingSpace: 8) { index, _ in
            heights[index]
        }
        let prefix = PTCollectionLayoutGeometry.waterfall(data: Array(data.prefix(3)),
                                                          width: 320,
                                                          rowCount: 2,
                                                          itemOriginalX: 8,
                                                          topContentSpace: 8,
                                                          bottomContentSpace: 8,
                                                          itemSpace: 8,
                                                          itemTrailingSpace: 8) { index, _ in
            heights[index]
        }
        let columns = PTCollectionLayoutGeometry.waterfallColumnHeights(frames: prefix.frames,
                                                                         width: 320,
                                                                         rowCount: 2,
                                                                         itemOriginalX: 8,
                                                                         topContentSpace: 8,
                                                                         itemSpace: 8,
                                                                         itemTrailingSpace: 8)
        let incremental = PTCollectionLayoutGeometry.waterfallIncremental(data: data,
                                                                           startIndex: 3,
                                                                           previousFrames: prefix.frames,
                                                                           previousColumnHeights: columns,
                                                                           width: 320,
                                                                           rowCount: 2,
                                                                           itemOriginalX: 8,
                                                                           topContentSpace: 8,
                                                                           bottomContentSpace: 8,
                                                                           itemSpace: 8,
                                                                           itemTrailingSpace: 8) { index, _ in
            heights[index]
        }

        XCTAssertEqual(incremental?.frames.count, full.frames.count)
        XCTAssertEqual(incremental?.frames.prefix(3), full.frames.prefix(3))
        XCTAssertEqual(incremental?.contentHeight, full.contentHeight)
    }

    func testGeometrySanitizesInvalidDimensions() {
        let result = PTCollectionLayoutGeometry.grid(itemCount: 3,
                                                     width: .infinity,
                                                     itemHeight: .nan,
                                                     columnCount: 99,
                                                     itemOriginalX: -.infinity,
                                                     topContentSpace: .nan,
                                                     bottomContentSpace: .infinity,
                                                     itemLeadingSpace: .nan,
                                                     itemTrailingSpace: -.infinity)
        XCTAssertEqual(result.frames.count, 3)
        XCTAssertTrue(result.frames.allSatisfy { $0.width.isFinite && $0.height.isFinite })
        XCTAssertTrue(result.contentHeight.isFinite)
    }

    func testGeometryClampsNegativeSpacingWithoutNegativeFrames() {
        let result = PTCollectionLayoutGeometry.grid(itemCount: 4,
                                                     width: 320,
                                                     itemHeight: 44,
                                                     columnCount: 2,
                                                     itemOriginalX: -12,
                                                     topContentSpace: -8,
                                                     bottomContentSpace: -4,
                                                     itemLeadingSpace: -6,
                                                     itemTrailingSpace: -3)
        XCTAssertTrue(result.frames.allSatisfy {
            $0.minX >= 0 && $0.minY >= 0 && $0.width > 0 && $0.height > 0
        })
        XCTAssertGreaterThanOrEqual(result.contentHeight, 0)
    }

    func testGridKeepsConfiguredColumnsForPartialLastRow() {
        let result = PTCollectionLayoutGeometry.grid(itemCount: 1,
                                                     width: 300,
                                                     itemHeight: 44,
                                                     columnCount: 3,
                                                     itemOriginalX: 0,
                                                     topContentSpace: 0,
                                                     bottomContentSpace: 0,
                                                     itemLeadingSpace: 0,
                                                     itemTrailingSpace: 0)

        XCTAssertEqual(result.frames.count, 1)
        XCTAssertEqual(result.frames[0].width, 100, accuracy: 0.5)
    }

    func testHeightCacheKeyTracksCurrentContentAndGeometryProof() {
        let original = HeightCacheKey(id: "row",
                                      sectionIdentifier: "section",
                                      rowIndex: 0,
                                      width: 320,
                                      displayScale: 3,
                                      traitSignature: "body|light",
                                      layoutRevision: 1,
                                      contentRevision: 1,
                                      geometrySignature: 10,
                                      measurementSignature: 20)
        let changedContent = HeightCacheKey(id: "row",
                                            sectionIdentifier: "section",
                                            rowIndex: 0,
                                            width: 320,
                                            displayScale: 3,
                                            traitSignature: "body|light",
                                            layoutRevision: 1,
                                            contentRevision: 2,
                                            geometrySignature: 10,
                                            measurementSignature: 20)
        let changedGeometry = HeightCacheKey(id: "row",
                                             sectionIdentifier: "section",
                                             rowIndex: 0,
                                             width: 320,
                                             displayScale: 3,
                                             traitSignature: "body|light",
                                             layoutRevision: 1,
                                             contentRevision: 1,
                                             geometrySignature: 11,
                                             measurementSignature: 20)

        XCTAssertNotEqual(original, changedContent)
        XCTAssertNotEqual(original, changedGeometry)
    }

    func testWaterfallCacheEvictsLeastRecentlyUsedEntry() {
        let cache = PTCollectionWaterfallCacheStore(limit: 2)
        let first = PTCollectionWaterfallCacheKey(section: 0, width: 320, version: 1)
        let second = PTCollectionWaterfallCacheKey(section: 1, width: 320, version: 1)
        let third = PTCollectionWaterfallCacheKey(section: 2, width: 320, version: 1)
        let value = PTCollectionWaterfallCache()

        cache.set(value, for: first)
        cache.set(value, for: second)
        XCTAssertNotNil(cache.value(for: first))
        cache.set(value, for: third)

        XCTAssertNotNil(cache.value(for: first))
        XCTAssertNil(cache.value(for: second))
        XCTAssertNotNil(cache.value(for: third))
    }
}
