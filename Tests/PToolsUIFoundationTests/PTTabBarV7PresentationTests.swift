import UIKit
import XCTest
@testable import ptools

@MainActor
final class PTTabBarV7PresentationTests: XCTestCase {
    func testPresentationModesAndUnknownDecodeFallback() throws {
        XCTAssertEqual(PTTabBarPresentationMode.allCases.count, 11)
        XCTAssertEqual(PTTabBarPresentationMode.allCases.first, .standard)

        let unknown = try JSONDecoder().decode(PTTabBarPresentationMode.self,
                                                from: Data(#""future-mode""#.utf8))
        XCTAssertEqual(unknown, .standard)
    }

    func testConfigurationRoundTripAndFiniteClamp() throws {
        var configuration = PTTabBarPresentationConfiguration(
            mode: .expandingLabel,
            isEnabled: true,
            animationDuration: .infinity,
            springStiffness: .nan,
            springDamping: 4,
            minimumHitTarget: 12,
            maximumLift: -.infinity,
            selectedScale: 4
        )
        configuration = configuration.resolved
        XCTAssertEqual(configuration.animationDuration, 0.32)
        XCTAssertEqual(configuration.springStiffness, 260)
        XCTAssertEqual(configuration.springDamping, 1.5)
        XCTAssertEqual(configuration.minimumHitTarget, 44)
        XCTAssertEqual(configuration.maximumLift, 12)
        XCTAssertEqual(configuration.selectedScale, 1.35)

        let data = try JSONEncoder().encode(configuration)
        let decoded = try JSONDecoder().decode(PTTabBarPresentationConfiguration.self, from: data)
        XCTAssertEqual(decoded, configuration)
    }

    func testLayoutSnapshotUsesStableIDsAndNonOverlappingHitSlots() {
        let ids = (0..<12).map { "tab-\($0)" }
        let snapshot = PTTabBarLayoutSnapshot.make(
            ids: ids,
            viewport: CGRect(x: 0, y: 0, width: 320, height: 49),
            selectedID: "tab-6",
            intrinsicWidths: Array(repeating: 44, count: ids.count),
            minimumHitTarget: 44,
            centeredSelection: true,
            revision: 7
        )

        XCTAssertEqual(snapshot.slots.count, ids.count)
        XCTAssertTrue(snapshot.requiresScroll)
        XCTAssertEqual(Set(snapshot.slots.map(\.id)).count, ids.count)
        XCTAssertEqual(snapshot.slot(for: "tab-6")?.order, ids.count / 2)
        XCTAssertTrue(snapshot.slots.allSatisfy {
            $0.modelFrame.origin.x.isFinite && $0.modelFrame.origin.y.isFinite &&
                $0.modelFrame.width.isFinite && $0.modelFrame.height.isFinite &&
                $0.hitFrame.origin.x.isFinite && $0.hitFrame.origin.y.isFinite &&
                $0.hitFrame.width.isFinite && $0.hitFrame.height >= 44
        })

        let ordered = snapshot.slots.sorted { $0.order < $1.order }
        for pair in zip(ordered, ordered.dropFirst()) {
            XCTAssertLessThanOrEqual(pair.0.hitFrame.maxX, pair.1.hitFrame.minX)
        }
    }

    func testEffectiveStyleFallsBackWithoutLosingRequestedValue() {
        let configuration = PTTabBarPresentationConfiguration(mode: .frostedLens, isEnabled: true)
        let environment = PTTabBarPresentationEnvironment(itemCount: 5,
                                                           availableWidth: 375,
                                                           requiredWidth: 220,
                                                           isVerticalRail: true)
        let effective = PTTabBarEffectivePresentationStyle.resolve(configuration: configuration,
                                                                     environment: environment)
        XCTAssertEqual(effective.requested, .frostedLens)
        XCTAssertEqual(effective.effective, .standard)
        XCTAssertEqual(effective.reason, .verticalRail)
        XCTAssertTrue(effective.isFallback)
    }

    func testInjectedClockClampsInvalidDeltaAndProgress() {
        var clock = PTTabBarInteractionClock()
        _ = clock.frame(at: 10, progress: -.infinity)
        let frame = clock.frame(at: .infinity, progress: 2, velocity: .nan)
        XCTAssertEqual(frame.deltaTime, 0)
        XCTAssertEqual(frame.progress, 1)
        XCTAssertEqual(frame.velocity, 0)
    }

    func testLifecycleRejectsStaleInteractionToken() {
        let lifecycle = PTTabBarPresentationLifecycle()
        let first = lifecycle.install()
        let interaction = lifecycle.beginInteraction()
        XCTAssertFalse(lifecycle.accepts(first))
        XCTAssertTrue(lifecycle.accepts(interaction))
        lifecycle.cancelInteraction()
        XCTAssertFalse(lifecycle.accepts(interaction))
        lifecycle.uninstall()
        XCTAssertFalse(lifecycle.isInstalled)
    }

    func testFirstFourPresentationGeometriesStayFiniteAndBounded() {
        let base = CGRect(x: 0, y: 0, width: 320, height: 49)
        let selected = CGRect(x: 132, y: 4, width: 56, height: 41)
        let notch = PTTabBarNotchGeometry.make(base: base, selected: selected, depth: 100, lift: 100)
        XCTAssertLessThanOrEqual(notch.depth, base.height)
        XCTAssertTrue(notch.island.origin.x.isFinite)
        XCTAssertTrue(notch.island.origin.y.isFinite)

        let line = PTTabBarElasticLineGeometry.make(bounds: base, selected: selected, progress: 0.5, velocity: 300)
        XCTAssertEqual(line.start.y, line.end.y)
        XCTAssertGreaterThanOrEqual(line.dotCenter.x, line.start.x)
        XCTAssertLessThanOrEqual(line.dotCenter.x, line.end.x)

        let lens = PTTabBarPresentationGeometry.lensFrame(for: selected, maximumDiameter: 60, progress: 0.5)
        XCTAssertTrue(lens.width.isFinite && lens.height.isFinite)
        XCTAssertLessThanOrEqual(lens.width, selected.width)
        XCTAssertLessThanOrEqual(lens.height, selected.height)
    }

    func testExpandingLabelLayoutAllocatesWidthToSelectedStableID() {
        let ids = ["home", "discover", "message", "favorite", "profile"]
        let snapshot = PTTabBarLayoutSnapshot.make(
            ids: ids,
            viewport: CGRect(x: 0, y: 0, width: 375, height: 49),
            selectedID: "message",
            intrinsicWidths: [44, 44, 112, 44, 44],
            minimumHitTarget: 44,
            centeredSelection: false
        )
        XCTAssertEqual(snapshot.slot(for: "message")?.presentationFrame.width, 112)
        XCTAssertFalse(snapshot.requiresScroll)
        let ordered = snapshot.slots.sorted { $0.order < $1.order }
        for pair in zip(ordered, ordered.dropFirst()) {
            XCTAssertLessThanOrEqual(pair.0.hitFrame.maxX, pair.1.hitFrame.minX)
        }
    }

    func testOrbitProjectionKeepsLogicalIDsUniqueAndCentersSelection() {
        let ids = ["home", "discover", "message", "favorite", "profile"]
        let projection = PTTabBarOrbitProjection.make(ids: ids, selectedID: "favorite")
        XCTAssertEqual(projection.visualOrder.count, ids.count)
        XCTAssertEqual(Set(projection.visualOrder), Set(ids))
        XCTAssertEqual(projection.visualOrder[projection.selectedVisualIndex!], "favorite")
        XCTAssertFalse(projection.isFallback)
    }

    func testFlipDrawerSpotlightAndSplitGeometryAreBounded() {
        let flip = PTTabBarFlipGeometry.make(progress: .nan, selected: true)
        XCTAssertEqual(flip.angle, .pi)
        XCTAssertLessThan(flip.perspective, 0)

        let cards = PTTabBarDrawerCardLayout.make(ids: ["a", "b", "c"],
                                                   bounds: CGRect(x: 0, y: 0, width: 320, height: 49),
                                                   selectedID: "b", lift: 100)
        XCTAssertEqual(cards.filter(\.isSelected).count, 1)
        XCTAssertTrue(cards.allSatisfy { $0.frame.width.isFinite && $0.selectedFrame.origin.y <= $0.frame.origin.y })

        let spotlight = PTTabBarSpotlightGeometry.make(bounds: CGRect(x: 0, y: 0, width: 320, height: 49),
                                                        selected: CGRect(x: 300, y: 0, width: 60, height: 49),
                                                        progress: 2, intensity: 2)
        XCTAssertLessThanOrEqual(spotlight.source.x, 320)
        XCTAssertLessThanOrEqual(spotlight.intensity, 1)

        let split = PTTabBarSplitIslandProjection.make(ids: ["a", "b", "c"],
                                                        bounds: CGRect(x: 0, y: 0, width: 320, height: 49),
                                                        selectedID: "b")
        XCTAssertEqual(split.leftIDs, ["a"])
        XCTAssertEqual(split.rightIDs, ["c"])
        XCTAssertTrue(split.selectedIsland.width.isFinite)
    }

    func testInkDropGeometryHasBoundedNeckAndCanonicalMerge() {
        let source = CGRect(x: 40, y: 10, width: 44, height: 44)
        let target = CGRect(x: 180, y: 10, width: 52, height: 44)
        let frames = [0, 0.25, 0.5, 0.75, 1].map {
            PTTabBarInkDropGeometry.make(source: source, target: target, progress: $0)
        }
        XCTAssertEqual(frames.first?.progress, 0)
        XCTAssertEqual(frames.last?.progress, 1)
        XCTAssertTrue(frames.allSatisfy { $0.neckWidth > 0 && $0.neckWidth.isFinite })
        XCTAssertTrue(frames.last?.isMerged == true)

        let reversed = PTTabBarInkDropGeometry.make(source: target, target: source, progress: 0.5)
        XCTAssertNotEqual(frames[2].sourceCenter, reversed.sourceCenter)
        XCTAssertTrue(reversed.sourceRadius.isFinite && reversed.targetRadius.isFinite)
    }

    func testPresentationTransitionFrameInterpolatesStableFramesAndClampsProgress() {
        let transition = PTTabBarPresentationTransitionFrame(
            sourceID: "home",
            targetID: "profile",
            sourceFrame: CGRect(x: 0, y: 4, width: 44, height: 41),
            targetFrame: CGRect(x: 220, y: 2, width: 72, height: 45),
            progress: 2,
            velocity: .infinity,
            isInteractive: true
        )

        XCTAssertEqual(transition.progress, 1)
        XCTAssertEqual(transition.velocity, 0)
        XCTAssertEqual(transition.frame(at: 0), transition.sourceFrame)
        XCTAssertEqual(transition.frame(at: 0.5),
                       CGRect(x: 110, y: 3, width: 58, height: 43))
        XCTAssertEqual(transition.frame(at: -.infinity), transition.targetFrame)
    }

    func testAllPresentationModesKeepStableLogicalSelectionAndResolveFallbacks() {
        let ids = ["home", "discover", "message", "profile"]

        for mode in PTTabBarPresentationMode.allCases {
            let configuration = PTTabBarPresentationConfiguration(
                mode: mode, isEnabled: mode != .standard)
            let snapshot = PTTabBarLayoutSnapshot.make(
                ids: ids,
                viewport: CGRect(x: 0, y: 0, width: 320, height: 49),
                selectedID: "message",
                intrinsicWidths: Array(repeating: 44, count: ids.count),
                minimumHitTarget: 44,
                centeredSelection: true)
            let effective = PTTabBarEffectivePresentationStyle.resolve(
                configuration: configuration,
                environment: PTTabBarPresentationEnvironment(
                    itemCount: ids.count,
                    availableWidth: 320,
                    requiredWidth: snapshot.contentWidth))

            XCTAssertEqual(snapshot.selectedID, "message", "mode=\(mode)")
            XCTAssertEqual(Set(snapshot.slots.map(\.id)).count, ids.count, "mode=\(mode)")
            XCTAssertEqual(effective.effective, mode, "mode=\(mode)")

            let narrow = PTTabBarEffectivePresentationStyle.resolve(
                configuration: configuration,
                environment: PTTabBarPresentationEnvironment(
                    itemCount: ids.count,
                    availableWidth: 100,
                    requiredWidth: snapshot.contentWidth))
            XCTAssertEqual(narrow.isFallback, mode != .standard, "mode=\(mode)")
        }
    }

    func testTransitionFramesStayFiniteAndContinuousAtDisplayCadence() {
        let transition = PTTabBarPresentationTransitionFrame(
            sourceID: "home",
            targetID: "profile",
            sourceFrame: CGRect(x: 0, y: 4, width: 44, height: 41),
            targetFrame: CGRect(x: 220, y: 2, width: 72, height: 45),
            progress: 0,
            velocity: 0,
            isInteractive: true)
        var previous = transition.frame(at: 0)

        for frameIndex in 1...120 {
            let progress = CGFloat(frameIndex) / 120
            let current = transition.frame(at: progress)
            XCTAssertTrue(current.origin.x.isFinite && current.origin.y.isFinite &&
                          current.width.isFinite && current.height.isFinite)
            XCTAssertLessThanOrEqual(abs(current.midX - previous.midX), 4)
            previous = current
        }

        XCTAssertEqual(previous, transition.targetFrame)
    }

    func testWaterAndViscousPoliciesSwitchWithoutChangingLogicalSelection() {
        let ids = ["home", "discover", "message", "profile"]
        let snapshot = PTTabBarLayoutSnapshot.make(
            ids: ids,
            viewport: CGRect(x: 0, y: 0, width: 320, height: 49),
            selectedID: "discover",
            intrinsicWidths: Array(repeating: 44, count: ids.count),
            minimumHitTarget: 44,
            centeredSelection: true)
        let water = PTTabBarSelectionAnimationConfiguration.water
        let viscous = PTTabBarSelectionAnimationConfiguration.viscous

        XCTAssertEqual(water.resolvedDragPhysicsStyle, .waterDroplet)
        XCTAssertEqual(viscous.resolvedDragPhysicsStyle, .viscous)
        XCTAssertNotEqual(water.fluidConfiguration, viscous.fluidConfiguration)
        XCTAssertEqual(snapshot.selectedID, "discover")
    }
}
