//
//  PTCollectionPerformanceDiagnostics.swift
//  PooTools
//
//  English: Opt-in, bounded counters for PTCollectionView performance work.
//  Español: Contadores acotados y opt-in para el rendimiento de PTCollectionView.
//  中文：PTCollectionView 的可选、有界性能计数器。
//

import Foundation

/// A compact, payload-free snapshot of collection performance counters.
///
/// The counters are intentionally additive and do not contain row contents,
/// model objects, URLs, or user supplied strings. They are safe to export from
/// a Demo/Lab without making the diagnostic path part of the collection API.
public struct PTCollectionPerformanceSnapshot: Sendable, Equatable {
    public let snapshotBuildCount: Int
    public let snapshotBuildNanoseconds: UInt64
    public let snapshotApplyCount: Int
    public let snapshotApplyNanoseconds: UInt64
    public let fullModelMaterializationCount: Int
    public let lookupCount: Int
    public let geometryAttributeQueryCount: Int
    public let geometryItemCount: Int
    public let layoutCacheHitCount: Int
    public let layoutCacheMissCount: Int
    public let prefetchRequestCount: Int
    public let skeletonReadCount: Int
    public let skeletonTickCount: Int

    public init(snapshotBuildCount: Int = 0,
                snapshotBuildNanoseconds: UInt64 = 0,
                snapshotApplyCount: Int = 0,
                snapshotApplyNanoseconds: UInt64 = 0,
                fullModelMaterializationCount: Int = 0,
                lookupCount: Int = 0,
                geometryAttributeQueryCount: Int = 0,
                geometryItemCount: Int = 0,
                layoutCacheHitCount: Int = 0,
                layoutCacheMissCount: Int = 0,
                prefetchRequestCount: Int = 0,
                skeletonReadCount: Int = 0,
                skeletonTickCount: Int = 0) {
        self.snapshotBuildCount = snapshotBuildCount
        self.snapshotBuildNanoseconds = snapshotBuildNanoseconds
        self.snapshotApplyCount = snapshotApplyCount
        self.snapshotApplyNanoseconds = snapshotApplyNanoseconds
        self.fullModelMaterializationCount = fullModelMaterializationCount
        self.lookupCount = lookupCount
        self.geometryAttributeQueryCount = geometryAttributeQueryCount
        self.geometryItemCount = geometryItemCount
        self.layoutCacheHitCount = layoutCacheHitCount
        self.layoutCacheMissCount = layoutCacheMissCount
        self.prefetchRequestCount = prefetchRequestCount
        self.skeletonReadCount = skeletonReadCount
        self.skeletonTickCount = skeletonTickCount
    }
}

@MainActor
final class PTCollectionPerformanceDiagnostics {
    enum Metric: Int, CaseIterable {
        case snapshotBuild
        case snapshotApply
        case fullModelMaterialization
        case lookup
        case geometryAttributeQuery
        case geometryItem
        case layoutCacheHit
        case layoutCacheMiss
        case prefetchRequest
        case skeletonRead
        case skeletonTick
    }

    private struct OpenSample {
        let metric: Metric
        let start: UInt64
    }

    private(set) var isEnabled = false
    private var counts = Array(repeating: 0, count: Metric.allCases.count)
    private var durations = Array(repeating: UInt64(0), count: Metric.allCases.count)
    private var openSamples: [UInt64: OpenSample] = [:]
    private var nextToken: UInt64 = 0
    private let maximumOpenSamples = 64

    func setEnabled(_ enabled: Bool) {
        guard isEnabled != enabled else { return }
        isEnabled = enabled
        reset()
    }

    func reset() {
        counts = Array(repeating: 0, count: Metric.allCases.count)
        durations = Array(repeating: UInt64(0), count: Metric.allCases.count)
        openSamples.removeAll(keepingCapacity: true)
    }

    @discardableResult
    func begin(_ metric: Metric) -> UInt64? {
        guard isEnabled, openSamples.count < maximumOpenSamples else { return nil }
        nextToken &+= 1
        if nextToken == 0 { nextToken = 1 }
        let token = nextToken
        openSamples[token] = OpenSample(metric: metric,
                                        start: DispatchTime.now().uptimeNanoseconds)
        return token
    }

    func end(_ token: UInt64?) {
        guard isEnabled, let token, let sample = openSamples.removeValue(forKey: token) else { return }
        let now = DispatchTime.now().uptimeNanoseconds
        let elapsed = now >= sample.start ? now - sample.start : 0
        let index = sample.metric.rawValue
        counts[index] += 1
        durations[index] &+= elapsed
    }

    func increment(_ metric: Metric, by amount: Int = 1) {
        guard isEnabled, amount > 0 else { return }
        counts[metric.rawValue] += amount
    }

    func snapshot() -> PTCollectionPerformanceSnapshot {
        guard isEnabled else { return PTCollectionPerformanceSnapshot() }
        return PTCollectionPerformanceSnapshot(
            snapshotBuildCount: counts[Metric.snapshotBuild.rawValue],
            snapshotBuildNanoseconds: durations[Metric.snapshotBuild.rawValue],
            snapshotApplyCount: counts[Metric.snapshotApply.rawValue],
            snapshotApplyNanoseconds: durations[Metric.snapshotApply.rawValue],
            fullModelMaterializationCount: counts[Metric.fullModelMaterialization.rawValue],
            lookupCount: counts[Metric.lookup.rawValue],
            geometryAttributeQueryCount: counts[Metric.geometryAttributeQuery.rawValue],
            geometryItemCount: counts[Metric.geometryItem.rawValue],
            layoutCacheHitCount: counts[Metric.layoutCacheHit.rawValue],
            layoutCacheMissCount: counts[Metric.layoutCacheMiss.rawValue],
            prefetchRequestCount: counts[Metric.prefetchRequest.rawValue],
            skeletonReadCount: counts[Metric.skeletonRead.rawValue],
            skeletonTickCount: counts[Metric.skeletonTick.rawValue]
        )
    }
}
