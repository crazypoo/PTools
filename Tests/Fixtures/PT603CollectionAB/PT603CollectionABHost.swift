import UIKit
import ptools

/// Fixture-only host used by the 6.0.2 versus 6.0.3 A/B run.
/// It intentionally uses only the public PTCollectionView surface and keeps
/// the generated data independent from Demo-only cells or private counters.
@MainActor
public enum PT603ABFixtureError: Error, Sendable {
    case firstVisibleCellUnavailable
}

@MainActor
public final class PT603CollectionABHost {
    public final class PT603ABCell: UICollectionViewCell {
        public static let reuseID = "PT603ABCell"
        public let titleLabel = UILabel()

        public override init(frame: CGRect) {
            super.init(frame: frame)
            titleLabel.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(titleLabel)
            NSLayoutConstraint.activate([
                titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 8),
                titleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -8),
                titleLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor)
            ])
        }

        required init?(coder: NSCoder) {
            fatalError("PT603ABCell does not support NSCoder construction")
        }
    }

    public let collectionView: PTCollectionView
    public private(set) var firstVisibleRowID: String?
    public private(set) var lastFixtureFailure: PT603ABFixtureError?
    private var updateRevision = 0

    public init(frame: CGRect = .zero) {
        let configuration = PTCollectionViewConfig()
        configuration.viewType = .Normal
        configuration.showEmptyAlert = false
        configuration.structureUpdateAnimationEnabled = false
        configuration.contentUpdateAnimationEnabled = false
        collectionView = PTCollectionView(viewConfig: configuration)
        collectionView.frame = frame
        collectionView.registerClassCells(classs: [PT603ABCell.reuseID: PT603ABCell.self])
        collectionView.cellInCollectionV2 = { collectionView, context in
            let cell = collectionView.dequeueReusableCell(withReuseIdentifier: PT603ABCell.reuseID,
                                                           for: context.indexPath) as! PT603ABCell
            cell.titleLabel.text = context.row.title
            return cell
        }
        collectionView.configureCell = { _, cell, context in
            (cell as? PT603ABCell)?.titleLabel.text = context.row.title
        }
    }

    public func loadFixedNormal10K(completion: (@MainActor () -> Void)? = nil) {
        lastFixtureFailure = nil
        collectionView.showCollectionDetail(collectionData: Self.makeSections(rowCount: 10_000),
                                             animated: false) { [weak self] _ in
            self?.waitForFirstVisibleCell(completion: completion)
        }
    }

    /// Result-bearing variant used by automation so a timeout is NOT_RUN/
    /// failure evidence instead of a false successful completion.
    public func loadFixedNormal10KResult(completion: @escaping @MainActor (Result<Void, PT603ABFixtureError>) -> Void) {
        lastFixtureFailure = nil
        collectionView.showCollectionDetail(collectionData: Self.makeSections(rowCount: 10_000),
                                             animated: false) { [weak self] _ in
            self?.waitForFirstVisibleCell(completion: nil, resultCompletion: completion)
        }
    }

    public func updatePublicSingleRow(completion: PTActionTask? = nil) {
        let rowID = firstVisibleRowID ?? "pt603-ab-s0-r0"
        updateRevision &+= 1
        let title = updateRevision == 1
            ? "PT603 updated row"
            : "PT603 updated row #\(updateRevision)"
        collectionView.updateRow(PTRows(title: title,
                                        ID: PT603ABCell.reuseID,
                                        diffId: rowID,
                                        diffHash: 0x603_5000 + updateRevision),
                               completion: completion)
    }

    public func updatePublicInvisibleRow(completion: PTActionTask? = nil) {
        collectionView.updateRow(PTRows(title: "PT603 updated invisible row",
                                        ID: PT603ABCell.reuseID,
                                        diffId: "pt603-ab-s0-r5000",
                                        diffHash: 0x603_5000),
                               completion: completion)
    }

    public func firstVisibleCellTitle() -> String? {
        guard let indexPath = collectionView.contentCollectionView.indexPathsForVisibleItems.sorted().first,
              let cell = collectionView.contentCollectionView.cellForItem(at: indexPath) as? PT603ABCell else {
            return nil
        }
        return cell.titleLabel.text
    }

    @discardableResult
    public func enableItemSnap() -> Result<Void, PTCollectionScrollError> {
        var configuration = PTCollectionScrollConfiguration()
        configuration.style = .horizontalPaging
        configuration.paging.snapMode = .item
        configuration.paging.itemAlignment = .center
        return collectionView.updateScrollConfiguration(configuration, animated: false)
    }

    private func waitForFirstVisibleCell(completion: (@MainActor () -> Void)?,
                                         resultCompletion: (@MainActor (Result<Void, PT603ABFixtureError>) -> Void)? = nil,
                                         attempt: Int = 0) {
        collectionView.layoutIfNeeded()
        collectionView.contentCollectionView.layoutIfNeeded()
        if let indexPath = collectionView.contentCollectionView.indexPathsForVisibleItems.sorted().first,
           let rowID = collectionView.getRow(at: indexPath)?.diffId,
           collectionView.contentCollectionView.cellForItem(at: indexPath) is PT603ABCell {
            firstVisibleRowID = rowID
            completion?()
            resultCompletion?(.success(()))
            return
        }
        guard attempt < 60 else {
            lastFixtureFailure = .firstVisibleCellUnavailable
            resultCompletion?(.failure(.firstVisibleCellUnavailable))
            return
        }
        DispatchQueue.main.async { [weak self] in
            self?.waitForFirstVisibleCell(completion: completion,
                                          resultCompletion: resultCompletion,
                                          attempt: attempt + 1)
        }
    }

    public static func makeSections(rowCount: Int,
                                    seed: UInt64 = 0x603_0001) -> [PTSection] {
        precondition(rowCount >= 0)
        var state = seed
        let rows = (0..<rowCount).map { index -> PTRows in
            state = state &* 2_862_935_775_577_941_757 &+ 3_037_004_993
            return PTRows(title: "PT603 row \(index) \(state % 17)",
                          ID: PT603ABCell.reuseID,
                          diffId: "pt603-ab-s0-r\(index)",
                          diffHash: Int(state & 0x7fff))
        }
        return [PTSection(identifier: "pt603-ab-section-0", rows: rows)]
    }
}
