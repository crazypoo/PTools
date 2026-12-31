//
//  PTCollectionSkeletonCoordinator.swift
//  PooTools
//
// English: Keep skeleton presentation and geometry separate from Diffable data updates.
// Español: Mantiene la presentación y la geometría del skeleton separadas de las actualizaciones Diffable.
// 中文：将骨架展示和几何布局与 Diffable 数据更新分离。
//

import UIKit
import ObjectiveC

@MainActor
private final class PTCollectionSkeletonArbiterState {
    var nextToken: UInt64 = 0
    var activeToken: PTCollectionSkeletonRequestToken?
    var lastToken: PTCollectionSkeletonRequestToken?
    var lastCommittedToken: PTCollectionSkeletonRequestToken?
    var activePresentationGeneration: UInt64?
    var baselineSnapshotApplyCount = 0
    var baselineSnapshotItemCount = 0
    var observedSnapshotApplyCount = 0
    var observedSnapshotItemCount = 0
    var auxiliaryViewWasHidden: Bool?
    var auxiliaryViewWasInteractive: Bool?

    func makeToken() -> PTCollectionSkeletonRequestToken {
        nextToken &+= 1
        if nextToken == 0 { nextToken = 1 }
        return PTCollectionSkeletonRequestToken(rawValue: nextToken)
    }
}

@MainActor
private enum PTCollectionSkeletonArbiterAssociation {
    static var state: UInt8 = 0
}

@MainActor
private extension PTCollectionView {
    var skeletonArbiterState: PTCollectionSkeletonArbiterState {
        if let state = objc_getAssociatedObject(self, &PTCollectionSkeletonArbiterAssociation.state) as? PTCollectionSkeletonArbiterState {
            return state
        }
        let state = PTCollectionSkeletonArbiterState()
        objc_setAssociatedObject(self,
                                 &PTCollectionSkeletonArbiterAssociation.state,
                                 state,
                                 .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        return state
    }

    func skeletonSnapshotMetrics() -> (applyCount: Int, sectionCount: Int, itemCount: Int) {
        let snapshot = diffableDataSource?.snapshot()
        return (snapshotApplyCount,
                snapshot?.numberOfSections ?? 0,
                snapshot?.numberOfItems ?? 0)
    }

}

@MainActor
extension PTCollectionView {
    func skeletonArbiterDiagnostics() -> (token: PTCollectionSkeletonRequestToken?,
                                           committedToken: PTCollectionSkeletonRequestToken?,
                                           baselineApplyCount: Int,
                                           observedApplyCount: Int,
                                           baselineItemCount: Int,
                                           observedItemCount: Int) {
        let state = skeletonArbiterState
        return (state.activeToken ?? state.lastToken,
                state.lastCommittedToken,
                state.baselineSnapshotApplyCount,
                state.observedSnapshotApplyCount,
                state.baselineSnapshotItemCount,
                state.observedSnapshotItemCount)
    }

    // Snapshot completion captures this token at apply admission. A later
    // skeleton request therefore cannot be dismissed by an older apply.
    func skeletonRequestTokenForSnapshotApply() -> PTCollectionSkeletonRequestToken? {
        guard presentationCoordinator.skeletonRequested else { return nil }
        return skeletonArbiterState.activeToken
    }

    @discardableResult
    func commitSkeletonForSnapshotApply(requestToken: PTCollectionSkeletonRequestToken?,
                                        itemCount: Int) -> Bool {
        guard let requestToken,
              itemCount > 0,
              skeletonArbiterState.activeToken == requestToken,
              presentationCoordinator.skeletonRequested else { return false }
        let state = skeletonArbiterState
        let metrics = skeletonSnapshotMetrics()
        state.observedSnapshotApplyCount = metrics.applyCount
        state.observedSnapshotItemCount = itemCount
        return commitSkeleton(requestToken: requestToken)
    }
}

extension PTCollectionView {
    /// 显示独立的骨架覆盖层，不改变当前 Diffable snapshot。
    public func showSkeleton(itemCount: Int? = nil) {
        _ = beginSkeletonSession(itemCount: itemCount,
                                  configuration: viewConfig.skeletonConfiguration ?? PTCollectionSkeletonConfiguration())
    }

