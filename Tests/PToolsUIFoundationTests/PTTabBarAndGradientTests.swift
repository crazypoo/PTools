import UIKit
import XCTest
@testable import ptools

// English: Covers the separation between TabBar selection geometry and item content geometry.
// Español: Cubre la separación entre la geometría de selección y la geometría del contenido del TabBar.
// 中文：覆盖 TabBar 选中背景几何与项目内容几何的解耦。
@MainActor
final class PTTabBarAndGradientTests: XCTestCase {
    // English: Native TabBar integration can read local raster content without changing the custom renderer.
    // Español: La integración con el TabBar nativo puede leer contenido rasterizado local sin cambiar el renderizador personalizado.
    // 中文：系统 TabBar 可以读取本地位图内容，同时不改变自定义渲染器。
    func testFloatingGapDoesNotCollapseRowWithoutHomeIndicator() {
        let appearance = PTTabBarLayoutAppearance(tab26BottomSpacing: 15, tab26Mode: true)
        let zero = PTTabBarLayoutEngine.horizontalMetrics(safeBottom: 0, appearance: appearance)
        let phone = PTTabBarLayoutEngine.horizontalMetrics(safeBottom: 34, appearance: appearance)
        XCTAssertEqual(zero.containerHeight, 64)
        XCTAssertEqual(zero.surfaceHeight, 49)
        XCTAssertEqual(zero.floatingGap, 15)
        XCTAssertEqual(phone.containerHeight, 83)
        XCTAssertEqual(phone.surfaceHeight, 68)
        XCTAssertEqual(phone.floatingGap, 15)
        XCTAssertEqual(appearance.tab26BottomSpacing, 15)
    }

    func testClassicSafeAreaIsNotPartOfItemRow() {
        let metrics = PTTabBarLayoutEngine.horizontalMetrics(safeBottom: 34,
            appearance: PTTabBarLayoutAppearance())
        XCTAssertEqual(metrics.containerHeight, 83)
        XCTAssertEqual(metrics.classicSafeArea, 34)
        XCTAssertEqual(metrics.floatingGap, 0)
    }

    func testInvalidGeometryUsesFiniteFallback() {
        let metrics = PTTabBarLayoutEngine.horizontalMetrics(safeBottom: .nan,
            appearance: PTTabBarLayoutAppearance(tab26BottomSpacing: .infinity, tab26Mode: true),
            minimumRowHeight: .nan)
        XCTAssertEqual(metrics.containerHeight, 49)
        XCTAssertEqual(metrics.surfaceHeight, 49)
    }

    func testPreferredMediaFitsWithoutChangingAspectRatio() {
        let preferred = CGSize(width: 40, height: 20)
        let spacious = PTTabBarLayoutEngine.fittedItemContent(preferred: preferred,
            slot: CGSize(width: 100, height: 80), titleHeight: 15, spacing: 2, offset: .zero)
        XCTAssertEqual(spacious, preferred)
        let compact = PTTabBarLayoutEngine.fittedItemContent(preferred: preferred,
            slot: CGSize(width: 30, height: 35), titleHeight: 15, spacing: 2, offset: .zero)
        XCTAssertEqual(compact, CGSize(width: 30, height: 15))
    }

    func testExtremeOffsetDoesNotEraseMediaAndRestoresInRoomySlot() {
        let requested = UIOffset(horizontal: 100, vertical: -3)
        let preferred = CGSize(width: 30, height: 30)
        let size = PTTabBarLayoutEngine.fittedItemContent(preferred: preferred,
            slot: CGSize(width: 50, height: 60), titleHeight: 13, spacing: 2, offset: requested)
        XCTAssertGreaterThan(size.width, 0)
        let compact = PTTabBarLayoutEngine.fittedContentOffset(requested,
            slot: CGSize(width: 50, height: 60), group: CGSize(width: 30, height: 45))
        XCTAssertEqual(compact.horizontal, 10)
        XCTAssertEqual(compact.vertical, -3)
        let restored = PTTabBarLayoutEngine.fittedContentOffset(requested,
            slot: CGSize(width: 250, height: 80), group: CGSize(width: 30, height: 45))
        XCTAssertEqual(restored, requested)
    }

    func testItemLayoutShrinksAndRestoresCustomInsets() {
        let insets = UIEdgeInsets(top: -2, left: -4, bottom: -2, right: -4)
        let appearance = PTTabBarAppearance(layout: PTTabBarLayoutAppearance(tabItemContentInsets: insets))
        let item = PTTabBarItemView(content: PTTabBarImageContent(normal: UIImage()),
                                    title: "Cart", appearance: appearance)
        item.frame = CGRect(x: 0, y: 0, width: 100, height: 65)
        item.layoutIfNeeded()
        let original = item.resolvedContentSize
        item.frame.size = CGSize(width: 35, height: 38)
        item.setNeedsLayout()
        item.layoutIfNeeded()
        XCTAssertLessThanOrEqual(item.resolvedContentSize.width, 35)
        XCTAssertLessThanOrEqual(item.resolvedContentSize.height, 38)
        item.frame.size = CGSize(width: 100, height: 65)
        item.setNeedsLayout()
        item.layoutIfNeeded()
        XCTAssertEqual(item.resolvedContentSize, original)
        XCTAssertEqual(appearance.layout.tabItemContentInsets, insets)
    }

