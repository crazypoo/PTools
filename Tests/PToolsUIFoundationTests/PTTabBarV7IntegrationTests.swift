import UIKit
import XCTest
@testable import ptools

// K-stage contracts. These tests exercise the shared value/layout boundary and
// the real PTTabBarView selection owner; device, visual and Archive evidence is
// intentionally kept outside XCTest and remains Jax-owned.
@MainActor
final class PTTabBarV7IntegrationTests: XCTestCase {
    private func finite(_ rect: CGRect) -> Bool {
        rect.origin.x.isFinite && rect.origin.y.isFinite &&
            rect.width.isFinite && rect.height.isFinite
    }

    private func makeBar(count: Int = 6) -> PTTabBarView {
        let bar = PTTabBarView(frame: CGRect(x: 0, y: 0, width: 390, height: 80))
        let configs = (0..<count).map { index in
            PTTabBarItemConfig(identifier: "k-(index)",
                               title: "Tab (index)",
                               content: PTTabBarImageContent(normal: UIImage()),
                               viewController: UIViewController())
        }
        bar.setup(configs: configs)
        return bar
    }

    private func configuration(for mode: PTTabBarPresentationMode) -> PTTabBarPresentationConfiguration {
        PTTabBarPresentationConfiguration(mode: mode,
                                          isEnabled: mode != .standard,
                                          iconTitlePolicy: mode == .expandingLabel ? .selectedHorizontal : .normalVertical)
    }

    func testAllModesKeepCommittedSelectionAndControllerCount() {
        for mode in PTTabBarPresentationMode.allCases {
            let bar = makeBar()
            bar.presentationConfiguration = configuration(for: mode)
            var callbacks: [Int] = []
            bar.didSelectIndex = { callbacks.append($0) }
            bar.select(1)
            bar.select(4)
            XCTAssertEqual(bar.currentIndex, 4, "mode=\(mode.rawValue)")
            XCTAssertEqual(bar.items.filter(\.isSelectedItem).count, 1, "mode=\(mode.rawValue)")
            XCTAssertEqual(bar.items.count, 6, "mode=\(mode.rawValue)")
            XCTAssertEqual(callbacks, [1, 4], "mode=\(mode.rawValue)")
        }
    }

    func testVetoAndNestedSelectionLeaveLatestCommittedWinner() {
        let bar = makeBar()
        var callbacks: [Int] = []
        bar.shouldSelectIndex = { $0 != 2 }
        bar.didSelectIndex = { index in
            callbacks.append(index)
            if index == 1 { bar.select(3) }
        }
        bar.select(1)
        XCTAssertEqual(bar.currentIndex, 3)
        XCTAssertEqual(callbacks, [1, 3])
        bar.select(2)
        XCTAssertEqual(bar.currentIndex, 3)
        XCTAssertEqual(callbacks, [1, 3])
    }

    func testTwoPresentationLifecyclesRejectCrossInstanceAndStaleTokens() {
        let first = PTTabBarPresentationLifecycle()
        let second = PTTabBarPresentationLifecycle()
        for _ in 0..<100 {
            let firstToken = first.beginInteraction()
            let secondToken = second.beginInteraction()
            XCTAssertTrue(first.accepts(firstToken))
            XCTAssertTrue(second.accepts(secondToken))
            XCTAssertFalse(first.accepts(secondToken))
            first.cancelInteraction()
            second.cancelInteraction()
            XCTAssertFalse(first.accepts(firstToken))
            XCTAssertFalse(second.accepts(secondToken))
        }
        first.uninstall()
        second.uninstall()
        XCTAssertFalse(first.isInstalled)
        XCTAssertFalse(second.isInstalled)
    }

