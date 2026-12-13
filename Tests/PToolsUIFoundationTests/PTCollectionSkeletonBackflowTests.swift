import XCTest
@testable import ptools

@MainActor
final class PTCollectionSkeletonBackflowTests: XCTestCase {
    private func configuration(showDelay: TimeInterval = 0,
                               interaction: PTCollectionSkeletonInteractionPolicy = .blocksTouches) -> PTCollectionSkeletonConfiguration {
        PTCollectionSkeletonConfiguration(
            layout: PTCollectionSkeletonLayout(itemHeight: 48,
                                                horizontalSpacing: 8,
                                                verticalSpacing: 8,
                                                columnCount: 2),
            animation: PTCollectionSkeletonAnimation(style: .none),
            interactionPolicy: interaction,
            showDelay: showDelay,
            accessibilityLabel: "Fixture loading")
    }

    func testSameTokenIsIdempotentAndStaleHideCannotDismissNewSession() {
        let list = PTCollectionView(viewConfig: PTCollectionViewConfig())
        let token = PTCollectionSkeletonRequestToken(rawValue: 101)
        let first = list.beginSkeletonSession(configuration: configuration(), requestToken: token)
        let firstGeneration = list.skeletonDiagnostics.generation
        let repeated = list.beginSkeletonSession(configuration: configuration(), requestToken: token)

        XCTAssertEqual(first, repeated)
        XCTAssertEqual(firstGeneration, list.skeletonDiagnostics.generation)
        XCTAssertTrue(list.skeletonDiagnostics.isRequested)

        list.beginSkeletonSession(configuration: configuration(), requestToken: PTCollectionSkeletonRequestToken(rawValue: 102))
        list.hideSkeleton(requestToken: token)

        XCTAssertTrue(list.skeletonDiagnostics.isRequested)
        XCTAssertEqual(list.skeletonDiagnostics.requestToken?.rawValue, 102)
    }

    func testCommitLeavesRealSnapshotUntouchedAndIsIdempotent() async {
        let list = PTCollectionView(viewConfig: PTCollectionViewConfig())
        let token = list.beginSkeletonSession(configuration: configuration(),
                                              requestToken: PTCollectionSkeletonRequestToken(rawValue: 201))
        let row = PTRows(title: "fixture", diffId: "real-row")
        let section = PTSection(identifier: "real-section", rows: [row])
        let applied = expectation(description: "real snapshot applied")

        list.showCollectionDetail(collectionData: [section], animated: false) { _ in
            applied.fulfill()
        }
        await fulfillment(of: [applied], timeout: 2)
        let snapshot = list.diffableDataSource.snapshot()

        XCTAssertEqual(snapshot.numberOfSections, 1)
        XCTAssertEqual(snapshot.numberOfItems, 1)
        XCTAssertTrue(list.commitSkeleton(requestToken: token))
        XCTAssertTrue(list.commitSkeleton(requestToken: token))
        XCTAssertEqual(list.diffableDataSource.snapshot().itemIdentifiers.map(\.diffId), ["real-row"])
        XCTAssertEqual(list.skeletonDiagnostics.realSnapshotItemCount, 1)
        XCTAssertEqual(list.skeletonDiagnostics.committedToken?.rawValue, 201)
    }

    func testAutomaticCommitRequiresPostShowNonEmptyApply() async {
        let list = PTCollectionView(viewConfig: PTCollectionViewConfig())
        _ = list.beginSkeletonSession(configuration: configuration(),
                                      requestToken: PTCollectionSkeletonRequestToken(rawValue: 301))
        list.showCollectionDetail(collectionData: [PTSection(identifier: "empty", rows: [])], animated: false)
        try? await Task.sleep(for: .milliseconds(80))
        XCTAssertTrue(list.skeletonDiagnostics.isRequested)

        list.showCollectionDetail(collectionData: [PTSection(identifier: "content",
                                                             rows: [PTRows(title: "content", diffId: "content-row")])],
                                  animated: false)
        // The list is detached in unit tests, so the arbiter intentionally
        // backs off its monitor to the off-screen interval.
        try? await Task.sleep(for: .milliseconds(350))
        XCTAssertFalse(list.skeletonDiagnostics.isRequested)
        XCTAssertEqual(list.skeletonDiagnostics.realSnapshotItemCount, 1)
    }

    func testHeterogeneousSectionsRespectViewportAndDirection() {
        let viewConfig = PTCollectionViewConfig()
        viewConfig.viewType = .Gird
        viewConfig.rowCount = 2
        viewConfig.itemHeight = 44
        let header = PTSkeletonSupplementaryDescriptor(height: 24,
                                                        content: PTSkeletonItemDescriptor(content: .text(.init(lineCount: .fixed(1)))) )
        let sections = [
            PTSkeletonSectionDescriptor(id: "banner",
                                        itemCountMode: .fixed(1),
                                        layoutOverride: PTCollectionSkeletonLayout(itemHeight: 80, columnCount: 1),
                                        header: header,
                                        defaultItem: PTSkeletonItemDescriptor(content: .imageText)),
            PTSkeletonSectionDescriptor(id: "grid",
                                        itemCountMode: .fixed(6),
                                        layoutOverride: PTCollectionSkeletonLayout(itemHeight: 44, columnCount: 2),
                                        defaultItem: PTSkeletonItemDescriptor(content: .avatarText))
        ]
        let configuration = PTCollectionSkeletonConfiguration(
            layout: PTCollectionSkeletonLayout(contentInsets: .init(top: 4, leading: 8, bottom: 4, trailing: 8)),
            sections: sections)
        let bounds = CGRect(x: 0, y: 0, width: 320, height: 240)
        let ltr = PTCollectionSkeletonLayoutResolver.resolve(bounds: bounds,
                                                              viewConfig: viewConfig,
                                                              configuration: configuration,
                                                              explicitItemCount: nil,
                                                              adjustedContentInset: .zero,
                                                              layoutDirection: .leftToRight)
        let rtl = PTCollectionSkeletonLayoutResolver.resolve(bounds: bounds,
                                                              viewConfig: viewConfig,
                                                              configuration: configuration,
                                                              explicitItemCount: nil,
                                                              adjustedContentInset: .zero,
                                                              layoutDirection: .rightToLeft)

        XCTAssertGreaterThan(ltr.count, 6)
        XCTAssertEqual(ltr.count, rtl.count)
        XCTAssertTrue(ltr.allSatisfy { $0.frame.minX >= 0 && $0.frame.maxX <= bounds.maxX })
        XCTAssertEqual(ltr.first?.frame.minX, rtl.first?.frame.minX)
        XCTAssertNotEqual(ltr.dropFirst().first?.frame.minX, rtl.dropFirst().first?.frame.minX)
    }

    func testDiagnosticsExposeOnlyTokenCountsAndActivityBudget() {
        let list = PTCollectionView(viewConfig: PTCollectionViewConfig())
        let token = list.beginSkeletonSession(configuration: configuration(interaction: .passthrough),
                                              requestToken: PTCollectionSkeletonRequestToken(rawValue: 401))
        let diagnostics = list.skeletonDiagnostics

        XCTAssertEqual(diagnostics.requestToken, token)
        XCTAssertEqual(diagnostics.realSnapshotItemCount, 0)
        XCTAssertLessThanOrEqual(diagnostics.animationActivityCount, diagnostics.animationActivityBudget)
        XCTAssertEqual(diagnostics.requestToken?.description, "skeleton-token-401")
        list.hideSkeleton(requestToken: token)
    }
}
