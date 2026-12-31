import XCTest
@testable import ptools

@MainActor
final class PTCollectionV4ClosureTests: XCTestCase {
    func testLoadMoreTokenUsesDatasetEpochSeparateFromContentRevision() {
        let token = PTCollectionLoadMoreToken(generation: 4,
                                              modelRevision: 99,
                                              datasetEpoch: 12)

        XCTAssertEqual(token.generation, 4)
        XCTAssertEqual(token.modelRevision, 99)
        XCTAssertEqual(token.datasetEpoch, 12)
    }

    func testHeightCacheKeySeparatesRuntimeAndSectionRevisions() {
        let runtimeRevision = HeightCacheKey(id: "row",
                                             sectionIdentifier: "section",
                                             width: 320,
                                             layoutRevision: 7,
                                             sectionLayoutRevision: 3)
        let sectionRevision = HeightCacheKey(id: "row",
                                             sectionIdentifier: "section",
                                             width: 320,
                                             layoutRevision: 7,
                                             sectionLayoutRevision: 4)
        let otherRuntimeRevision = HeightCacheKey(id: "row",
                                                  sectionIdentifier: "section",
                                                  width: 320,
                                                  layoutRevision: 8,
                                                  sectionLayoutRevision: 3)

        XCTAssertNotEqual(runtimeRevision, sectionRevision)
        XCTAssertNotEqual(runtimeRevision, otherRuntimeRevision)
    }

    func testCompleteReceiptIsRequiredForChangedOnlyDecisions() {
        let row = PTRows(title: "receipt", ID: "V4Cell", diffId: "v4-receipt", diffHash: 1)
        let section = PTSection(identifier: "v4-section", rows: [row])
        let store = PTCollectionModelStore()
        XCTAssertTrue(store.replace([section]))

        let receipt = store.makeReceipt()
        XCTAssertTrue(receipt.isComplete)
        XCTAssertTrue(receipt.matches([section]))
    }

    func testWaterfallCacheStoresPrefixProofInputs() {
        let cache = PTCollectionWaterfallCacheStore(limit: 2)
        let key = PTCollectionWaterfallCacheKey(section: 0,
                                                sectionIdentifier: "v4-waterfall",
                                                width: 320,
                                                version: 2)
        let value = PTCollectionWaterfallCache(rowIdentifiers: ["a", "b"],
                                               rowContentRevisions: [1, 1],
                                               rowMeasurementSignatures: [11, 12])

        cache.set(value, for: key)
        XCTAssertEqual(cache.value(for: key)?.rowIdentifiers, ["a", "b"])
        XCTAssertEqual(cache.value(for: key)?.rowMeasurementSignatures, [11, 12])
    }
}