    func testFixedProgressTraceIsDeterministicForAllModes() {
        let base = CGRect(x: 0, y: 0, width: 390, height: 80)
        let selected = CGRect(x: 150, y: 12, width: 64, height: 56)
        let source = CGRect(x: 40, y: 12, width: 56, height: 56)
        let traces = [CGFloat(0), 0.25, 0.5, 0.75, 1].map { progress in
            (
                flip: PTTabBarFlipGeometry.make(progress: progress, selected: true),
                line: PTTabBarElasticLineGeometry.make(bounds: base, selected: selected, progress: progress),
                lens: PTTabBarPresentationGeometry.lensFrame(for: selected, maximumDiameter: 56, progress: progress),
                ink: PTTabBarInkDropGeometry.make(source: source, target: selected, progress: progress),
                spotlight: PTTabBarSpotlightGeometry.make(bounds: base, selected: selected, progress: progress),
                drawer: PTTabBarDrawerCardLayout.make(ids: ["a", "b", "c"], bounds: base, selectedID: "b", lift: 12),
                split: PTTabBarSplitIslandProjection.make(ids: ["a", "b", "c"], bounds: base, selectedID: "b")
            )
        }
        XCTAssertEqual(traces.count, 5)
        for trace in traces {
            XCTAssertTrue(trace.lens.origin.x.isFinite && trace.lens.width.isFinite)
            XCTAssertTrue(trace.ink.neckWidth.isFinite && trace.ink.neckWidth >= 0.5)
            XCTAssertTrue(trace.spotlight.beamWidth.isFinite)
            XCTAssertTrue(trace.drawer.allSatisfy { finite($0.frame) && finite($0.selectedFrame) })
            XCTAssertEqual(trace.split.leftIDs, ["a"])
            XCTAssertEqual(trace.split.rightIDs, ["c"])
        }
        let first = PTTabBarInkDropGeometry.make(source: source, target: selected, progress: 0.5)
        let second = PTTabBarInkDropGeometry.make(source: source, target: selected, progress: 0.5)
        XCTAssertEqual(first, second)
    }

    func testAccessibilityAndRTLValueContractsRemainLogical() {
        let ids = ["home", "discover", "消息", "profile"]
        let snapshot = PTTabBarLayoutSnapshot.make(ids: ids,
                                                   viewport: CGRect(x: 0, y: 0, width: 375, height: 80),
                                                   selectedID: "消息",
                                                   intrinsicWidths: [64, 72, 80, 68],
                                                   minimumHitTarget: 44,
                                                   centeredSelection: true,
                                                   revision: 42)
        XCTAssertEqual(snapshot.slots.map(\.id).sorted(), ids.sorted())
        XCTAssertEqual(snapshot.selectedID, "消息")
        XCTAssertTrue(snapshot.slots.allSatisfy { $0.hitFrame.height >= 44 })
        XCTAssertTrue(snapshot.slots.allSatisfy { $0.id.isEmpty == false })
    }

    func testEffectiveFallbackReasonsAreQueryableForHostConstraints() {
        let configuration = configuration(for: .spotlight)
        let cases: [(PTTabBarPresentationEnvironment, PTTabBarPresentationFallbackReason)] = [
            (PTTabBarPresentationEnvironment(itemCount: 6, availableWidth: 390, requiredWidth: 300, isVerticalRail: true), .verticalRail),
            (PTTabBarPresentationEnvironment(itemCount: 12, availableWidth: 390, requiredWidth: 600, hasOverflowProjection: true), .overflowProjection),
            (PTTabBarPresentationEnvironment(itemCount: 5, availableWidth: 180, requiredWidth: 300), .insufficientWidth),
            (PTTabBarPresentationEnvironment(itemCount: 5, availableWidth: 390, requiredWidth: 300, isMinimized: true), .minimized)
        ]
        for (environment, reason) in cases {
            let effective = PTTabBarEffectivePresentationStyle.resolve(configuration: configuration,
                                                                       environment: environment)
            XCTAssertEqual(effective.effective, .standard)
            XCTAssertEqual(effective.reason, reason)
            XCTAssertEqual(effective.requested, .spotlight)
        }
    }
}