    /// 显示带独立几何、内容、动画和状态策略的骨架覆盖层。
    public func showSkeleton(itemCount: Int? = nil,
                             configuration: PTCollectionSkeletonConfiguration) {
        _ = beginSkeletonSession(itemCount: itemCount, configuration: configuration)
    }

    /// Starts a token-owned skeleton session. Reusing the same token is
    /// idempotent; a different token supersedes all delayed work from the old
    /// request.
    @discardableResult
    public func beginSkeletonSession(itemCount: Int? = nil,
                                     configuration: PTCollectionSkeletonConfiguration,
                                     requestToken: PTCollectionSkeletonRequestToken? = nil) -> PTCollectionSkeletonRequestToken {
        let state = skeletonArbiterState
        let token = requestToken ?? state.makeToken()
        let isSameSession = state.activeToken == token && presentationCoordinator.skeletonRequested

        if isSameSession {
            activeSkeletonConfiguration = configuration
            activeSkeletonItemCount = itemCount.map { min(max($0, 1), 50) }
            if isSkeletonVisible {
                updateSkeletonLayout()
                skeletonOverlayView.startAnimation(configuration.animation)
            }
            return token
        }

        skeletonShowTask?.cancel()
        skeletonMinimumVisibleTask?.cancel()
        activeSkeletonConfiguration = configuration
        activeSkeletonItemCount = itemCount.map { min(max($0, 1), 50) }
        state.activeToken = token
        state.lastToken = token
        state.lastCommittedToken = nil
        let generation = presentationCoordinator.beginSkeleton()
        state.activePresentationGeneration = generation
        let metrics = skeletonSnapshotMetrics()
        state.baselineSnapshotApplyCount = metrics.applyCount
        state.baselineSnapshotItemCount = metrics.itemCount
        state.observedSnapshotApplyCount = metrics.applyCount
        state.observedSnapshotItemCount = metrics.itemCount
        skeletonIsPending = configuration.showDelay > 0
        if !skeletonIsPending {
            PTUnavailableManager.hideUnavailableView(in: self)
        }

        let show = { @MainActor [weak self] in
            guard let self,
                  self.skeletonArbiterState.activeToken == token,
                  self.presentationCoordinator.isCurrent(generation),
                  self.presentationCoordinator.skeletonRequested else { return }
            self.skeletonIsPending = false
            self.isSkeletonVisible = true
            // Keep an existing loading/empty presentation during delay, then
            // atomically hand ownership to the overlay once it is visible.
            self.explicitLoadingRequested = false
            self.autoScrollCoordinator.pause()
            self.collectionView.isSkeletonPresentationSuppressed = true
            PTUnavailableManager.hideUnavailableView(in: self)
            self.skeletonVisibleSince = ContinuousClock.now
            if self.skeletonUnderlyingCollectionAlpha == nil {
                self.skeletonUnderlyingCollectionAlpha = self.collectionView.alpha
            }
            self.collectionView.alpha = 0
            self.skeletonOverlayView.isHidden = false
            self.skeletonOverlayView.alpha = 1
            self.skeletonOverlayView.isUserInteractionEnabled = configuration.interactionPolicy != .passthrough
            self.skeletonOverlayView.interactionPolicy = configuration.interactionPolicy
            let auxiliaryView = self.indexContainerView
            if auxiliaryView.superview != nil {
                let state = self.skeletonArbiterState
                if state.auxiliaryViewWasHidden == nil {
                    state.auxiliaryViewWasHidden = auxiliaryView.isHidden
                    state.auxiliaryViewWasInteractive = auxiliaryView.isUserInteractionEnabled
                }
                switch configuration.auxiliaryViewPolicy {
                case .unchanged:
                    break
                case .hideWhileVisible:
                    auxiliaryView.isHidden = true
                case .disableInteraction:
                    auxiliaryView.isUserInteractionEnabled = false
                }
            }
            self.bringSubviewToFront(self.skeletonOverlayView)
            self.updateSkeletonLayout()
            self.skeletonOverlayView.startAnimation(configuration.animation)
        }

        if configuration.showDelay > 0 {
            skeletonShowTask = Task { @MainActor [weak self] in
                defer {
                    if let self,
                       self.skeletonArbiterState.activeToken == token {
                        self.skeletonShowTask = nil
                    }
                }
                do {
                    try await Task.sleep(for: .seconds(configuration.showDelay))
                    guard !Task.isCancelled else { return }
                    show()
                } catch {
                    // Cancellation is expected when a fast request finishes
                    // before the delayed overlay becomes visible.
                }
            }
        } else {
            skeletonShowTask = nil
            show()
        }

        // Completion is driven by PTCollectionView.applySnapshot's commit
        // event. Avoid a polling task while a skeleton session is active.
        return token
    }