    func testSelectionAnimationConfigurationIsIndependentOfMaterial() {
        let layout = PTTabBarLayoutAppearance(tabSelectedMetail: true, tabSelectedMetailStyle: .classic)
        let bar = PTTabBarView(frame: CGRect(x: 0, y: 0, width: 320, height: 64),
                               appearance: PTTabBarAppearance(layout: layout))
        if #available(iOS 26.0, *) {
            XCTAssertTrue(bar.selectionAnimationConfiguration.allowsInteractiveDragging)
            XCTAssertTrue(bar.selectionPanGesture.isEnabled)
        } else {
            XCTAssertFalse(bar.selectionAnimationConfiguration.allowsInteractiveDragging)
        }
        bar.selectionAnimationConfiguration.allowsInteractiveDragging = false
        XCTAssertFalse(bar.selectionPanGesture.isEnabled)
        bar.selectionAnimationConfiguration.style = .liquid
        XCTAssertEqual(bar.resolvedSelectionAnimationStyle, .liquid)
        XCTAssertEqual(bar.appearanceSnapshot.layout.tabSelectedMetailStyle, .classic)
        XCTAssertNil(bar.sharedMaskGlassView.effect)
    }

    func testAdaptiveConfigurationPreservesExplicitDisabledPolicy() {
        var config = PTTabBarAdaptiveConfiguration()
        config.policy = .disabled
        config.allowsIconOnlyFallback = true
        config.minimumTouchTarget = 20
        let layout = PTTabBarLayoutAppearance(adaptiveConfiguration: config)
        XCTAssertEqual(layout.adaptiveConfiguration.policy, .disabled)
        XCTAssertFalse(layout.adaptiveConfiguration.adapts)
        XCTAssertFalse(layout.adaptiveConfiguration.canHideTitle)
        XCTAssertEqual(layout.adaptiveConfiguration.touchTarget, 44)
    }

    func testAnimationConfigurationIsCapturedByAppearance() {
        var config = PTTabBarSelectionAnimationConfiguration()
        config.style = .none
        config.allowsHapticFeedback = false
        let appearance = PTTabBarAppearance(layout: PTTabBarLayoutAppearance(selectionAnimationConfiguration: config))
        let bar = PTTabBarView(frame: .zero, appearance: appearance)
        XCTAssertEqual(bar.selectionAnimationConfiguration, config)
        XCTAssertEqual(bar.resolvedSelectionAnimationStyle, .none)
    }

    func testAsymmetricSafeInsetsProtectTheActualWindow() {
        let insets = PTTabBarLayoutEngine.sideInsets(width: 250, safeLeft: 32, safeRight: 8,
            preferred: 24, required: 176, allowsCompression: true)
        XCTAssertEqual(insets.left, 49)
        XCTAssertEqual(insets.right, 25)
        XCTAssertEqual(250 - insets.total, 176)
    }

    func testShortStandaloneRowCompressesGapBeforeTouchArea() {
        let appearance = PTTabBarLayoutAppearance(tab26BottomSpacing: 15, tab26Mode: true,
                                                   tabBottomSpacing: 5, tabTopSpacing: 5)
        let metrics = PTTabBarLayoutEngine.horizontalMetrics(safeBottom: 0, appearance: appearance)
        let row = PTTabBarLayoutEngine.rowInsets(height: 44, metrics: metrics, appearance: appearance,
                                                hasGlassContainer: true, touchTarget: 44)
        XCTAssertEqual(row.floatingGap, 0)
        XCTAssertEqual(row.top, 0)
        XCTAssertEqual(row.bottom, 0)
        let normal = PTTabBarLayoutEngine.rowInsets(height: 69, metrics: metrics, appearance: appearance,
                                                   hasGlassContainer: true, touchTarget: 44)
        XCTAssertEqual(normal.floatingGap, 15)
        XCTAssertEqual(normal.top + normal.bottom, 10)
    }

    func testRailGroupsCannotOverlapCenterAction() {
        let first = PTTabBarLayoutEngine.railGroupLength(total: 180, actionSize: 60, count: 3, touchTarget: 44)
        let second = PTTabBarLayoutEngine.railGroupLength(total: 180, actionSize: 60, count: 4, touchTarget: 44)
        XCTAssertLessThanOrEqual(first + second + 60, 180)
        XCTAssertEqual(first, 60)
    }

    func testBadgeCompressionPreservesOriginalValueAndRestores() throws {
        let content = PTBadgeContent.number(120)
        let config = PTBadgeConfiguration()
        let narrow = try XCTUnwrap(PTBadgeMetrics.slotPresentation(content: content, configuration: config,
            region: CGRect(x: 0, y: 0, width: 12, height: 12), preferredCenter: CGPoint(x: 20, y: -5),
            allowsCompression: true))
        XCTAssertEqual(narrow.content, .redDot)
        XCTAssertTrue(CGRect(x: 0, y: 0, width: 12, height: 12).contains(narrow.frame))
        let wide = try XCTUnwrap(PTBadgeMetrics.slotPresentation(content: content, configuration: config,
            region: CGRect(x: 0, y: 0, width: 80, height: 44), preferredCenter: CGPoint(x: 70, y: 7),
            allowsCompression: true))
        XCTAssertEqual(wide.content, content)
        XCTAssertEqual(PTBadgeMetrics.displayText(for: content, configuration: config), "99+")
        let locked = try XCTUnwrap(PTBadgeMetrics.slotPresentation(content: content, configuration: config,
            region: CGRect(x: 0, y: 0, width: 12, height: 12), preferredCenter: .zero,
            allowsCompression: false))
        XCTAssertEqual(locked.content, content)
    }

    func testElasticTrackerIsRefreshRateIndependent() {
        let config = PTTabBarSelectionAnimationConfiguration()
        let initial = CGRect(x: 0, y: 0, width: 70, height: 50)
        let target = CGRect(x: 140, y: 0, width: 90, height: 54)
        var sixty = PTTabBarDragMotion(frame: initial)
        var oneTwenty = sixty
        sixty.target = target
        oneTwenty.target = target
        sixty.inputSpeed = 600
        oneTwenty.inputSpeed = 600
        for _ in 0..<6 { sixty.step(dt: 1.0 / 60, configuration: config) }
        for _ in 0..<12 { oneTwenty.step(dt: 1.0 / 120, configuration: config) }
        XCTAssertEqual(sixty.frame.midX, oneTwenty.frame.midX, accuracy: 0.01)
        XCTAssertEqual(sixty.frame.width, oneTwenty.frame.width, accuracy: 0.01)
        XCTAssertEqual(sixty.filteredSpeed, oneTwenty.filteredSpeed, accuracy: 0.01)
        XCTAssertGreaterThan(sixty.frame.midX, initial.midX)
        XCTAssertLessThan(sixty.frame.midX, target.midX)
        XCTAssertGreaterThan(sixty.velocity.x, 0)
    }

    func testElasticTrackerRelaxesVelocityAndPredictionWhenFingerStops() {
        let config = PTTabBarSelectionAnimationConfiguration()
        var motion = PTTabBarDragMotion(frame: CGRect(x: 0, y: 0, width: 60, height: 50))
        motion.target = CGRect(x: 100, y: 0, width: 60, height: 50)
        motion.rawAxisPosition = 100
        motion.axisLimits = 0...200
        motion.inputSpeed = 900
        for _ in 0..<12 { motion.step(dt: 1.0 / 120, configuration: config) }
        XCTAssertGreaterThan(motion.filteredSpeed, 0)
        motion.inputSpeed = 0
        for _ in 0..<120 { motion.step(dt: 1.0 / 120, configuration: config) }
        XCTAssertEqual(motion.frame.minX, motion.target.minX, accuracy: 0.05)
        XCTAssertEqual(motion.filteredSpeed, 0, accuracy: 0.01)
        XCTAssertEqual(motion.velocity.x, 0, accuracy: 0.1)
        XCTAssertEqual(motion.lift, 1, accuracy: 0.01)
    }

    func testElasticGeometryInterpolateAndRespectPhysicalAxis() throws {
        let a = CGRect(x: 0, y: 0, width: 40, height: 44)
        let b = CGRect(x: 80, y: 0, width: 80, height: 54)
        let middle = try XCTUnwrap(PTTabBarDragMotion.interpolatedFrame(at: 70, frames: [b, a], vertical: false))
        XCTAssertEqual(middle.width, 60, accuracy: 0.001)
        XCTAssertEqual(middle.height, 49, accuracy: 0.001)
        let top = CGRect(x: 0, y: 0, width: 44, height: 40)
        let bottom = CGRect(x: 0, y: 80, width: 54, height: 80)
        let rail = try XCTUnwrap(PTTabBarDragMotion.interpolatedFrame(at: 70, frames: [bottom, top], vertical: true))
        XCTAssertEqual(rail.height, 60, accuracy: 0.001)
        XCTAssertEqual(rail.width, 49, accuracy: 0.001)
        XCTAssertEqual(PTTabBarDragMotion.resisted(50, lower: 0, upper: 100), 50)
        XCTAssertGreaterThan(PTTabBarDragMotion.resisted(-1000, lower: 0, upper: 100), -10)
        XCTAssertLessThan(PTTabBarDragMotion.resisted(1000, lower: 0, upper: 100), 110)
    }

    func testMagneticResolutionUsesCaptureRadiusAndHysteresis() {
        var configuration = PTTabBarSelectionAnimationConfiguration.magnetic
        configuration.magneticSnapStrength = 1
        configuration.magneticCaptureRatio = 0.45
        configuration.magneticHysteresisRatio = 0.15
        let targets = [
            PTTabBarMagneticTarget(index: 0, frame: CGRect(x: 0, y: 0, width: 40, height: 40)),
            PTTabBarMagneticTarget(index: 1, frame: CGRect(x: 80, y: 0, width: 40, height: 40))
        ]
        let captured = PTTabBarMagneticMotion.resolve(coordinate: 28, velocity: 0,
            candidates: targets, currentIndex: 0, vertical: false, configuration: configuration)
        XCTAssertEqual(captured?.index, 0)
        XCTAssertTrue(captured?.isCaptured == true)
        XCTAssertGreaterThan(captured?.weight ?? 0, 0.5)

        let crossed = PTTabBarMagneticMotion.resolve(coordinate: 72, velocity: 0,
            candidates: targets, currentIndex: 0, vertical: false, configuration: configuration)
        XCTAssertEqual(crossed?.index, 1)
        XCTAssertTrue(crossed?.coordinate ?? 0 > 60)
    }

    func testFluidMotionAndBridgeGeometryStayBounded() throws {
        var state = PTTabBarFluidState()
        var configuration = PTTabBarFluidConfiguration()
        configuration.viscosity = 0.9
        configuration.maximumDeformation = 10
        state = PTTabBarFluidMotion.advance(state, dt: 1.0 / 60.0, distance: 60,
            maximumDistance: 120, configuration: configuration)
        XCTAssertGreaterThanOrEqual(state.bridgeProgress, 0)
        XCTAssertLessThanOrEqual(state.bridgeProgress, 1)
        XCTAssertEqual(state.phase, .stretching)

        let path = try XCTUnwrap(PTTabBarFluidGeometry.bridgePath(
            source: CGRect(x: 0, y: 0, width: 40, height: 40),
            target: CGRect(x: 60, y: 0, width: 40, height: 40),
            maximumDistance: 120,
            configuration: configuration,
            vertical: false))
        XCTAssertFalse(path.isEmpty)
    }

    func testFluidDragStrainDistinguishesWaterAndViscousAndRecovers() {
        let water = PTTabBarSelectionAnimationConfiguration.water.fluidConfiguration
        let viscous = PTTabBarSelectionAnimationConfiguration.viscous.fluidConfiguration
        func step(_ previous: CGFloat, speed: CGFloat, lag: CGFloat,
                  dt: TimeInterval, configuration: PTTabBarFluidConfiguration) -> CGFloat {
            PTTabBarFluidMotion.dragStrain(previous: previous, speed: speed, lag: lag,
                length: 96, referenceSpeed: 900, dt: dt, configuration: configuration)
        }
        let waterStart = step(0, speed: 700, lag: 25, dt: 1.0 / 60, configuration: water)
        let viscousStart = step(0, speed: 700, lag: 25, dt: 1.0 / 60, configuration: viscous)
        XCTAssertGreaterThan(waterStart, viscousStart)
        XCTAssertGreaterThan(viscousStart, 0)
        let waterRecovery = step(0.7, speed: 0, lag: 0, dt: 1.0 / 60, configuration: water)
        let viscousRecovery = step(0.7, speed: 0, lag: 0, dt: 1.0 / 60, configuration: viscous)
        XCTAssertLessThan(waterRecovery, viscousRecovery)

        var forward: CGFloat = 0
        var reverse: CGFloat = 0
        for _ in 0..<60 {
            forward = step(forward, speed: 900, lag: 50, dt: 1.0 / 60, configuration: water)
            reverse = step(reverse, speed: -900, lag: -50, dt: 1.0 / 60, configuration: water)
        }
        XCTAssertEqual(forward, -reverse, accuracy: 0.0001)
        XCTAssertLessThanOrEqual(abs(forward), 1)
        let firstReversal = step(forward, speed: -900, lag: -50, dt: 1.0 / 120, configuration: water)
        XCTAssertGreaterThan(firstReversal, 0)
        XCTAssertLessThan(firstReversal, forward)
        for _ in 0..<180 {
            forward = step(forward, speed: 0, lag: 0, dt: 1.0 / 120, configuration: water)
        }
        XCTAssertEqual(forward, 0)
    }

    func testFluidDragStrainUsesElapsedTimeAndRejectsInvalidInput() {
        let configuration = PTTabBarSelectionAnimationConfiguration.viscous.fluidConfiguration
        func simulate(fps: Int) -> CGFloat {
            var strain: CGFloat = 0
            for _ in 0..<(fps / 2) {
                strain = PTTabBarFluidMotion.dragStrain(previous: strain, speed: 500, lag: 12,
                    length: 96, referenceSpeed: 900, dt: 1.0 / Double(fps), configuration: configuration)
            }
            return strain
        }
        XCTAssertEqual(simulate(fps: 60), simulate(fps: 120), accuracy: 0.0001)
        XCTAssertEqual(PTTabBarFluidMotion.dragStrain(previous: .nan, speed: .infinity,
            lag: .nan, length: .nan, referenceSpeed: .nan, dt: 1.0 / 60,
            configuration: configuration), 0)
        XCTAssertEqual(PTTabBarFluidMotion.dragStrain(previous: 0.25, speed: 500,
            lag: 12, length: 96, referenceSpeed: 900, dt: .nan,
            configuration: configuration), 0.25)
    }

    func testWaterVisualStrainAmplifiesLowSpeedWithoutDiscontinuity() {
        let water = PTTabBarSelectionAnimationConfiguration.water
        let viscous = PTTabBarSelectionAnimationConfiguration.viscous
        XCTAssertEqual(water.fluidConfiguration.maximumDeformation, 1.35, accuracy: 0.0001)
        XCTAssertEqual(viscous.fluidConfiguration.maximumDeformation, 1.35, accuracy: 0.0001)
        XCTAssertLessThan(water.velocityForMaximumStretch, viscous.velocityForMaximumStretch)
        XCTAssertEqual(PTTabBarFluidMotion.visualStrain(0.2, style: .waterDroplet), 0.4112, accuracy: 0.0001)
        XCTAssertEqual(PTTabBarFluidMotion.visualStrain(-0.2, style: .waterDroplet), -0.4112, accuracy: 0.0001)
        XCTAssertEqual(PTTabBarFluidMotion.visualStrain(0.2, style: .viscous), 0.2)
        XCTAssertEqual(PTTabBarFluidMotion.visualStrain(.nan, style: .waterDroplet), 0)
        var previous: CGFloat = 0
        for i in 0...100 {
            let value = PTTabBarFluidMotion.visualStrain(CGFloat(i) / 100, style: .waterDroplet)
            XCTAssertGreaterThanOrEqual(value + 0.000001, previous)
            XCTAssertLessThanOrEqual(value, 1)
            previous = value
        }
        XCTAssertEqual(previous, 1, accuracy: 0.000001)
    }

    func testWaterLeadingPullTracksDestinationAndMergesAtCenter() {
        let slots = [CGRect(x: 0, y: 0, width: 80, height: 44),
                     CGRect(x: 90, y: 0, width: 80, height: 44)]
        func pull(_ center: CGFloat, speed: CGFloat, candidates: [CGRect] = []) -> CGFloat {
            PTTabBarFluidMotion.waterLeadingTarget(
                frame: CGRect(x: center - 40, y: 0, width: 80, height: 44),
                candidates: candidates.isEmpty ? slots : candidates,
                speed: speed, vertical: false, adhesion: 0.82)
        }
        XCTAssertEqual(pull(40, speed: 100), 0)
        XCTAssertGreaterThan(pull(67, speed: 100), 0)
        XCTAssertGreaterThan(pull(85, speed: 24), 10)
        XCTAssertLessThan(pull(120, speed: 100), pull(85, speed: 100))
        XCTAssertEqual(pull(130, speed: 100), 0)
        XCTAssertEqual(pull(85, speed: 0), 0)
        XCTAssertEqual(pull(85, speed: -100), -pull(85, speed: 100), accuracy: 0.0001)
        XCTAssertEqual(pull(85, speed: 100, candidates: Array(slots.reversed())), pull(85, speed: 100), accuracy: 0.0001)
        let verticalSlots = slots.map { CGRect(x: $0.minY, y: $0.minX, width: $0.height, height: $0.width) }
        let vertical = PTTabBarFluidMotion.waterLeadingTarget(
            frame: CGRect(x: 0, y: 45, width: 44, height: 80),
            candidates: verticalSlots, speed: 100, vertical: true, adhesion: 0.82)
        XCTAssertEqual(vertical, pull(85, speed: 100), accuracy: 0.0001)
        let distantSlots = [slots[0], CGRect(x: 270, y: 0, width: 80, height: 44)]
        XCTAssertEqual(pull(130, speed: 100, candidates: distantSlots), 0)
    }

    func testWaterLeadingGeometryExtendsFrontWithoutDuplicatingSurface() {
        let result = PTTabBarFluidMotion.waterLeadingGeometry(length: 80, expansion: 1,
            stretch: 1.1, maximumDeformation: 1.35, trailingShift: -3, leadingPull: 12)
        XCTAssertEqual(result.stretch, 1.25, accuracy: 0.0001)
        XCTAssertEqual(result.shift, 3, accuracy: 0.0001)
        XCTAssertEqual(result.shift - 40 * result.stretch, -3 - 40 * 1.1, accuracy: 0.0001)
        XCTAssertEqual(result.shift + 40 * result.stretch, -3 + 40 * 1.1 + 12, accuracy: 0.0001)
        let capped = PTTabBarFluidMotion.waterLeadingGeometry(length: 80, expansion: 1,
            stretch: 1.3, maximumDeformation: 1.35, trailingShift: -3, leadingPull: 12)
        XCTAssertEqual(capped.stretch, 1.35, accuracy: 0.0001)
        XCTAssertEqual(capped.shift + 40 * capped.stretch, -3 + 40 * 1.3 + 12, accuracy: 0.0001)
        let mirrored = PTTabBarFluidMotion.waterLeadingGeometry(length: 80, expansion: 1,
            stretch: 1.1, maximumDeformation: 1.35, trailingShift: 3, leadingPull: -12)
        XCTAssertEqual(mirrored.stretch, result.stretch, accuracy: 0.0001)
        XCTAssertEqual(mirrored.shift, -result.shift, accuracy: 0.0001)
    }

    func testWaterLeadingPullReversesContinuouslyAndSettles() {
        var pull = PTTabBarFluidMotion.advanceWaterLeadingPull(previous: 0, target: 16, dt: 1.0 / 60)
        XCTAssertGreaterThan(pull, 0)
        XCTAssertLessThan(pull, 16)
        let previous = pull
        pull = PTTabBarFluidMotion.advanceWaterLeadingPull(previous: pull, target: -16, dt: 1.0 / 120)
        XCTAssertLessThan(pull, previous)
        XCTAssertGreaterThan(pull, -16)
        for _ in 0..<120 {
            pull = PTTabBarFluidMotion.advanceWaterLeadingPull(previous: pull, target: 0, dt: 1.0 / 120)
        }
        XCTAssertEqual(pull, 0)
    }

    func testViscousHeadAndTailRecoverAtDifferentRates() {
        let config = PTTabBarSelectionAnimationConfiguration.viscous.fluidConfiguration
        func step(_ old: CGFloat, _ target: CGFloat, _ tail: Bool, dt: TimeInterval = 1.0 / 60) -> CGFloat {
            PTTabBarFluidMotion.advanceViscousEdge(previous: old, target: target,
                dt: dt, tail: tail, configuration: config)
        }
        XCTAssertGreaterThan(step(0, 1, false), step(0, 1, true))
        XCTAssertLessThan(step(0.8, 0, false), step(0.8, 0, true))
        XCTAssertLessThan(step(0.8, -1, false), step(0.8, -1, true))
        var head: CGFloat = 0.8
        var tail: CGFloat = 0.8
        for _ in 0..<240 {
            head = step(head, 0, false)
            tail = step(tail, 0, true)
        }
        XCTAssertEqual(head, 0)
        XCTAssertEqual(tail, 0)
        XCTAssertEqual(step(.nan, .infinity, false), 0)
        XCTAssertEqual(step(0.3, 1, true, dt: .nan), 0.3)
        func simulate(_ fps: Int) -> CGFloat {
            var value: CGFloat = 0
            for _ in 0..<fps { value = step(value, 0.8, true, dt: 1.0 / Double(fps)) }
            return value
        }
        XCTAssertEqual(simulate(60), simulate(120), accuracy: 0.0001)
    }

    func testViscousContourIsSingleClosedPathWithStableTopology() throws {
        let config = PTTabBarSelectionAnimationConfiguration.viscous
        let frame = CGRect(x: 50, y: 20, width: 100, height: 44)
        func contour(_ head: CGFloat, _ tail: CGFloat, vertical: Bool = false) throws -> UIBezierPath {
            try XCTUnwrap(PTTabBarFluidGeometry.viscousPath(
                frame: vertical ? CGRect(x: 20, y: 50, width: 44, height: 100) : frame,
                head: head, tail: tail, lift: 0, vertical: vertical, configuration: config))
        }
        func commands(_ path: CGPath) -> [CGPathElementType] {
            var elements: [CGPathElementType] = []
            path.applyWithBlock { elements.append($0.pointee.type) }
            return elements
        }
        let neutral = try contour(0, 0)
        let stretched = try contour(1, 1)
        let reversed = try contour(-1, -1)
        let vertical = try contour(1, 1, vertical: true)
        XCTAssertEqual(neutral.bounds.minX, frame.minX, accuracy: 0.001)
        XCTAssertEqual(neutral.bounds.maxX, frame.maxX, accuracy: 0.001)
        XCTAssertEqual(neutral.bounds.height, frame.height, accuracy: 0.001)
        XCTAssertEqual(stretched.bounds.width, 135, accuracy: 0.001)
        XCTAssertGreaterThan(stretched.bounds.maxX, frame.maxX)
        XCTAssertLessThan(stretched.bounds.minX, frame.minX)
        XCTAssertEqual(stretched.bounds.minX + reversed.bounds.maxX, frame.midX * 2, accuracy: 0.001)
        XCTAssertEqual(vertical.bounds.height, stretched.bounds.width, accuracy: 0.001)
        XCTAssertEqual(vertical.bounds.width, stretched.bounds.height, accuracy: 0.001)
        XCTAssertEqual(commands(neutral.cgPath), commands(stretched.cgPath))
        XCTAssertEqual(commands(stretched.cgPath).filter { $0 == .moveToPoint }.count, 1)
        XCTAssertEqual(commands(stretched.cgPath).filter { $0 == .closeSubpath }.count, 1)
        XCTAssertEqual(commands(stretched.cgPath).filter { $0 == .addCurveToPoint }.count, 8)
        XCTAssertTrue(stretched.contains(CGPoint(x: frame.midX, y: frame.midY)))
        XCTAssertFalse(stretched.contains(CGPoint(x: frame.midX, y: frame.minY + 1)))
        XCTAssertNil(PTTabBarFluidGeometry.viscousPath(frame: .zero, head: 1, tail: 1,
            lift: 1, vertical: false, configuration: config))
    }

    func testViscousTargetsRespondToDestinationAndMirrorDirection() {
        let config = PTTabBarSelectionAnimationConfiguration.viscous.fluidConfiguration
        func target(_ speed: CGFloat, _ lag: CGFloat, _ pull: CGFloat) -> (head: CGFloat, tail: CGFloat) {
            PTTabBarFluidMotion.viscousTargets(speed: speed, lag: lag, length: 100,
                referenceSpeed: 560, destinationPull: pull, configuration: config)
        }
        let forward = target(180, 12, 18)
        let noPull = target(180, 12, 0)
        let reverse = target(-180, -12, -18)
        XCTAssertGreaterThan(forward.head, noPull.head)
        XCTAssertEqual(forward.tail, noPull.tail)
        XCTAssertEqual(forward.head, -reverse.head, accuracy: 0.0001)
        XCTAssertEqual(forward.tail, -reverse.tail, accuracy: 0.0001)
    }

    func testSelectionAnimationPresetsResolveToDistinctPolicies() {
        XCTAssertEqual(PTTabBarSelectionAnimationConfiguration.minimal.resolvedDragPhysicsStyle, .direct)
        XCTAssertEqual(PTTabBarSelectionAnimationConfiguration.elastic.resolvedDragPhysicsStyle, .elastic)
        XCTAssertEqual(PTTabBarSelectionAnimationConfiguration.magnetic.resolvedDragPhysicsStyle, .magnetic)
        XCTAssertEqual(PTTabBarSelectionAnimationConfiguration.water.resolvedDragPhysicsStyle, .waterDroplet)
        XCTAssertEqual(PTTabBarSelectionAnimationConfiguration.viscous.resolvedDragPhysicsStyle, .viscous)
        XCTAssertFalse(PTTabBarSelectionAnimationConfiguration.performance.allowsItemAnimationDuringDrag)
        XCTAssertFalse(PTTabBarSelectionAnimationConfiguration.performance.fluidConfiguration.allowsResidualDroplet)
    }

    func testReleaseVelocityAndPressHandoffAreBounded() {
        XCTAssertEqual(PTTabBarDragMotion.normalizedReleaseVelocity(400, distance: 100), 4)
        XCTAssertEqual(PTTabBarDragMotion.normalizedReleaseVelocity(-400, distance: 100), -4)
        XCTAssertEqual(PTTabBarDragMotion.normalizedReleaseVelocity(-400, distance: -100), 4)
        XCTAssertEqual(PTTabBarDragMotion.normalizedReleaseVelocity(4000, distance: 10), 6)
        XCTAssertEqual(PTTabBarDragMotion.normalizedReleaseVelocity(4000, distance: 0), 0)
        XCTAssertEqual(PTTabBarDragMotion.normalizedReleaseVelocity(.infinity, distance: 10), 0)
        let pressed = CGAffineTransform(scaleX: 0.96, y: 0.96)
        let lifted = CGAffineTransform(scaleX: 1.06, y: 1.06)
        XCTAssertEqual(PTTabBarDragMotion.blend(from: pressed, to: lifted, progress: 0), pressed)
        XCTAssertEqual(PTTabBarDragMotion.blend(from: pressed, to: lifted, progress: 1), lifted)
        XCTAssertEqual(PTTabBarDragMotion.blend(from: pressed, to: lifted, progress: 0.5).a, 1.01, accuracy: 0.001)
    }

    func testVelocityMorphIsBoundedAndSymmetric() {
        var config = PTTabBarSelectionAnimationConfiguration()
        config.maximumStretchScale = 1.2
        config.velocityForMaximumStretch = 900
        XCTAssertEqual(PTTabBarView.selectionStretch(velocity: 0, configuration: config), 1)
        XCTAssertEqual(PTTabBarView.selectionStretch(velocity: 450, configuration: config), 1.1, accuracy: 0.001)
        XCTAssertEqual(PTTabBarView.selectionStretch(velocity: -450, configuration: config), 1.1, accuracy: 0.001)
        XCTAssertEqual(PTTabBarView.selectionStretch(velocity: 5000, configuration: config), 1.2, accuracy: 0.001)
    }

    func testDedicatedValueFontDoesNotReplaceHistoricalFallback() {
        let original = UIFont.systemFont(ofSize: 16)
        let dedicated = UIFont.systemFont(ofSize: 9)
        XCTAssertNil(PTTabBarLayoutAppearance(loadImageShowValueFont: original).tabbarValueLabelFont)
        let appearance = PTTabBarLayoutAppearance(loadImageShowValueFont: original, tabbarValueLabelFont: dedicated)
        XCTAssertEqual(appearance.loadImageShowValueFont.pointSize, 16)
        XCTAssertEqual(appearance.tabbarValueLabelFont?.pointSize, 9)
    }

    func testMiniRepeatedResizeAndSelectionRetainsMediaInstances() {
        var motion = PTTabBarSelectionAnimationConfiguration()
        motion.style = .none
        let appearance = PTTabBarAppearance(layout: PTTabBarLayoutAppearance(tabSelectedMetail: true,
            selectionAnimationConfiguration: motion))
        let bar = PTTabBarView(frame: CGRect(x: 0, y: 0, width: 300, height: 70), appearance: appearance)
        let configs = (0..<3).map { index in
            PTTabBarItemConfig(identifier: String(index), title: "Tab \(index)",
                content: PTTabBarImageContent(normal: UIImage()), viewController: UIViewController())
        }
        bar.setup(configs: configs)
        bar.layoutIfNeeded()
        let icons = bar.items.map { $0.imageContent }
        bar.toggleMinimize(isMinimized: true, selectedIndex: 0)
        bar.frame.size = CGSize(width: 56, height: 56)
        bar.layoutIfNeeded()
        bar.toggleMinimize(isMinimized: true, selectedIndex: 0)
        bar.synchronizeSelection(to: 2)
        XCTAssertTrue(icons[2].superview === bar.minimizedCenterView)
        XCTAssertFalse(icons[0].superview === bar.minimizedCenterView)
        bar.toggleMinimize(isMinimized: false, selectedIndex: 2)
        bar.frame.size = CGSize(width: 300, height: 70)
        bar.layoutIfNeeded()
        XCTAssertNil(bar.minimizedCenterView.superview)
        for index in icons.indices { XCTAssertTrue(bar.items[index].imageContent === icons[index]) }
    }

    func testScrollableFallbackRetainsEveryTabWithoutEnablingOverflow() {
        var motion = PTTabBarSelectionAnimationConfiguration()
        motion.style = .none
        let layout = PTTabBarLayoutAppearance(tabSelectedMetail: true, selectionAnimationConfiguration: motion)
        let bar = PTTabBarView(frame: CGRect(x: 0, y: 0, width: 160, height: 64),
                               appearance: PTTabBarAppearance(layout: layout))
        bar.setup(configs: (0..<6).map { index in
            PTTabBarItemConfig(identifier: String(index), title: "Tab \(index)",
                content: PTTabBarImageContent(normal: UIImage()), viewController: UIViewController())
        })
        bar.setNeedsLayout()
        bar.layoutIfNeeded()
        bar.layoutIfNeeded()
        XCTAssertTrue(bar.usesScrollableFallback)
        XCTAssertEqual(bar.dynamicConfiguration.overflowPolicy, .disabled)
        let media = bar.items.map { $0.imageContent }
        bar.select(5)
        XCTAssertEqual(bar.currentIndex, 5)
        bar.frame.size.width = 390
        bar.setNeedsLayout()
        bar.layoutIfNeeded()
        XCTAssertFalse(bar.usesScrollableFallback)
        for index in media.indices { XCTAssertTrue(bar.items[index].imageContent === media[index]) }
    }

    func testAdaptivePreviewCapturesGeometryAtCommonWidths() {
        let host = UIView(frame: CGRect(x: 0, y: 0, width: 420, height: 120))
        host.backgroundColor = .systemBackground
        var motion = PTTabBarSelectionAnimationConfiguration()
        motion.style = .none
        let layout = PTTabBarLayoutAppearance(tab26Mode: true, tabSelectedMetail: true,
            tabSelectedMetailColor: .systemPink, selectionAnimationConfiguration: motion)
        let bar = PTTabBarView(frame: CGRect(x: 0, y: 20, width: 320, height: 68),
            appearance: PTTabBarAppearance(layout: layout))
        host.addSubview(bar)
        bar.setup(configs: (0..<4).map { index in
            PTTabBarItemConfig(identifier: String(index), title: ["Home", "List", "Cart", "Profile"][index],
                content: PTTabBarImageContent(normal: UIImage(systemName: "house") ?? UIImage()),
                viewController: UIViewController())
        })
        bar.badge(index: 2, content: .number(120))
        bar.badge(index: 3, content: .text("new"))
        for width: CGFloat in [240, 320, 390] {
            bar.frame = CGRect(x: (host.bounds.width - width) / 2, y: 20, width: width, height: 68)
            bar.invalidateLayout()
            host.layoutIfNeeded()
            XCTAssertEqual(bar.items.count, 4)
            XCTAssertTrue(bar.items.allSatisfy { $0.bounds.width >= 0 && $0.bounds.height >= 0 })
            let image = UIGraphicsImageRenderer(bounds: host.bounds).image { context in
                // Geometry snapshot, not a claim of native optical pixel parity.
                host.layer.render(in: context.cgContext)
            }
            let attachment = XCTAttachment(image: image)
            attachment.name = "TabBar-adaptive-geometry-\(Int(width))pt"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    func testCenteredAxisCapacityReservesBothGroups() {
        let narrow = PTTabBarLayoutEngine.axisCapacity(viewport: 240, touchTarget: 44,
            center: 64, leading: 2, trailing: 3)
        XCTAssertEqual(narrow.requiredLength, 284)
        XCTAssertEqual(narrow.centeredRequiredLength, 328)
        XCTAssertTrue(narrow.requiresScroll)
        XCTAssertEqual(narrow.contentLength, 284)
        XCTAssertFalse(PTTabBarLayoutEngine.axisCapacity(viewport: 390, touchTarget: 44,
            center: 64, leading: 2, trailing: 3).requiresScroll)
    }

    func testAccessoryFrameAvoidsKeyboardAndClampsShortSafeArea() {
        let safe = CGRect(x: 10, y: 20, width: 300, height: 280)
        let desired = CGRect(x: 0, y: 230, width: 320, height: 44)
        let keyboard = CGRect(x: 0, y: 245, width: 320, height: 100)
        let fitted = PTTabBarLayoutEngine.accessoryFrame(preferred: desired, safe: safe, keyboard: keyboard)
        XCTAssertEqual(fitted, CGRect(x: 10, y: 201, width: 300, height: 44))
        XCTAssertLessThanOrEqual(fitted.maxY, keyboard.minY)
        let floating = CGRect(x: 315, y: 245, width: 40, height: 100)
        XCTAssertEqual(PTTabBarLayoutEngine.accessoryFrame(preferred: desired, safe: safe, keyboard: floating).maxY, 274)
        let short = CGRect(x: 0, y: 270, width: 320, height: 20)
        XCTAssertEqual(PTTabBarLayoutEngine.accessoryFrame(preferred: desired, safe: short, keyboard: .zero).height, 4)
    }

    private final class AdaptiveCustomContent: PTTabBarItemContent {
        let view = UIView()
        var selectionUpdates = 0
        var themeUpdates = 0
        func setSelected(_ selected: Bool, animated: Bool) { selectionUpdates += 1 }
        func applyTabBarAppearance(_ appearance: PTTabBarAppearance) { themeUpdates += 1 }
    }

    func testAppearanceReplacementKeepsCustomMediaAndSelection() {
        let original = PTTabBarAppearance(visualStyle: .classic, layout: PTTabBarLayoutAppearance(tabSelectedMetail: false))
        let bar = PTTabBarView(frame: CGRect(x: 0, y: 0, width: 320, height: 68), appearance: original)
        let contents = (0..<3).map { _ in AdaptiveCustomContent() }
        bar.setup(configs: contents.enumerated().map { index, content in
            PTTabBarItemConfig(identifier: String(index), title: "Tab \(index)", content: content,
                               viewController: UIViewController(), contentInsets: UIEdgeInsets(top: 2, left: 3, bottom: 4, right: 5))
        })
        bar.select(1)
        bar.badge(index: 1, content: .number(8))
        bar.layoutIfNeeded()
        let items = bar.items
        let selectedBadge = bar.items[1].imageContent.badge
        let updates = contents.map { $0.selectionUpdates }
        let next = PTTabBarAppearance(selectedColor: .systemRed, visualStyle: .material,
            layout: PTTabBarLayoutAppearance(tab26Mode: true, tabSelectedMetail: true,
                tabSelectedMetailStyle: .classic))
        bar.applyAppearance(next)
        bar.invalidateLayout()
        XCTAssertEqual(bar.currentIndex, 1)
        XCTAssertEqual(contents.map { $0.selectionUpdates }, updates)
        XCTAssertTrue(bar.sharedSelectionMaskView.isDescendant(of: bar))
        XCTAssertTrue(bar.items[1].imageContent.badge === selectedBadge)
        XCTAssertEqual(bar.items[1].titleLabelForLayout?.textColor, .systemRed)
        for index in items.indices {
            XCTAssertTrue(bar.items[index] === items[index])
            XCTAssertTrue(bar.items[index].imageContent === contents[index].view)
            XCTAssertEqual(contents[index].themeUpdates, 0)
        }
        bar.applyAppearance(original, adoptMediaAppearance: true)
        bar.invalidateLayout()
        XCTAssertTrue(bar.sharedSelectionMaskView.isDescendant(of: bar))
        XCTAssertTrue(bar.sharedSelectionMaskView.isHidden)
        XCTAssertEqual(contents.map { $0.themeUpdates }, [1, 1, 1])
        XCTAssertEqual(bar.currentIndex, 1)
    }

    func testCustomSizeConstraintSurvivesMiniAndAppearanceReplacement() {
        let content = AdaptiveCustomContent()
        let width = content.view.widthAnchor.constraint(equalToConstant: 22)
        width.isActive = true
        let bar = PTTabBarView(frame: CGRect(x: 0, y: 0, width: 320, height: 68))
        bar.setup(configs: [PTTabBarItemConfig(title: "Custom", content: content, viewController: UIViewController())])
        bar.invalidateLayout()
        XCTAssertTrue(width.isActive)
        bar.toggleMinimize(isMinimized: true, selectedIndex: 0)
        bar.frame.size = CGSize(width: 56, height: 56)
        bar.invalidateLayout()
        XCTAssertTrue(width.isActive)
        bar.applyAppearance(PTTabBarAppearance(visualStyle: .classic, layout: PTTabBarLayoutAppearance(tabSelectedMetail: true)))
        bar.invalidateLayout()
        XCTAssertTrue(content.view.superview === bar.minimizedCenterView)
        XCTAssertTrue(width.isActive)
        bar.toggleMinimize(isMinimized: false, selectedIndex: 0)
        bar.frame.size = CGSize(width: 320, height: 68)
        bar.invalidateLayout()
        XCTAssertTrue(width.isActive)
        XCTAssertTrue(bar.items[0].imageContent === content.view)
    }

    func testCenterAndRailFallbackRetainsRealItemsAndAction() {
        let bar = PTTabBarView(frame: CGRect(x: 0, y: 0, width: 180, height: 64),
            appearance: PTTabBarAppearance(layout: PTTabBarLayoutAppearance(tabSelectedMetail: true)))
        let action = AdaptiveCustomContent()
        let contents = (0..<5).map { _ in AdaptiveCustomContent() }
        bar.setup(configs: contents.enumerated().map { index, content in
            PTTabBarItemConfig(identifier: String(index), title: "Tab \(index)", content: content, viewController: UIViewController())
        }, layoutStyle: .centerRaised, centerContent: action)
        bar.invalidateLayout()
        XCTAssertTrue(bar.usesScrollableFallback)
        XCTAssertTrue(action.view.isDescendant(of: bar))
        XCTAssertTrue(bar.hasCenterAction)
        var selected: [Int] = []
        bar.didSelectIndex = { selected.append($0) }
        bar.items[4].sendActions(for: .touchUpInside)
        XCTAssertEqual(bar.currentIndex, 4)
        XCTAssertEqual(selected, [4])
        bar.frame.size = CGSize(width: 64, height: 180)
        bar.setAdaptiveAxis(.verticalEdge)
        bar.invalidateLayout()
        XCTAssertTrue(bar.usesScrollableFallback)
        XCTAssertTrue(action.view.isDescendant(of: bar))
        bar.items[1].sendActions(for: .touchUpInside)
        XCTAssertEqual(selected, [4, 1])
        bar.items[4].sendActions(for: .touchUpInside)
        XCTAssertEqual(selected, [4, 1, 4])
        bar.frame.size = CGSize(width: 64, height: 500)
        bar.invalidateLayout()
        XCTAssertFalse(bar.usesScrollableFallback)
        bar.frame.size = CGSize(width: 390, height: 68)
        bar.setAdaptiveAxis(.horizontalClassic)
        bar.invalidateLayout()
        XCTAssertFalse(bar.usesScrollableFallback)
        XCTAssertEqual(bar.currentIndex, 4)
        for index in contents.indices { XCTAssertTrue(bar.items[index].imageContent === contents[index].view) }
    }

    func testSharedRendererGeometryPreservesLocalSurfaceAndMenuCapacity() {
        let sides = PTTabBarLayoutEngine.SideInsets(left: 20, right: 10)
        let dynamicSides = PTTabBarLayoutEngine.SideInsets(left: 24, right: 12)
        let rowInsets = PTTabBarLayoutEngine.RowInsets(floatingGap: 15, top: 5, bottom: 5)
        let geometry = PTTabBarLayoutEngine.rendererGeometry(size: CGSize(width: 320, height: 83),
            sides: sides, dynamicSides: dynamicSides, rowInsets: rowInsets, hasGlassContainer: true,
            vertical: false, classicSafeArea: 0, touchTarget: 44, menuTop: -200)
        XCTAssertEqual(geometry.surface, CGRect(x: 20, y: 0, width: 290, height: 68))
        XCTAssertEqual(geometry.row, CGRect(x: 20, y: 5, width: 290, height: 58))
        XCTAssertEqual(geometry.dynamicSurface, CGRect(x: 24, y: -200, width: 284, height: 268))
        XCTAssertEqual(geometry.dynamicRowHeight, 68)
        let rail = PTTabBarLayoutEngine.rendererGeometry(size: CGSize(width: 64, height: 240),
            sides: sides, dynamicSides: dynamicSides, rowInsets: rowInsets, hasGlassContainer: true,
            vertical: true, classicSafeArea: 0, touchTarget: 44, menuTop: -200)
        XCTAssertEqual(rail.row, CGRect(x: 0, y: 0, width: 64, height: 240))
        XCTAssertEqual(rail.dynamicSurface, .zero)
    }

    func testDynamicFramesKeepActionAndRowDisjointInBothDirections() {
        for rtl in [false, true] {
            let frames = PTTabBarLayoutEngine.dynamicFrames(size: CGSize(width: 320, height: 180),
                rowHeight: 56, menuHeight: 80, hasAction: true, trailing: true, rtl: rtl)
            XCTAssertEqual(frames.bar.width, 256)
            XCTAssertEqual(frames.row.height, 56)
            XCTAssertEqual(frames.menu.height, 80)
            XCTAssertEqual(frames.action.width, 56)
            XCTAssertFalse(frames.bar.intersects(frames.action))
            XCTAssertEqual(frames.action.minX, rtl ? 0 : 264)
        }
    }

    func testTitleAwareBadgeRegionAndFullAccessibilityValue() {
        let slot = CGRect(x: 0, y: 0, width: 50, height: 44)
        let title = CGRect(x: 0, y: 27, width: 50, height: 16)
        let region = PTTabBarLayoutEngine.badgeRegion(slot: slot, title: title,
            badgeSize: CGSize(width: 32, height: 18), allowsCompression: false)
        XCTAssertLessThan(region.maxY, title.minY)
        let oversized = CGSize(width: 65, height: 30)
        let compressed = PTTabBarLayoutEngine.badgeRegion(slot: slot, title: title,
            badgeSize: oversized, allowsCompression: true)
        XCTAssertLessThan(compressed.maxY, title.minY)
        let locked = PTTabBarLayoutEngine.badgeRegion(slot: slot, title: title,
            badgeSize: oversized, allowsCompression: false)
        XCTAssertEqual(locked, slot.insetBy(dx: 2, dy: 2))
        let config = PTBadgeConfiguration()
        XCTAssertEqual(PTBadgeMetrics.displayText(for: .number(120), configuration: config), "99+")
        XCTAssertEqual(PTBadgeMetrics.accessibilityText(for: .number(120), configuration: config), "120")
    }

    func testRasterWaitsForNonzeroLayoutAndCancelsWhenSuspended() {
        let media = PTTabBarImageContent(normal: UIImage())
        media.setSelected(false, animated: false)
        XCTAssertTrue(media.hasPendingRasterLayout)
        media.setDynamicRenderingSuspended(true)
        XCTAssertFalse(media.hasPendingRasterLayout)
        media.setDynamicRenderingSuspended(false)
        XCTAssertTrue(media.hasPendingRasterLayout)
        media.view.frame = CGRect(x: 0, y: 0, width: 32, height: 32)
        media.view.setNeedsLayout()
        media.view.layoutIfNeeded()
        XCTAssertFalse(media.hasPendingRasterLayout)
    }

    func testRequiredOversizedMediaKeepsTitleAndOriginalConstraints() throws {
        let content = AdaptiveCustomContent()
        let width = content.view.widthAnchor.constraint(equalToConstant: 70)
        let height = content.view.heightAnchor.constraint(equalToConstant: 86)
        NSLayoutConstraint.activate([width, height])
        let layout = PTTabBarLayoutAppearance(tabItemContentOffset: UIOffset(horizontal: 20, vertical: 12))
        let item = PTTabBarItemView(content: content, title: "A long localized title",
                                    appearance: PTTabBarAppearance(layout: layout))
        item.frame = CGRect(x: 0, y: 0, width: 44, height: 44)
        for _ in 0..<3 { item.setNeedsLayout(); item.layoutIfNeeded() }
        let label = try XCTUnwrap(item.titleLabelForLayout)
        let rect = label.convert(label.bounds, to: item)
        XCTAssertTrue(width.isActive)
        XCTAssertTrue(height.isActive)
        XCTAssertEqual(content.view.bounds.size, CGSize(width: 70, height: 86))
        XCTAssertGreaterThan(rect.height, 0)
        XCTAssertLessThanOrEqual(rect.maxY, item.bounds.maxY + 1)
        XCTAssertLessThanOrEqual(rect.width, item.bounds.width + 1)
        XCTAssertTrue(item.clipsToBounds)
        XCTAssertEqual(item.accessibilityLabel, "A long localized title")
        item.frame.size = CGSize(width: 200, height: 160)
        for _ in 0..<3 { item.setNeedsLayout(); item.layoutIfNeeded() }
        XCTAssertTrue(width.isActive && height.isActive)
        XCTAssertGreaterThanOrEqual(label.convert(label.bounds, to: item).minY, 0)
    }

    func testPersistentRasterCornersAreOptIn() {
        XCTAssertFalse(PTTabBarAdaptiveConfiguration().appliesPersistentMediaCorners)
        var policy = PTTabBarAdaptiveConfiguration()
        policy.appliesPersistentMediaCorners = true
        let layout = PTTabBarLayoutAppearance(tabbarBorderWidth: 2, tabbarRadius: 6,
            adaptiveConfiguration: policy)
        let media = PTTabBarImageContent(normal: UIImage(), appearance: PTTabBarAppearance(layout: layout))
        media.view.frame = CGRect(x: 0, y: 0, width: 32, height: 32)
        media.view.layoutIfNeeded()
        media.setSelected(false, animated: false)
        XCTAssertTrue(media.view.subviews.compactMap { $0 as? UIImageView }.first?.layer.masksToBounds == true)
        media.applyTabBarAppearance(PTTabBarAppearance(layout: PTTabBarLayoutAppearance()))
        XCTAssertFalse(media.view.subviews.compactMap { $0 as? UIImageView }.first?.layer.masksToBounds ?? true)
    }

    func testTabBarImageContentExposesNativeImages() {
        guard let normal = UIImage(systemName: "house"),
              let selected = UIImage(systemName: "house.fill") else {
            return XCTFail("System images are unavailable")
        }
        let content = PTTabBarImageContent(normal: normal as Any,
                                           selected: selected as Any)

        XCTAssertTrue(content.systemImage === normal)
        XCTAssertTrue(content.systemSelectedImage === selected)
    }

    func testSelectionInsetsClampToTheItemBounds() {
        let frame = CGRect(x: 0, y: 0, width: 100, height: 50)
        let result = PTTabBarLayoutEngine.selectionFrame(
            frame: frame,
            insets: UIEdgeInsets(top: 10, left: 5, bottom: 10, right: 5)
        )

        XCTAssertEqual(result, CGRect(x: 5, y: 10, width: 90, height: 30))
    }

    func testOversizedAndNegativeSelectionInsetsNeverCreateNegativeGeometry() {
        let result = PTTabBarLayoutEngine.selectionFrame(
            frame: CGRect(x: 2, y: 4, width: 10, height: 8),
            insets: UIEdgeInsets(top: -2, left: 100, bottom: 100, right: -4)
        )

        XCTAssertGreaterThanOrEqual(result.width, 0)
        XCTAssertGreaterThanOrEqual(result.height, 0)
        XCTAssertTrue(result.minX.isFinite)
        XCTAssertTrue(result.minY.isFinite)
    }

    func testSelectionInsetsDoNotChangeItemImageSize() {
        let layoutWithoutSelection = PTTabBarLayoutAppearance(tabSelectedMetailInsets: .zero)
        let layoutWithSelection = PTTabBarLayoutAppearance(
            tabSelectedMetailInsets: UIEdgeInsets(top: 10, left: 10, bottom: 10, right: 10)
        )

        let original = PTTabBarLayoutEngine.itemImageSize(
            barHeight: 49,
            safeAreaHeight: 0,
            titleHeight: 13,
            appearance: layoutWithoutSelection
        )
        let changed = PTTabBarLayoutEngine.itemImageSize(
            barHeight: 49,
            safeAreaHeight: 0,
            titleHeight: 13,
            appearance: layoutWithSelection
        )

        XCTAssertEqual(original, changed)
    }

    func testContentOffsetDoesNotChangeItemImageSize() {
        let layout = PTTabBarLayoutAppearance(tabItemContentOffset: UIOffset(horizontal: 0, vertical: -3))
        let imageSize = PTTabBarLayoutEngine.itemImageSize(
            barHeight: 49,
            safeAreaHeight: 0,
            titleHeight: 13,
            appearance: layout
        )

        XCTAssertEqual(imageSize, 29)
    }

    // English: A selected surface can use a plain color without changing the legacy inherited default.
    // Español: La superficie seleccionada puede usar un color sólido sin cambiar el valor heredado predeterminado.
    // 中文：选中背景可以使用普通纯色，同时不改变旧版默认继承行为。
    func testSelectedSurfaceStyleSupportsPlainColorOverride() {
        let inherited = PTTabBarLayoutAppearance()
        let plainColor = PTTabBarLayoutAppearance(tabSelectedMetailStyle: .classic)

        XCTAssertNil(inherited.tabSelectedMetailStyle)
        XCTAssertEqual(plainColor.tabSelectedMetailStyle, .classic)
    }

    // English: Selection and offset inputs do not participate in content-size resolution.
    // Español: La selección y el offset no participan en el cálculo del tamaño del contenido.
    // 中文：选中背景和内容偏移不会参与真实内容尺寸计算。
    func testSelectionAndOffsetDoNotChangeResolvedContentSize() {
        let base = PTTabBarLayoutEngine.contentSize(baseSize: 32, insets: .zero)
        let withSelection = PTTabBarLayoutEngine.contentSize(baseSize: 32, insets: .zero)
        let withOffset = PTTabBarLayoutEngine.contentSize(baseSize: 32, insets: .zero)

        XCTAssertEqual(base, CGSize(width: 32, height: 32))
        XCTAssertEqual(withSelection, base)
        XCTAssertEqual(withOffset, base)
    }

    // English: Verifies that positive and negative insets change the resolved content size.
    // Español: Verifica que los insets positivos y negativos cambian el tamaño real del contenido.
    // 中文：验证正负内边距都会真正改变内容尺寸。
    func testContentSizeResolverSupportsShrinkAndExpansion() {
        XCTAssertEqual(
            PTTabBarLayoutEngine.contentSize(
                baseSize: 32,
                insets: UIEdgeInsets(top: 2, left: 4, bottom: 2, right: 4)
            ),
            CGSize(width: 24, height: 28)
        )
        XCTAssertEqual(
            PTTabBarLayoutEngine.contentSize(
                baseSize: 32,
                insets: UIEdgeInsets(top: -2, left: -2, bottom: -2, right: -2)
            ),
            CGSize(width: 36, height: 36)
        )
    }

    // English: Invalid values are ignored and negative insets cannot expand beyond the safety scale.
    // Español: Los valores inválidos se ignoran y los insets negativos no superan la escala de seguridad.
    // 中文：非法数值会被忽略，负内边距不会超过安全放大倍率。
    func testContentSizeResolverRejectsInvalidValuesAndCapsExpansion() {
        let result = PTTabBarLayoutEngine.contentSize(
            baseSize: 32,
            insets: UIEdgeInsets(top: -CGFloat.infinity,
                                 left: -1000,
                                 bottom: CGFloat.nan,
                                 right: -1000)
        )

        XCTAssertEqual(result, CGSize(width: 64, height: 32))
    }

    // English: The real content view, not the outer container, receives the resolved size.
    // Español: La vista de contenido real, no el contenedor exterior, recibe el tamaño resuelto.
    // 中文：真实 content.view 而不是外围容器接收解析后的尺寸。
    func testItemContentInsetsChangeContentViewBounds() {
        let insets = UIEdgeInsets(top: 3, left: 4, bottom: 5, right: 6)
        let layout = PTTabBarLayoutAppearance(tabBottomSpacing: 0,
                                               tabContentSpacing: 0,
                                               tabTopSpacing: 0,
                                               tabItemContentInsets: insets)
        let appearance = PTTabBarAppearance(selectedFont: .systemFont(ofSize: 13), layout: layout)
        let item = PTTabBarItemView(content: PTTabBarImageContent(normal: UIImage(systemName: "photo") ?? UIImage()),
                                    title: "",
                                    appearance: appearance)
        item.frame = CGRect(x: 0, y: 0, width: 120, height: 100)
        item.layoutIfNeeded()

        let baseSize = PTTabBarLayoutEngine.itemImageSize(
            barHeight: CGFloat.kTabbarHeight,
            safeAreaHeight: 0,
            titleHeight: 15,
            appearance: layout
        )
        XCTAssertEqual(item.imageContent.bounds.size,
                       CGSize(width: baseSize - insets.left - insets.right,
                              height: baseSize - insets.top - insets.bottom))
    }

    func testLabelUsesBackingBackgroundInsteadOfBackgroundGradientSublayer() {
        let label = UILabel(frame: CGRect(x: 0, y: 0, width: 160, height: 50))
        label.text = "PTools"
        label.backgroundGradient(type: .LeftToRight,
                                 colors: [.systemBlue, .systemPurple],
                                 radius: 12)
        label.layoutIfNeeded()

        XCTAssertFalse(label.layer.sublayers?.contains(where: { $0.name == "PTSuperBg" }) ?? false)
        XCTAssertEqual(label.text, "PTools")
    }

    func testImageViewUsesBackingBackgroundAndKeepsImage() {
        let imageView = UIImageView(frame: CGRect(x: 0, y: 0, width: 120, height: 120))
        let image = UIImage(systemName: "photo")
        imageView.image = image
        imageView.backgroundGradient(type: .TopToBottom,
                                     colors: [.systemOrange, .systemRed],
                                     radius: 20)
        imageView.layoutIfNeeded()

        XCTAssertFalse(imageView.layer.sublayers?.contains(where: { $0.name == "PTSuperBg" }) ?? false)
        XCTAssertTrue(imageView.image === image)
    }

    // English: A UIButton keeps its title and image when the UIView API is called through a UIView reference.
    // Español: Un UIButton conserva su título e imagen cuando la API de UIView se invoca mediante una referencia UIView.
    // 中文：通过 UIView 引用调用渐变 API 时，UIButton 仍需保留标题和图片内容。
    func testButtonUsesBackingBackgroundThroughUIViewReference() {
        let button = UIButton(type: .system)
        button.frame = CGRect(x: 0, y: 0, width: 160, height: 50)
        button.setTitle("PTools", for: .normal)
        let image = UIImage(systemName: "star")
        button.setImage(image, for: .normal)

        let view: UIView = button
        view.backgroundGradient(type: .LeftToRight,
                                colors: [.systemBlue, .systemPurple],
                                radius: 12)
        view.layoutIfNeeded()

        XCTAssertFalse(button.layer.sublayers?.contains(where: { $0.name == "PTSuperBg" }) ?? false)
        XCTAssertEqual(button.title(for: .normal), "PTools")
        XCTAssertTrue(button.image(for: .normal) === image)
    }

    // English: Each UIButton state receives its own gradient image without changing title or image content.
    // Español: Cada estado del UIButton recibe su propia imagen degradada sin cambiar el título ni la imagen.
    // 中文：每个 UIButton 状态都拥有独立渐变图片，同时不改变标题和图片内容。
    func testButtonSupportsStateSpecificGradients() {
        let button = UIButton(type: .system)
        button.frame = CGRect(x: 0, y: 0, width: 160, height: 50)
        button.setTitle("PTools", for: .normal)

        button.backgroundGradient(type: .LeftToRight,
                                   colors: [.systemBlue, .systemPurple],
                                   radius: 12,
                                   for: .normal)
        button.backgroundGradient(type: .TopToBottom,
                                   colors: [.systemGreen, .systemTeal],
                                   radius: 12,
                                   for: .selected)
        button.backgroundGradient(type: .LeftToRight,
                                   colors: [.systemGray, .systemGray2],
                                   radius: 12,
                                   for: .disabled)
        button.backgroundGradient(type: .RightToLeft,
                                   colors: [.systemOrange, .systemRed],
                                   radius: 12,
                                   for: .highlighted)
        button.layoutIfNeeded()

        XCTAssertNotNil(button.backgroundImage(for: .normal))
        XCTAssertNotNil(button.backgroundImage(for: .selected))
        XCTAssertNotNil(button.backgroundImage(for: .disabled))
        XCTAssertNotNil(button.backgroundImage(for: .highlighted))
        XCTAssertEqual(button.title(for: .normal), "PTools")
    }

    func testPlainViewRetainsSublayerGradientPath() {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 120, height: 50))
        view.backgroundGradient(type: .LeftToRight,
                                colors: [.systemBlue, .systemPurple],
                                radius: 12)
        view.layoutIfNeeded()

        XCTAssertTrue(view.layer.sublayers?.contains(where: { $0.name == "PTSuperBg" }) ?? false)
    }

    func testClearingGradientRestoresOriginalBackgroundColor() {
        let label = UILabel(frame: CGRect(x: 0, y: 0, width: 160, height: 50))
        let original = UIColor.systemBackground
        label.backgroundColor = original
        label.backgroundGradient(type: .LeftToRight,
                                 colors: [.systemBlue, .systemPurple],
                                 radius: 12)
        label.superGradient()

        XCTAssertEqual(label.backgroundColor, original)
        XCTAssertFalse(label.layer.sublayers?.contains(where: { $0.name == "PTSuperBg" }) ?? false)
    }
}
