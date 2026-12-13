import UIKit
import XCTest
@testable import ptools

// G0 / TAB-027: exercise the existing UIKit owner, not a mock selection model.
// TAB-001: preserve the legacy public selection contract while probing >5 controllers.
@MainActor
final class PTTabBarSelectionIntegrationTests: XCTestCase {
    @MainActor
    private final class ProbeContent: PTTabBarItemContent {
        let view = UIView()
        func setSelected(_ selected: Bool, animated: Bool) {}
    }

    private func withHost(count: Int,
                          centerAction: Bool,
                          exercise: (PTBaseTabBarViewController, [UINavigationController], [UIViewController], UIWindow) -> Void) {
        let host = PTBaseTabBarViewController()
        host.adaptiveBarPresentationPolicy = .legacyClassic
        let roots = (0..<count).map { index -> UIViewController in
            let root = UIViewController()
            root.title = "G0 tab \(index)"
            root.view.backgroundColor = .systemBackground
            root.view.accessibilityIdentifier = "g0-root-\(index)"
            return root
        }
        let navigations: [UINavigationController] = roots.map {
            host.configViewController(viewController: $0, title: $0.title ?? "")
        }
        let configs = zip(roots, navigations).map { root, navigation in
            PTTabBarItemConfig(title: root.title ?? "",
                               content: ProbeContent(),
                               viewController: navigation)
        }

        // Match PTTestTabbarViewController's ordering: UIKit controllers first,
        // then the custom item configuration, then callbacks.
        host.loadViewIfNeeded()
        host.configure(items: configs)
        host.ptCustomBar.setup(configs: configs,
                               layoutStyle: centerAction ? .centerRaised : .normal,
                               centerContent: centerAction ? ProbeContent() : nil)
        host.centerRaisedSet = centerAction

        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        let priorKey = scene?.windows.first(where: { $0.isKeyWindow })
        let window: UIWindow
        if let scene {
            window = UIWindow(windowScene: scene)
        } else {
            // An app-less XCTest runner may not attach a real scene. The
            // visible-content assertions below must fail rather than pass
            // merely because selectedIndex changed on an unattached controller.
            window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        }
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
            priorKey?.makeKey()
        }
        settle(host)
        XCTAssertEqual(host.viewControllers?.count, count)
        XCTAssertEqual(host.ptCustomBar.items.count, count)
        XCTAssertEqual(host.ptCustomBar.hasCenterAction, centerAction)
        exercise(host, navigations, roots, window)
    }

    private func settle(_ host: PTBaseTabBarViewController) {
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        // Allow UIKit to commit containment and non-animated navigation changes.
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        host.view.layoutIfNeeded()
    }

    private func assertSelection(_ host: PTBaseTabBarViewController,
                                 navigations: [UINavigationController],
                                 index: Int,
                                 visible: UIViewController,
                                 window: UIWindow,
                                 file: StaticString = #filePath,
                                 line: UInt = #line) {
        settle(host)
        let context = "count=\(navigations.count), index=\(index), selected=\(host.selectedIndex), OS=\(UIDevice.current.systemVersion)"
        XCTAssertEqual(host.selectedIndex, index, context, file: file, line: line)
        XCTAssertTrue(host.selectedViewController === navigations[index], context, file: file, line: line)
        XCTAssertFalse(host.selectedViewController === host.moreNavigationController, context, file: file, line: line)
        XCTAssertEqual(host.ptCustomBar.currentIndex, index, context, file: file, line: line)
        XCTAssertEqual(host.ptCustomBar.items.indices.filter { host.ptCustomBar.items[$0].isSelectedItem },
                       [index], context, file: file, line: line)
        XCTAssertTrue(host.viewControllers?.indices.contains(index) == true, context, file: file, line: line)
        XCTAssertTrue(host.viewControllers?[index] === navigations[index], context, file: file, line: line)
        XCTAssertTrue(navigations[index].visibleViewController === visible, context, file: file, line: line)
        XCTAssertTrue(visible.tabBarController === host, context, file: file, line: line)
        XCTAssertTrue(visible.viewIfLoaded?.window === window, "Visible-content host/More gate: \(context)", file: file, line: line)
        XCTAssertTrue(visible.viewIfLoaded?.isDescendant(of: host.view) == true, context, file: file, line: line)
        XCTAssertFalse(visible.viewIfLoaded?.isHidden ?? true, context, file: file, line: line)
    }

    private func verifyRoutes(count: Int, centerAction: Bool) {
        withHost(count: count, centerAction: centerAction) { host, navigations, roots, window in
            // All indices, including UIKit's usual overflow range, via both public routes.
            for index in navigations.indices {
                host.ptCustomBar.select(index, userInitiated: true)
                assertSelection(host, navigations: navigations, index: index, visible: roots[index], window: window)
            }
            for index in navigations.indices.reversed() {
                host.selectedIndex = index
                assertSelection(host, navigations: navigations, index: index, visible: roots[index], window: window)
                host.selectedViewController = navigations[index]
                assertSelection(host, navigations: navigations, index: index, visible: roots[index], window: window)
            }

            // Every real controller receives a distinct stack; revisit all stacks,
            // verify object identity and pop back to the original root.
            let details = navigations.indices.map { index -> UIViewController in
                host.ptCustomBar.select(index)
                settle(host)
                let detail = UIViewController()
                detail.view.backgroundColor = .systemBackground
                detail.view.accessibilityIdentifier = "g0-detail-\(index)"
                navigations[index].pushViewController(detail, animated: false)
                assertSelection(host, navigations: navigations, index: index, visible: detail, window: window)
                return detail
            }
            for index in navigations.indices.reversed() {
                host.ptCustomBar.select(index)
                assertSelection(host, navigations: navigations, index: index, visible: details[index], window: window)
                XCTAssertEqual(navigations[index].viewControllers.count, 2)
                XCTAssertTrue(navigations[index].viewControllers.first === roots[index])
                XCTAssertTrue(navigations[index].popViewController(animated: false) === details[index])
                assertSelection(host, navigations: navigations, index: index, visible: roots[index], window: window)
                XCTAssertEqual(navigations[index].viewControllers.count, 1)
            }
        }
    }

    func testSixRealControllersWithoutIndependentAction() {
        verifyRoutes(count: 6, centerAction: false)
    }

    func testSevenRealControllersWithoutIndependentAction() {
        verifyRoutes(count: 7, centerAction: false)
    }

    func testTwelveRealControllersWithoutIndependentAction() {
        verifyRoutes(count: 12, centerAction: false)
    }

    func testSixRealControllersWithLegacyCenterAction() {
        verifyRoutes(count: 6, centerAction: true)
    }

    func testSevenRealControllersWithLegacyCenterAction() {
        verifyRoutes(count: 7, centerAction: true)
    }

    func testTwelveRealControllersWithLegacyCenterAction() {
        verifyRoutes(count: 12, centerAction: true)
    }

    func testLegacyCallbacksAndCenterActionDoNotChangeControllerIdentity() {
        withHost(count: 4, centerAction: true) { host, navigations, roots, window in
            host.ptCustomBar.select(0)
            let events = PTLocked<[String]>([])
            host.ptCustomBar.shouldSelectIndex = { index in
                events.withLock { $0.append("should:\(index)") }
                return index != 2
            }
            host.ptCustomBar.willSelectIndex = { index in
                events.withLock { $0.append("will:\(index)") }
            }
            host.ptCustomBar.didSelectIndex = { index in
                events.withLock { $0.append("did:\(index)") }
            }
            host.ptCustomBar.didTapCenter = {
                events.withLock { $0.append("center") }
            }

            host.ptCustomBar.select(1)
            XCTAssertEqual(events.value, ["should:1", "will:1", "did:1"])
            assertSelection(host, navigations: navigations, index: 1, visible: roots[1], window: window)
            events.replace(with: [])
            host.ptCustomBar.select(2)
            XCTAssertEqual(events.value, ["should:2"])
            assertSelection(host, navigations: navigations, index: 1, visible: roots[1], window: window)
            events.replace(with: [])
            host.ptCustomBar.select(1)
            XCTAssertEqual(events.value, ["did:1"])
            events.replace(with: [])
            host.ptCustomBar.triggerCenterAction()
            XCTAssertEqual(events.value, ["center"])
            assertSelection(host, navigations: navigations, index: 1, visible: roots[1], window: window)
            events.replace(with: [])
            host.selectedIndex = 3
            assertSelection(host, navigations: navigations, index: 3, visible: roots[3], window: window)
            XCTAssertTrue(events.value.isEmpty, "Programmatic synchronization must not emit custom callbacks")
        }
    }

    func testLiquidSelectionInterruptionAndBlockedSelectionKeepCommittedIndex() {
        let layout = PTTabBarLayoutAppearance(tabSelectedMetail: true, tabSelectedMetailStyle: .classic)
        let bar = PTTabBarView(frame: CGRect(x: 0, y: 0, width: 320, height: 70),
                               appearance: PTTabBarAppearance(layout: layout))
        bar.setup(configs: (0..<4).map { index in
            PTTabBarItemConfig(identifier: String(index), title: "Tab \(index)",
                content: PTTabBarImageContent(normal: UIImage()), viewController: UIViewController())
        })
        bar.layoutIfNeeded()
        bar.selectionAnimationConfiguration.style = .liquid
        var events: [Int] = []
        bar.didSelectIndex = { events.append($0) }
        bar.shouldSelectIndex = { $0 != 3 }
        bar.select(1)
        bar.select(2)
        bar.select(3)
        XCTAssertEqual(bar.currentIndex, 2)
        XCTAssertEqual(events, [1, 2])
        bar.interruptSelectionAnimation()
        bar.updateSelectionMaskFrame(to: 2, animated: false)
        XCTAssertNil(bar.selectionAnimator)
        XCTAssertNil(bar.selectionTargetFrame)
        XCTAssertEqual(bar.sharedMaskGlassView.transform, .identity)
    }


    // Mirror the Demo's two UIKit selection setters during didSelectIndex.
    // The echo must preserve both the animation and the internal callback.
    func testSelectionEchoKeepsMaskMovingInClassicRaisedAndOverflowModes() throws {
        for mode in 0..<3 {
            let host = UIView(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
            var motion = PTTabBarSelectionAnimationConfiguration()
            motion.style = .slide
            motion.duration = 0.35
            motion.allowsHapticFeedback = false
            let bar = PTTabBarView(frame: CGRect(x: 0, y: 720, width: 390, height: 70),
                appearance: PTTabBarAppearance(layout: PTTabBarLayoutAppearance(
                    tabSelectedMetail: true, tabSelectedMetailStyle: .classic,
                    selectionAnimationConfiguration: motion)))
            host.addSubview(bar)
            bar.dynamicConfiguration.overflowPolicy = mode == 2 ? .custom(maxVisibleCount: 4) : .disabled
            if mode == 2 { bar.dynamicConfiguration.actionPlacement = .trailing }
            bar.setup(configs: (0..<(mode == 2 ? 7 : 4)).map { index in
                PTTabBarItemConfig(identifier: String(index), title: "Tab \(index)",
                    content: ProbeContent(), viewController: UIViewController())
            }, layoutStyle: mode == 0 ? .normal : .centerRaised,
               centerContent: mode == 0 ? nil : ProbeContent())
            bar.invalidateLayout()
            if mode == 2 {
                XCTAssertNotNil(bar.subviews.compactMap { $0 as? PTTabBarDynamicSurface }.first)
            }
            let initialFrame = bar.sharedSelectionMaskView.frame
            XCTAssertFalse(initialFrame.isEmpty)
            var internalEvents: [Int] = []
            bar.didSelectInsideIndex = { internalEvents.append($0) }
            bar.didSelectIndex = { [weak bar] index in
                guard let bar else { return }
                let animator = bar.selectionAnimator
                let target = bar.selectionTargetFrame
                let generation = bar.selectionRequestGeneration
                bar.synchronizeSelection(to: index)
                bar.synchronizeSelection(to: index)
                XCTAssertTrue(bar.selectionAnimator === animator)
                XCTAssertEqual(bar.selectionTargetFrame, target)
                XCTAssertEqual(bar.selectionRequestGeneration, generation)
            }

            for index in [1, mode == 2 ? 6 : 3, 0] {
                bar.select(index, userInitiated: true)
                XCTAssertEqual(bar.currentIndex, index)
                if let animator = bar.selectionAnimator {
                    animator.stopAnimation(false)
                    animator.finishAnimation(at: .end)
                }
                let displayIndex = try XCTUnwrap(bar.selectionDisplayIndex(for: index))
                let maskHost = try XCTUnwrap(bar.sharedSelectionMaskView.superview)
                let item = bar.items[displayIndex]
                let expected = PTTabBarLayoutEngine.selectionFrame(
                    frame: item.convert(item.bounds, to: maskHost),
                    insets: bar.appearanceSnapshot.layout.tabSelectedMetailInsets)
                XCTAssertFalse(expected.isEmpty)
                XCTAssertEqual(bar.sharedSelectionMaskView.frame, expected, "mode=\(mode), index=\(index)")
                XCTAssertFalse(bar.sharedSelectionMaskView.isHidden)
                if index == 1 { XCTAssertNotEqual(expected, initialFrame) }
            }
            XCTAssertEqual(internalEvents, [1, mode == 2 ? 6 : 3, 0])
        }
    }

    func testDifferentUIKitSelectionDuringCallbackMovesMaskWithoutStaleInternalCallback() throws {
        let bar = makeTransientInteractionBar(persistent: true, animationStyle: .none)
        let originalFrame = bar.sharedSelectionMaskView.frame
        var internalEvents: [Int] = []
        bar.didSelectInsideIndex = { internalEvents.append($0) }
        bar.didSelectIndex = { [weak bar] index in
            if index == 1 { bar?.synchronizeSelection(to: 2) }
        }
        bar.select(1)
        XCTAssertEqual(bar.currentIndex, 2)
        XCTAssertEqual(bar.items.indices.filter { bar.items[$0].isSelectedItem }, [2])
        XCTAssertTrue(internalEvents.isEmpty)
        let maskHost = try XCTUnwrap(bar.sharedSelectionMaskView.superview)
        let item = bar.items[2]
        let expected = PTTabBarLayoutEngine.selectionFrame(
            frame: item.convert(item.bounds, to: maskHost),
            insets: bar.appearanceSnapshot.layout.tabSelectedMetailInsets)
        XCTAssertFalse(expected.isEmpty)
        XCTAssertNotEqual(expected, originalFrame)
        XCTAssertEqual(bar.sharedSelectionMaskView.frame, expected)
        XCTAssertFalse(bar.selectionTransitionPending)
    }

    func testSelectionLayoutDoesNotConsumePendingTransitionOrMiniState() {
        var motion = PTTabBarSelectionAnimationConfiguration()
        motion.style = .slide
        let layout = PTTabBarLayoutAppearance(tabSelectedMetail: true, selectionAnimationConfiguration: motion)
        let bar = PTTabBarView(frame: CGRect(x: 0, y: 0, width: 320, height: 70),
                               appearance: PTTabBarAppearance(layout: layout))
        bar.setup(configs: (0..<3).map { index in
            PTTabBarItemConfig(identifier: String(index), title: "Tab \(index)",
                content: PTTabBarImageContent(normal: UIImage()), viewController: UIViewController())
        })
        bar.invalidateLayout()
        let before = bar.sharedSelectionMaskView.frame
        bar.selectionTransitionPending = true
        bar.updateSelectionMaskFrame(to: 2, animated: false)
        XCTAssertEqual(bar.sharedSelectionMaskView.frame, before)
        bar.selectionTransitionPending = false
        bar.toggleMinimize(isMinimized: true, selectedIndex: 0)
        bar.updateSelectionMaskFrame(to: 2, animated: false)
        XCTAssertEqual(bar.sharedSelectionMaskView.alpha, 0)
        bar.toggleMinimize(isMinimized: false, selectedIndex: 0)
        bar.invalidateLayout()
        XCTAssertEqual(bar.sharedSelectionMaskView.alpha, 1)
    }


    func testCancelledPreviewCannotCommitAfterExternalSelection() {
        var motion = PTTabBarSelectionAnimationConfiguration()
        motion.style = .none
        motion.allowsInteractiveDragging = true
        motion.allowsHapticFeedback = false
        let layout = PTTabBarLayoutAppearance(tabSelectedMetail: true, selectionAnimationConfiguration: motion)
        let bar = PTTabBarView(frame: CGRect(x: 0, y: 0, width: 320, height: 70),
                               appearance: PTTabBarAppearance(layout: layout))
        bar.setup(configs: (0..<4).map { index in
            PTTabBarItemConfig(identifier: String(index), title: "Tab \(index)",
                content: PTTabBarImageContent(normal: UIImage()), viewController: UIViewController())
        })
        bar.invalidateLayout()
        var events: [Int] = []
        bar.didSelectIndex = { events.append($0) }
        bar.selectionPreviewIndex = 2
        bar.select(1)
        bar.finishSelectionPreview(at: 2, velocity: 700)
        XCTAssertEqual(bar.currentIndex, 1)
        XCTAssertEqual(events, [1])
        XCTAssertNil(bar.selectionPreviewIndex)

        bar.selectionPreviewIndex = 3
        bar.shouldSelectIndex = { $0 != 3 }
        bar.finishSelectionPreview(at: 3, velocity: 700)
        XCTAssertEqual(bar.currentIndex, 1)
        XCTAssertEqual(events, [1])
        XCTAssertNil(bar.selectionPreviewIndex)
        XCTAssertEqual(bar.selectionReleaseVelocity, 0)

        bar.selectionPreviewIndex = 2
        bar.finishSelectionPreview(at: 2, velocity: 700)
        XCTAssertEqual(bar.currentIndex, 2)
        XCTAssertEqual(events, [1, 2])
    }

    func testNestedSelectionCannotRestoreStaleInternalCallback() {
        var motion = PTTabBarSelectionAnimationConfiguration()
        motion.style = .none
        let bar = PTTabBarView(frame: CGRect(x: 0, y: 0, width: 320, height: 70),
            appearance: PTTabBarAppearance(layout: PTTabBarLayoutAppearance(
                tabSelectedMetail: true, selectionAnimationConfiguration: motion)))
        bar.setup(configs: (0..<4).map { index in
            PTTabBarItemConfig(identifier: String(index), title: "Tab \(index)",
                content: PTTabBarImageContent(normal: UIImage()), viewController: UIViewController())
        })
        bar.invalidateLayout()
        var internalEvents: [Int] = []
        bar.didSelectInsideIndex = { internalEvents.append($0) }
        bar.didSelectIndex = { [weak bar] index in
            if index == 1 { bar?.select(2) }
        }
        bar.select(1)
        XCTAssertEqual(bar.currentIndex, 2)
        XCTAssertEqual(internalEvents, [2])
        XCTAssertEqual(bar.items.indices.filter { bar.items[$0].isSelectedItem }, [2])
        XCTAssertFalse(bar.selectionTransitionPending)
    }


    @MainActor
    private final class ReentrantContent: PTTabBarItemContent {
        let view = UIView()
        var onSelection: ((Bool) -> Void)?
        func setSelected(_ selected: Bool, animated: Bool) {
            onSelection?(selected)
        }
    }

    func testCustomContentReentryKeepsLatestSelection() {
        var motion = PTTabBarSelectionAnimationConfiguration()
        motion.style = .none
        let bar = PTTabBarView(frame: CGRect(x: 0, y: 0, width: 390, height: 70),
            appearance: PTTabBarAppearance(layout: PTTabBarLayoutAppearance(
                tabSelectedMetail: true, selectionAnimationConfiguration: motion)))
        let contents = (0..<3).map { _ in ReentrantContent() }
        bar.setup(configs: contents.enumerated().map { index, content in
            PTTabBarItemConfig(identifier: String(index), title: "Tab \(index)",
                content: content, viewController: UIViewController())
        })
        bar.invalidateLayout()
        var events: [Int] = []
        bar.didSelectIndex = { events.append($0) }
        contents[1].onSelection = { [weak bar] selected in
            if selected { bar?.select(2) }
        }
        bar.select(1)
        XCTAssertEqual(bar.currentIndex, 2)
        XCTAssertEqual(bar.items.indices.filter { bar.items[$0].isSelectedItem }, [2])
        XCTAssertEqual(events, [2])
        XCTAssertFalse(bar.selectionTransitionPending)
    }

    func testAxisAndMiniTransitionsInvalidatePreviewWithoutCallbacks() {
        var motion = PTTabBarSelectionAnimationConfiguration()
        motion.style = .none
        motion.allowsInteractiveDragging = true
        motion.allowsHapticFeedback = false
        let bar = PTTabBarView(frame: CGRect(x: 0, y: 0, width: 390, height: 70),
            appearance: PTTabBarAppearance(layout: PTTabBarLayoutAppearance(
                tabSelectedMetail: true, selectionAnimationConfiguration: motion)))
        bar.setup(configs: (0..<3).map { index in
            PTTabBarItemConfig(identifier: String(index), title: "Tab \(index)",
                content: ProbeContent(), viewController: UIViewController())
        })
        bar.invalidateLayout()
        var events: [Int] = []
        bar.didSelectIndex = { events.append($0) }
        bar.selectionPreviewIndex = 2
        bar.frame.size = CGSize(width: 64, height: 320)
        bar.setAdaptiveAxis(.verticalEdge)
        bar.invalidateLayout()
        bar.finishSelectionPreview(at: 2, velocity: 500)
        XCTAssertNil(bar.selectionPreviewIndex)
        XCTAssertEqual(bar.currentIndex, 0)
        XCTAssertTrue(events.isEmpty)
        bar.selectionPreviewIndex = 1
        bar.toggleMinimize(isMinimized: true, selectedIndex: 0)
        bar.finishSelectionPreview(at: 1, velocity: 500)
        XCTAssertNil(bar.selectionPreviewIndex)
        XCTAssertEqual(bar.currentIndex, 0)
        XCTAssertTrue(events.isEmpty)
        bar.toggleMinimize(isMinimized: false, selectedIndex: 0)
        bar.invalidateLayout()
        XCTAssertEqual(bar.items.indices.filter { bar.items[$0].isSelectedItem }, [0])
    }


    func testRetiredItemCannotSelectReplacementAtSameIndex() {
        let bar = PTTabBarView(frame: CGRect(x: 0, y: 0, width: 320, height: 70))
        func configs() -> [PTTabBarItemConfig] {
            (0..<3).map { index in
                PTTabBarItemConfig(identifier: String(index), title: "Tab \(index)",
                    content: ProbeContent(), viewController: UIViewController())
            }
        }
        bar.setup(configs: configs())
        bar.invalidateLayout()
        let old = bar.items[2]
        bar.setup(configs: configs())
        bar.invalidateLayout()
        var events: [Int] = []
        bar.didSelectIndex = { events.append($0) }
        old.sendActions(for: .touchDown)
        old.sendActions(for: .touchUpInside)
        XCTAssertTrue(events.isEmpty)
        XCTAssertEqual(bar.currentIndex, 0)
        bar.items[2].sendActions(for: .touchUpInside)
        XCTAssertEqual(events, [2])
        XCTAssertEqual(bar.currentIndex, 2)
    }

    func testWidthChangeInvalidatesPreviewEvenWhenInsetsAreUnchanged() {
        var motion = PTTabBarSelectionAnimationConfiguration()
        motion.style = .none
        motion.allowsInteractiveDragging = true
        let layout = PTTabBarLayoutAppearance(tabSelectedMetail: true, selectionAnimationConfiguration: motion)
        let bar = PTTabBarView(frame: CGRect(x: 0, y: 0, width: 390, height: 70),
            appearance: PTTabBarAppearance(layout: layout))
        bar.setup(configs: (0..<3).map { index in
            PTTabBarItemConfig(identifier: String(index), title: "Tab \(index)",
                content: ProbeContent(), viewController: UIViewController())
        })
        bar.invalidateLayout()
        bar.selectionPreviewIndex = 2
        bar.frame.size.width = 400
        bar.invalidateLayout()
        bar.finishSelectionPreview(at: 2, velocity: 500)
        XCTAssertNil(bar.selectionPreviewIndex)
        XCTAssertEqual(bar.currentIndex, 0)
        bar.setup(configs: [])
        bar.invalidateLayout()
        XCTAssertTrue(bar.sharedSelectionMaskView.frame.isEmpty)
    }

    func testMiniBadgeUsesCurrentMediaAndClearsAccessibility() {
        let bar = PTTabBarView(frame: CGRect(x: 0, y: 0, width: 320, height: 70))
        bar.setup(configs: (0..<2).map { index in
            PTTabBarItemConfig(identifier: String(index), title: "Tab \(index)",
                content: ProbeContent(), viewController: UIViewController())
        })
        bar.toggleMinimize(isMinimized: true, selectedIndex: 0)
        bar.frame.size = CGSize(width: 56, height: 56)
        bar.invalidateLayout()
        bar.badge(index: 0, content: .number(8))
        bar.invalidateLayout()
        XCTAssertEqual(bar.minimizedCenterView.accessibilityLabel, "Tab 0")
        XCTAssertEqual(bar.minimizedCenterView.accessibilityValue, "8")
        bar.removeBadge(index: 0)
        XCTAssertNil(bar.minimizedCenterView.accessibilityValue)
        bar.synchronizeSelection(to: 1)
        bar.invalidateLayout()
        XCTAssertEqual(bar.minimizedCenterView.accessibilityLabel, "Tab 1")
        XCTAssertNil(bar.minimizedCenterView.accessibilityValue)
    }

    func testRetiredOverflowCallbacksCannotSelectOrTriggerAction() throws {
        let host = UIView(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
        let bar = PTTabBarView(frame: CGRect(x: 0, y: 720, width: 390, height: 70))
        host.addSubview(bar)
        bar.dynamicConfiguration.overflowPolicy = .custom(maxVisibleCount: 3)
        bar.dynamicConfiguration.actionPlacement = .trailing
        bar.setup(configs: (0..<6).map { index in
            PTTabBarItemConfig(identifier: String(index), title: "Tab \(index)",
                content: ProbeContent(), viewController: UIViewController())
        }, layoutStyle: .centerRaised, centerContent: ProbeContent())
        bar.invalidateLayout()
        let surface = try XCTUnwrap(bar.subviews.compactMap { $0 as? PTTabBarDynamicSurface }.first)
        let oldSelect = try XCTUnwrap(surface.menuView.onSelect)
        let oldAction = try XCTUnwrap(surface.onAction)
        let events = PTLocked<[Int]>([])
        let actions = PTLocked(0)
        bar.didSelectIndex = { index in
            events.withLock { $0.append(index) }
        }
        bar.didTapCenter = {
            actions.withLock { $0 += 1 }
        }
        bar.dynamicConfiguration.overflowPolicy = .disabled
        bar.invalidateLayout()
        oldSelect("5")
        oldAction()
        XCTAssertTrue(events.value.isEmpty)
        XCTAssertEqual(actions.value, 0)
        XCTAssertEqual(bar.currentIndex, 0)
    }


    func testSetupRestoresTrackedBadgeByIdentityNotIndex() {
        let bar = PTTabBarView(frame: CGRect(x: 0, y: 0, width: 390, height: 70))
        func configs(_ ids: [String]) -> [PTTabBarItemConfig] {
            ids.map { id in
                PTTabBarItemConfig(identifier: id, title: id,
                    content: ProbeContent(), viewController: UIViewController())
            }
        }
        bar.setup(configs: configs(["a", "b", "c"]))
        bar.invalidateLayout()
        bar.badge(index: 1, content: .number(7), badgeCanDrag: true)
        let retiredMedia = bar.items[1].imageContent
        bar.setup(configs: configs(["b", "a", "d"]))
        bar.invalidateLayout()
        XCTAssertEqual(bar.items[0].imageContent.badge?.text, "7")
        XCTAssertTrue(bar.items[0].imageContent.badgeConfig.canDragToDelete)
        XCTAssertTrue(retiredMedia.badge?.isHidden == true)
        XCTAssertNil(retiredMedia.badgeRemoveCallback)
        XCTAssertTrue(bar.items[1].imageContent.badge == nil || bar.items[1].imageContent.badge?.isHidden == true)
        bar.removeBadge(index: 0)
        bar.setup(configs: configs(["b", "a"]))
        bar.invalidateLayout()
        XCTAssertTrue(bar.items[0].imageContent.badge == nil || bar.items[0].imageContent.badge?.isHidden == true)
    }


    func testDragWithoutPersistentSelectionSurfaceCommitsOnlyOnRelease() {
        var motion = PTTabBarSelectionAnimationConfiguration()
        motion.style = .none
        motion.allowsInteractiveDragging = true
        motion.allowsHapticFeedback = false
        let appearance = PTTabBarAppearance(normalColor: .systemGray, selectedColor: .systemRed,
            layout: PTTabBarLayoutAppearance(tabSelectedMetail: false, selectionAnimationConfiguration: motion))
        let bar = PTTabBarView(frame: CGRect(x: 0, y: 0, width: 390, height: 70), appearance: appearance)
        let contents = (0..<3).map { _ in ReentrantContent() }
        bar.setup(configs: contents.enumerated().map { index, content in
            PTTabBarItemConfig(identifier: String(index), title: "Tab \(index)",
                content: content, viewController: UIViewController())
        })
        bar.invalidateLayout()
        var selections: [Int] = []
        var mediaUpdates = 0
        bar.didSelectIndex = { selections.append($0) }
        contents.forEach { $0.onSelection = { _ in mediaUpdates += 1 } }
        let item = bar.items[2]
        let point = item.convert(CGPoint(x: item.bounds.midX, y: item.bounds.midY), to: bar)
        XCTAssertTrue(bar.selectionPanGesture.isEnabled)
        XCTAssertTrue(bar.canTrackSelectionDrag)
        XCTAssertTrue(bar.sharedSelectionMaskView.isDescendant(of: bar))
        XCTAssertTrue(bar.sharedSelectionMaskView.isHidden)
        XCTAssertEqual(bar.selectionDragIndex(at: point), 2)
        XCTAssertTrue(bar.updateSelectionDragPreview(at: point, velocity: 400))
        XCTAssertEqual(bar.selectionPreviewIndex, 2)
        XCTAssertFalse(bar.sharedSelectionMaskView.isHidden)
        XCTAssertTrue(bar.selectionInteractionActive)
        XCTAssertEqual(item.titleLabelForLayout?.textColor, .systemRed)
        XCTAssertEqual(bar.currentIndex, 0)
        XCTAssertFalse(item.isSelectedItem)
        XCTAssertEqual(mediaUpdates, 0)
        XCTAssertTrue(selections.isEmpty)

        // Leaving the row must not choose the nearest item.
        let outside = CGPoint(x: point.x, y: -100)
        XCTAssertNil(bar.selectionDragIndex(at: outside))
        bar.finishSelectionPreview(at: bar.selectionDragIndex(at: outside), velocity: 0)
        XCTAssertNil(bar.selectionPreviewIndex)
        XCTAssertEqual(item.titleLabelForLayout?.textColor, .systemGray)
        XCTAssertTrue(bar.sharedSelectionMaskView.isHidden)
        XCTAssertEqual(bar.currentIndex, 0)
        XCTAssertTrue(selections.isEmpty)

        XCTAssertTrue(bar.updateSelectionDragPreview(at: point, velocity: 400))
        bar.finishSelectionPreview(at: bar.selectionDragIndex(at: point), velocity: 400)
        XCTAssertEqual(bar.currentIndex, 2)
        XCTAssertEqual(selections, [2])
        XCTAssertNil(bar.selectionPreviewIndex)
        XCTAssertTrue(item.isSelectedItem)
        bar.selectionAnimationConfiguration.allowsInteractiveDragging = false
        XCTAssertFalse(bar.selectionPanGesture.isEnabled)
        XCTAssertFalse(bar.updateSelectionDragPreview(at: point, velocity: 400))
    }

    func testDragTracksGlassAndVetoRestoresActualSelection() {
        var motion = PTTabBarSelectionAnimationConfiguration()
        motion.style = .none
        motion.allowsInteractiveDragging = true
        let bar = PTTabBarView(frame: CGRect(x: 0, y: 0, width: 390, height: 70),
            appearance: PTTabBarAppearance(layout: PTTabBarLayoutAppearance(
                tab26Mode: true, tabSelectedMetail: true, selectionAnimationConfiguration: motion)))
        bar.setup(configs: (0..<3).map { index in
            PTTabBarItemConfig(identifier: String(index), title: "Tab \(index)",
                content: ProbeContent(), viewController: UIViewController())
        })
        bar.invalidateLayout()
        let initial = bar.sharedSelectionMaskView.frame
        let item = bar.items[2]
        let point = item.convert(CGPoint(x: item.bounds.midX, y: item.bounds.midY), to: bar)
        var events: [Int] = []
        bar.didSelectIndex = { events.append($0) }
        bar.shouldSelectIndex = { $0 != 2 }
        XCTAssertTrue(bar.updateSelectionDragPreview(at: point, velocity: 600))
        XCTAssertNotEqual(bar.sharedSelectionMaskView.frame, initial)
        XCTAssertEqual(bar.currentIndex, 0)
        bar.finishSelectionPreview(at: bar.selectionDragIndex(at: point), velocity: 600)
        XCTAssertEqual(bar.currentIndex, 0)
        XCTAssertEqual(bar.sharedSelectionMaskView.frame, initial)
        XCTAssertTrue(events.isEmpty)
    }

    func testDragCannotCommitOverflowRepresentativeOrIndependentAction() throws {
        let host = UIView(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
        var motion = PTTabBarSelectionAnimationConfiguration()
        motion.style = .none
        motion.allowsInteractiveDragging = true
        let bar = PTTabBarView(frame: CGRect(x: 0, y: 720, width: 390, height: 70),
            appearance: PTTabBarAppearance(layout: PTTabBarLayoutAppearance(
                tabSelectedMetail: true, selectionAnimationConfiguration: motion)))
        host.addSubview(bar)
        bar.dynamicConfiguration.overflowPolicy = .custom(maxVisibleCount: 4)
        bar.dynamicConfiguration.actionPlacement = .trailing
        bar.setup(configs: (0..<7).map { index in
            PTTabBarItemConfig(identifier: String(index), title: "Tab \(index)",
                content: ProbeContent(), viewController: UIViewController())
        }, layoutStyle: .centerRaised, centerContent: ProbeContent())
        bar.invalidateLayout()
        let surface = try XCTUnwrap(bar.subviews.compactMap { $0 as? PTTabBarDynamicSurface }.first)
        let representativeID = try XCTUnwrap(bar.tabBarState.dynamicSelection?.state.projection.representativeID)
        let representative = try XCTUnwrap(bar.items.indices.first { String($0) == representativeID })
        let item = bar.items[representative]
        let point = item.convert(CGPoint(x: item.bounds.midX, y: item.bounds.midY), to: bar)
        let action = surface.actionButton
        let actionPoint = action.convert(CGPoint(x: action.bounds.midX, y: action.bounds.midY), to: bar)
        XCTAssertNil(bar.selectionDragIndex(at: point))
        XCTAssertNil(bar.selectionDragIndex(at: actionPoint))
        XCTAssertFalse(bar.selectionDragIndices.contains(representative))
    }


    private func makeTransientInteractionBar(
        persistent: Bool = false,
        interactionStyle: PTTabBarInteractionSurfaceStyle = .glass,
        animationStyle: PTTabBarSelectionAnimationStyle = .liquid
    ) -> PTTabBarView {
        var motion = PTTabBarSelectionAnimationConfiguration()
        motion.style = animationStyle
        motion.interactionSurfaceStyle = interactionStyle
        motion.allowsTransientSelectionSurface = true
        motion.allowsInteractiveDragging = true
        motion.allowsHapticFeedback = false
        motion.interactionSurfaceFadeDuration = 0
        let bar = PTTabBarView(frame: CGRect(x: 0, y: 0, width: 390, height: 70),
            appearance: PTTabBarAppearance(visualStyle: .classic, layout: PTTabBarLayoutAppearance(
                tabSelectedMetail: persistent, tabSelectedMetailStyle: .classic,
                selectionAnimationConfiguration: motion)))
        bar.setup(configs: (0..<3).map { index in
            PTTabBarItemConfig(identifier: String(index), title: "Tab \(index)",
                content: ProbeContent(), viewController: UIViewController())
        })
        bar.invalidateLayout()
        return bar
    }

    func testTransientTapAnimatesFromCommittedSlotAndHidesAfterCompletion() throws {
        let bar = makeTransientInteractionBar(animationStyle: .slide)
        let surface = bar.sharedSelectionMaskView
        let oldFrame = surface.frame
        XCTAssertTrue(surface.isHidden)
        XCTAssertFalse(oldFrame.isEmpty)
        var events: [Int] = []
        bar.didSelectIndex = { events.append($0) }
        bar.items[2].sendActions(for: .touchUpInside)
        XCTAssertEqual(bar.currentIndex, 2)
        XCTAssertEqual(events, [2])
        if !UIAccessibility.isReduceMotionEnabled && UIView.areAnimationsEnabled {
            XCTAssertFalse(surface.isHidden)
            XCTAssertTrue(bar.selectionInteractionActive)
            let animator = try XCTUnwrap(bar.selectionAnimator)
            XCTAssertNotEqual(bar.selectionTargetFrame, oldFrame)
            animator.stopAnimation(false)
            animator.finishAnimation(at: .end)
        }
        XCTAssertTrue(surface.isHidden)
        XCTAssertFalse(bar.selectionInteractionActive)
        XCTAssertNil(bar.selectionAnimator)
        XCTAssertTrue(surface === bar.sharedSelectionMaskView)
    }

    func testTransientDragVetoAndCancelReturnToHiddenIdleState() {
        let bar = makeTransientInteractionBar(animationStyle: .none)
        let item = bar.items[2]
        let point = item.convert(CGPoint(x: item.bounds.midX, y: item.bounds.midY), to: bar)
        let oldFrame = bar.sharedSelectionMaskView.frame
        bar.shouldSelectIndex = { $0 != 2 }
        XCTAssertTrue(bar.updateSelectionDragPreview(at: point, velocity: 500))
        XCTAssertFalse(bar.sharedSelectionMaskView.isHidden)
        XCTAssertNotEqual(bar.sharedSelectionMaskView.frame, oldFrame)
        bar.finishSelectionPreview(at: 2, velocity: 500)
        XCTAssertEqual(bar.currentIndex, 0)
        XCTAssertTrue(bar.sharedSelectionMaskView.isHidden)
        XCTAssertEqual(bar.sharedSelectionMaskView.frame, oldFrame)
        XCTAssertTrue(bar.updateSelectionDragPreview(at: point, velocity: 500))
        bar.cancelSelectionPreview()
        XCTAssertNil(bar.selectionPreviewIndex)
        XCTAssertTrue(bar.sharedSelectionMaskView.isHidden)
        XCTAssertFalse(bar.selectionInteractionActive)
    }

    func testPersistentMaterialRestoresAfterExplicitInteractionMaterial() {
        let bar = makeTransientInteractionBar(persistent: true)
        XCTAssertEqual(bar.selectedSurfaceVisualStyle, .classic)
        XCTAssertEqual(bar.interactionSelectionVisualStyle, .glass)
        XCTAssertNil(bar.sharedMaskGlassView.effect)
        XCTAssertFalse(bar.sharedSelectionMaskView.isHidden)
        bar.beginSelectionInteraction()
        XCTAssertTrue(bar.selectionInteractionActive)
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), !UIAccessibility.isReduceTransparencyEnabled {
            XCTAssertTrue(bar.sharedMaskGlassView.effect is UIGlassEffect)
        }
        #endif
        bar.settleSelectionSurface(animated: false)
        XCTAssertFalse(bar.selectionInteractionActive)
        XCTAssertNil(bar.sharedMaskGlassView.effect)
        XCTAssertFalse(bar.sharedSelectionMaskView.isHidden)
    }

    func testTransientOptOutAndRuntimeReenableKeepItemIdentity() {
        let bar = makeTransientInteractionBar(animationStyle: .none)
        let item = bar.items[1]
        let point = item.convert(CGPoint(x: item.bounds.midX, y: item.bounds.midY), to: bar)
        XCTAssertTrue(bar.updateSelectionDragPreview(at: point, velocity: 0))
        bar.selectionAnimationConfiguration.allowsTransientSelectionSurface = false
        XCTAssertNil(bar.selectionPreviewIndex)
        XCTAssertNil(bar.sharedSelectionMaskView.superview)
        XCTAssertTrue(bar.canTrackSelectionDrag)
        XCTAssertTrue(bar.updateSelectionDragPreview(at: point, velocity: 0))
        bar.finishSelectionPreview(at: 1, velocity: 0)
        XCTAssertEqual(bar.currentIndex, 1)
        bar.selectionAnimationConfiguration.allowsTransientSelectionSurface = true
        bar.invalidateLayout()
        XCTAssertTrue(bar.sharedSelectionMaskView.isDescendant(of: bar))
        XCTAssertTrue(bar.sharedSelectionMaskView.isHidden)
        XCTAssertTrue(bar.items[1] === item)
        bar.selectionAnimationConfiguration.interactionSurfaceStyle = .none
        XCTAssertNil(bar.sharedSelectionMaskView.superview)
        XCTAssertTrue(bar.canTrackSelectionDrag)
    }

    func testTransientPressAndMiniClearInteractionState() {
        let bar = makeTransientInteractionBar()
        if !UIAccessibility.isReduceMotionEnabled {
            bar.beginSelectionPress(at: 0)
            XCTAssertTrue(bar.selectionPressActive)
            XCTAssertFalse(bar.sharedSelectionMaskView.isHidden)
        }
        bar.toggleMinimize(isMinimized: true, selectedIndex: 0)
        XCTAssertFalse(bar.selectionPressActive)
        XCTAssertFalse(bar.selectionInteractionActive)
        XCTAssertTrue(bar.sharedSelectionMaskView.isHidden)
        XCTAssertNil(bar.selectionAnimator)
        XCTAssertNil(bar.selectionFadeAnimator)
        bar.toggleMinimize(isMinimized: false, selectedIndex: 0)
        bar.invalidateLayout()
        XCTAssertTrue(bar.sharedSelectionMaskView.isHidden)
        XCTAssertEqual(bar.currentIndex, 0)
    }

    func testTransientFadeCannotHideNewInteraction() throws {
        let bar = makeTransientInteractionBar(animationStyle: .slide)
        bar.selectionAnimationConfiguration.interactionSurfaceFadeDuration = 0.2
        bar.beginSelectionInteraction()
        XCTAssertFalse(bar.sharedSelectionMaskView.isHidden)
        bar.settleSelectionSurface(animated: true)
        let previousFade = bar.selectionFadeAnimator
        bar.beginSelectionInteraction()
        XCTAssertNil(bar.selectionFadeAnimator)
        XCTAssertTrue(bar.selectionInteractionActive)
        XCTAssertFalse(bar.sharedSelectionMaskView.isHidden)
        XCTAssertEqual(bar.sharedSelectionMaskView.alpha, 1)
        if let previousFade {
            XCTAssertFalse(previousFade === bar.selectionFadeAnimator)
        }
        bar.interruptSelectionAnimation()
        XCTAssertTrue(bar.sharedSelectionMaskView.isHidden)
        XCTAssertFalse(bar.selectionInteractionActive)
    }


    func testElasticTrackerIsReleasedWhenDragCancelsOrPolicyChanges() throws {
        let bar = makeTransientInteractionBar()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
        window.addSubview(bar)
        defer { bar.removeFromSuperview() }
        bar.invalidateLayout()
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let item = bar.items[2]
        let point = item.convert(CGPoint(x: item.bounds.midX, y: item.bounds.midY), to: bar)
        XCTAssertTrue(bar.updateSelectionDragPreview(at: point, velocity: 600))
        XCTAssertNotNil(bar.selectionDragMotion)
        XCTAssertNotNil(bar.selectionDragDisplayLink)
        XCTAssertEqual(bar.currentIndex, 0)
        bar.cancelSelectionPreview()
        XCTAssertNil(bar.selectionDragDisplayLink)
        XCTAssertNil(bar.selectionDragMotion)
        XCTAssertTrue(bar.sharedSelectionMaskView.isHidden)
        XCTAssertTrue(bar.updateSelectionDragPreview(at: point, velocity: 600))
        bar.selectionAnimationConfiguration.allowsElasticDragTracking = false
        XCTAssertNil(bar.selectionDragDisplayLink)
        XCTAssertNil(bar.selectionDragMotion)
        XCTAssertTrue(bar.updateSelectionDragPreview(at: point, velocity: 600))
        XCTAssertNil(bar.selectionDragDisplayLink)
        bar.cancelSelectionPreview()
        XCTAssertEqual(bar.currentIndex, 0)
    }

    func testElasticTrackingStopsOnWindowDetach() {
        let bar = makeTransientInteractionBar()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
        window.addSubview(bar)
        bar.invalidateLayout()
        let item = bar.items[1]
        let point = item.convert(CGPoint(x: item.bounds.midX, y: item.bounds.midY), to: bar)
        XCTAssertTrue(bar.updateSelectionDragPreview(at: point, velocity: 300))
        bar.removeFromSuperview()
        XCTAssertNil(bar.selectionDragDisplayLink)
        XCTAssertNil(bar.selectionDragMotion)
        XCTAssertNil(bar.selectionPreviewIndex)
        XCTAssertTrue(bar.sharedSelectionMaskView.isHidden)
    }

}