    /// Token-specific spelling for hosts that already own a request identity.
    public func showSkeleton(itemCount: Int? = nil,
                             configuration: PTCollectionSkeletonConfiguration,
                             requestToken: PTCollectionSkeletonRequestToken) {
        _ = beginSkeletonSession(itemCount: itemCount,
                                  configuration: configuration,
                                  requestToken: requestToken)
    }

    /// 隐藏骨架覆盖层，并按最新已提交 Snapshot 恢复 Empty 或 Content。
    public func hideSkeleton() {
        hideSkeleton(requestToken: nil)
    }

    /// Hides only the session owned by `requestToken`. A stale token is a no-op.
    public func hideSkeleton(requestToken: PTCollectionSkeletonRequestToken?) {
        let state = skeletonArbiterState
        if let requestToken, state.activeToken != requestToken {
            return
        }

        skeletonShowTask?.cancel()
        skeletonShowTask = nil
        skeletonMinimumVisibleTask?.cancel()
        skeletonMinimumVisibleTask = nil
        skeletonMinimumVisibleGeneration = nil
        let configuration = activeSkeletonConfiguration
        let token = presentationCoordinator.endSkeleton()
        state.lastToken = state.activeToken ?? state.lastToken
        state.activeToken = nil

        guard isSkeletonVisible || !skeletonOverlayView.isHidden || configuration != nil else {
            reconcilePresentation()
            return
        }

        let elapsed: TimeInterval
        if let skeletonVisibleSince {
            let components = skeletonVisibleSince.duration(to: .now).components
            elapsed = Double(components.seconds) + Double(components.attoseconds) / 1_000_000_000_000_000_000
        } else {
            elapsed = 0
        }
        let remaining = max(0, (configuration?.minimumVisibleDuration ?? 0) - elapsed)
        guard remaining > 0 else {
            finishSkeletonHide(token: token, configuration: configuration)
            return
        }

        skeletonMinimumVisibleGeneration = token
        skeletonMinimumVisibleTask = Task { @MainActor [weak self] in
            defer {
                if let self,
                   self.skeletonMinimumVisibleGeneration == token {
                    self.skeletonMinimumVisibleTask = nil
                    self.skeletonMinimumVisibleGeneration = nil
                }
            }
            do {
                try await Task.sleep(for: .seconds(remaining))
                guard !Task.isCancelled else { return }
                self?.finishSkeletonHide(token: token, configuration: configuration)
            } catch {
                // A newer generation owns the overlay after cancellation.
            }
        }
    }

