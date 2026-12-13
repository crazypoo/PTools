//
//  PTCollectionSkeletonDiagnostics.swift
//  PooTools
//
// English: Expose structure-only diagnostics without leaking rows or business data.
// Español: Expone diagnósticos estructurales sin filtrar filas ni datos de negocio.
// 中文：只提供结构诊断，不泄露 Row 或业务数据。
//

import UIKit

@MainActor
public struct PTSkeletonDiagnosticsSnapshot: Sendable {
    public let isRequested: Bool
    public let isVisible: Bool
    public let itemCount: Int
    public let sectionCount: Int
    public let animationStyle: String
    public let generation: UInt64
    public let requestToken: PTCollectionSkeletonRequestToken?
    public let committedToken: PTCollectionSkeletonRequestToken?
    public let realSnapshotApplyCount: Int
    public let realSnapshotSectionCount: Int
    public let realSnapshotItemCount: Int
    public let snapshotCommitted: Bool
    public let animationActivityCount: Int
    public let animationActivityBudget: Int

    public init(isRequested: Bool,
                isVisible: Bool,
                itemCount: Int,
                sectionCount: Int,
                animationStyle: String,
                generation: UInt64,
                requestToken: PTCollectionSkeletonRequestToken? = nil,
                committedToken: PTCollectionSkeletonRequestToken? = nil,
                realSnapshotApplyCount: Int = 0,
                realSnapshotSectionCount: Int = 0,
                realSnapshotItemCount: Int = 0,
                snapshotCommitted: Bool = false,
                animationActivityCount: Int = 0,
                animationActivityBudget: Int = 1) {
        self.isRequested = isRequested
        self.isVisible = isVisible
        self.itemCount = itemCount
        self.sectionCount = sectionCount
        self.animationStyle = animationStyle
        self.generation = generation
        self.requestToken = requestToken
        self.committedToken = committedToken
        self.realSnapshotApplyCount = realSnapshotApplyCount
        self.realSnapshotSectionCount = realSnapshotSectionCount
        self.realSnapshotItemCount = realSnapshotItemCount
        self.snapshotCommitted = snapshotCommitted
        self.animationActivityCount = animationActivityCount
        self.animationActivityBudget = animationActivityBudget
    }
}

extension PTCollectionView {
    public var skeletonDiagnostics: PTSkeletonDiagnosticsSnapshot {
        let configuration = activeSkeletonConfiguration
        let arbiter = skeletonArbiterDiagnostics()
        let snapshot = diffableDataSource?.snapshot()
        let hasAnimatedStyle = configuration?.animation.style == .shimmer || configuration?.animation.style == .pulse
        let activityCount = isSkeletonVisible && hasAnimatedStyle && !UIAccessibility.isReduceMotionEnabled ? 1 : 0
        return PTSkeletonDiagnosticsSnapshot(isRequested: presentationCoordinator.skeletonRequested,
                                             isVisible: isSkeletonVisible,
                                             itemCount: activeSkeletonItemCount ?? viewConfig.skeletonItemCount,
                                             sectionCount: configuration?.sections?.count ?? 0,
                                             animationStyle: configuration?.animation.style.rawValue ?? "none",
                                             generation: presentationCoordinator.generation,
                                             requestToken: arbiter.token,
                                             committedToken: arbiter.committedToken,
                                             realSnapshotApplyCount: snapshotApplyCount,
                                             realSnapshotSectionCount: snapshot?.numberOfSections ?? 0,
                                             realSnapshotItemCount: snapshot?.numberOfItems ?? 0,
                                             snapshotCommitted: arbiter.committedToken != nil,
                                             animationActivityCount: activityCount,
                                             animationActivityBudget: 1)
    }
}
