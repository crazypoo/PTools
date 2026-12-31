import UIKit
import ptools

/// Fixture-only host used by the 6.0.2 versus 6.0.3 A/B run.
/// It intentionally uses only the public PTCollectionView surface and keeps
/// the generated data independent from Demo-only cells or private counters.
@MainActor
public final class PT603CollectionABHost {
    public let collectionView: PTCollectionView

    public init(frame: CGRect = .zero) {
        let configuration = PTCollectionViewConfig()
        configuration.viewType = .Normal
        configuration.showEmptyAlert = false
        configuration.structureUpdateAnimationEnabled = false
        configuration.contentUpdateAnimationEnabled = false
        collectionView = PTCollectionView(viewConfig: configuration)
        collectionView.frame = frame
    }

    public func loadFixedNormal10K() {
        collectionView.showCollectionDetail(collectionData: Self.makeSections(rowCount: 10_000))
    }

    public func updatePublicSingleRow() {
        collectionView.updateRow(PTRows(title: "PT603 updated row",
                                        ID: "CELL",
                                        diffId: "pt603-ab-s0-r5000",
                                        diffHash: 0x603_5000))
    }

    @discardableResult
    public func enableItemSnap() -> Result<Void, PTCollectionScrollError> {
        var configuration = PTCollectionScrollConfiguration()
        configuration.paging.snapMode = .item
        configuration.paging.itemAlignment = .center
        return collectionView.updateScrollConfiguration(configuration, animated: false)
    }

    public static func makeSections(rowCount: Int,
                                    seed: UInt64 = 0x603_0001) -> [PTSection] {
        precondition(rowCount >= 0)
        var state = seed
        let rows = (0..<rowCount).map { index -> PTRows in
            state = state &* 2_862_935_775_577_941_757 &+ 3_037_004_993
            return PTRows(title: "PT603 row \(index) \(state % 17)",
                          ID: "CELL",
                          diffId: "pt603-ab-s0-r\(index)",
                          diffHash: Int(state & 0x7fff))
        }
        return [PTSection(identifier: "pt603-ab-section-0", rows: rows)]
    }
}