    // Lifecycle teardown must not leave a delayed show/minimum-duration task
    // owning the view after it leaves the window. This path intentionally
    // aborts immediately; unlike a user-requested hide it does not animate or
    // wait for anti-flicker timing.
    func abortSkeletonSessionForLifecycle() {
        let state = skeletonArbiterState
        skeletonShowTask?.cancel()
        skeletonShowTask = nil
        skeletonMinimumVisibleTask?.cancel()
        skeletonMinimumVisibleTask = nil
        skeletonMinimumVisibleGeneration = nil

        if presentationCoordinator.skeletonRequested {
            _ = presentationCoordinator.endSkeleton()
        } else {
            presentationCoordinator.invalidate()
        }
        state.activeToken = nil
        state.activePresentationGeneration = nil
        skeletonIsPending = false
        isSkeletonVisible = false
        activeSkeletonItemCount = nil
        activeSkeletonConfiguration = nil
        skeletonVisibleSince = nil

        guard skeletonUnderlyingCollectionAlpha != nil || !skeletonOverlayView.isHidden else {
            autoScrollCoordinator.resume()
            return
        }
        skeletonOverlayView.stopShimmer()
        skeletonOverlayView.isHidden = true
        skeletonOverlayView.alpha = 1
        skeletonOverlayView.interactionPolicy = .passthrough
        skeletonOverlayView.isUserInteractionEnabled = false
        skeletonOverlayView.isAccessibilityElement = false
        collectionView.alpha = skeletonUnderlyingCollectionAlpha ?? 1
        skeletonUnderlyingCollectionAlpha = nil
        if let wasHidden = state.auxiliaryViewWasHidden {
            indexContainerView.isHidden = wasHidden
        }
        if let wasInteractive = state.auxiliaryViewWasInteractive {
            indexContainerView.isUserInteractionEnabled = wasInteractive
        }
        state.auxiliaryViewWasHidden = nil
        state.auxiliaryViewWasInteractive = nil
        autoScrollCoordinator.resume()
    }

    /// Commits the current real snapshot and dismisses the overlay. This is
    /// idempotent for a completed token and refuses stale tokens.
    @discardableResult
    public func commitSkeleton(requestToken: PTCollectionSkeletonRequestToken? = nil) -> Bool {
        let state = skeletonArbiterState
        if let requestToken {
            guard state.activeToken == requestToken else {
                return state.lastCommittedToken == requestToken
            }
            state.lastCommittedToken = requestToken
        } else if let activeToken = state.activeToken {
            state.lastCommittedToken = activeToken
        } else {
            return false
        }
        // A real non-empty snapshot is an authoritative presentation commit;
        // do not hold it behind the optional anti-flicker minimum duration.
        if var configuration = activeSkeletonConfiguration {
            configuration.minimumVisibleDuration = 0
            activeSkeletonConfiguration = configuration
        }
        hideSkeleton(requestToken: requestToken)
        return true
    }

    public func updateSkeleton(configuration: PTCollectionSkeletonConfiguration,
                               animated: Bool = true) {
        updateSkeleton(configuration: configuration, animated: animated, requestToken: nil)
    }

    /// Updates only the token-owned skeleton session. A stale update cannot
    /// resurrect or restyle a newer session.
    public func updateSkeleton(configuration: PTCollectionSkeletonConfiguration,
                               animated: Bool = true,
                               requestToken: PTCollectionSkeletonRequestToken?) {
        if let requestToken, skeletonArbiterState.activeToken != requestToken {
            return
        }
        activeSkeletonConfiguration = configuration
        if isSkeletonVisible {
            let update = { @MainActor [weak self] in
                guard let self else { return }
                if animated, configuration.transition.duration > 0 {
                    UIView.animate(withDuration: configuration.transition.duration) {
                        self.updateSkeletonLayout()
                    }
                } else {
                    self.updateSkeletonLayout()
                }
                self.skeletonOverlayView.interactionPolicy = configuration.interactionPolicy
                self.skeletonOverlayView.isUserInteractionEnabled = configuration.interactionPolicy != .passthrough
                self.skeletonOverlayView.startAnimation(configuration.animation)
            }
            update()
        }
    }

    public func invalidateSkeletonLayout() {
        updateSkeletonLayout()
    }

    private func finishSkeletonHide(token: UInt64,
                                    configuration: PTCollectionSkeletonConfiguration?) {
        guard !presentationCoordinator.skeletonRequested || presentationCoordinator.isCurrent(token) else { return }
        isSkeletonVisible = false
        skeletonIsPending = false
        activeSkeletonItemCount = nil
        activeSkeletonConfiguration = nil
        skeletonVisibleSince = nil
        skeletonMinimumVisibleTask = nil
        skeletonMinimumVisibleGeneration = nil
        let duration = configuration?.transition.duration ?? 0
        let hide = { @MainActor [weak self] in
            guard let self else { return }
            guard !self.presentationCoordinator.skeletonRequested || self.presentationCoordinator.isCurrent(token) else { return }
            self.skeletonOverlayView.stopShimmer()
            self.skeletonOverlayView.isHidden = true
            self.skeletonOverlayView.alpha = 1
            self.skeletonOverlayView.interactionPolicy = .passthrough
            self.skeletonOverlayView.isUserInteractionEnabled = false
            self.skeletonOverlayView.isAccessibilityElement = false
            self.collectionView.alpha = self.skeletonUnderlyingCollectionAlpha ?? 1
            self.skeletonUnderlyingCollectionAlpha = nil
            let state = self.skeletonArbiterState
            if let wasHidden = state.auxiliaryViewWasHidden {
                self.indexContainerView.isHidden = wasHidden
            }
            if let wasInteractive = state.auxiliaryViewWasInteractive {
                self.indexContainerView.isUserInteractionEnabled = wasInteractive
            }
            state.auxiliaryViewWasHidden = nil
            state.auxiliaryViewWasInteractive = nil
            self.explicitLoadingRequested = false
            self.autoScrollCoordinator.resume()
            self.reconcilePresentation()
        }
        if duration > 0, !UIAccessibility.isReduceMotionEnabled {
            // Reveal real content before fading the overlay to avoid a blank
            // frame during a non-empty snapshot commit.
            collectionView.alpha = skeletonUnderlyingCollectionAlpha ?? 1
            UIView.animate(withDuration: duration, animations: { [weak self] in
                self?.skeletonOverlayView.alpha = 0
            }, completion: { _ in hide() })
        } else {
            hide()
        }
    }
}

extension PTCollectionView {
    func updateSkeletonLayout() {
        guard isSkeletonVisible else { return }
        bringSubviewToFront(skeletonOverlayView)
        let configuration = activeSkeletonConfiguration ?? PTCollectionSkeletonConfiguration()
        let direction = effectiveUserInterfaceLayoutDirection
        let items = PTCollectionSkeletonLayoutResolver.resolve(bounds: skeletonOverlayView.bounds,
                                                                viewConfig: viewConfig,
                                                                configuration: configuration,
                                                                explicitItemCount: activeSkeletonItemCount,
                                                                adjustedContentInset: collectionView.adjustedContentInset,
                                                                layoutDirection: direction)
        skeletonOverlayView.render(items: items,
                                   appearance: PTSkeletonThemeDefaults.appearance ?? configuration.appearance,
                                   animation: configuration.animation,
                                   accessibilityLabel: configuration.accessibilityLabel)
    }
}

//MARK: Get something
extension PTCollectionView {
#if POOTOOLS_PAGINGCONTROL
    public func segmentScrolView() -> UIScrollView {
        collectionView
    }
#endif

    public func visibleCells() -> [UICollectionViewCell] {
        collectionView.visibleCells
    }
}

//MARK: MoveItem
extension PTCollectionView {
    public func scrolToItem(indexPath:IndexPath,position:UICollectionView.ScrollPosition) {
        collectionView.scrollToItem(at: indexPath,
                                    at: position,
                                    animated: !PTUIAccessibility.reduceMotionEnabled)
    }

    public func mtSelectItem(indexPath:IndexPath,animated:Bool,scrollPosition:UICollectionView.ScrollPosition) {
        collectionView.selectItem(at: indexPath,
                                  animated: animated && !PTUIAccessibility.reduceMotionEnabled,
                                  scrollPosition: scrollPosition)
    }
}
