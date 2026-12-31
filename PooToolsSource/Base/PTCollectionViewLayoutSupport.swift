//
//  PTCollectionViewLayoutSupport.swift
//  PooTools
//
//  English: Keep pure layout cache keys outside the collection-view facade.
//  Español: Mantiene las claves puras de caché de diseño fuera de la fachada de colección.
//  中文：将纯布局缓存键从 CollectionView 门面中独立出来。
//

import UIKit

struct PTCollectionDiffThreshold {
    static let smallItem = 200
    static let mediumItem = 500
    static let largeItem = 1_000
}

struct PTCollectionWaterfallCache {
    var items: [NSCollectionLayoutGroupCustomItem] = []
    var contentHeight: CGFloat = 0
    var rowIdentifiers: [PTRowIdentifier] = []
    var columnHeights: [CGFloat] = []
    // English: Store the proof inputs for the cached prefix so append can
    // continue from the checkpoint without re-running the whole prefix.
    // 中文：保存缓存前缀的证明输入，让 append 可以从 checkpoint 继续，而不是重新计算整个前缀。
    var rowContentRevisions: [UInt64] = []
    var rowMeasurementSignatures: [UInt64] = []
}

struct PTCollectionWaterfallCacheKey: Hashable {
    let section: Int
    let sectionIdentifier: PTSectionIdentifier?
    let width: CGFloat
    let version: Int
    let layoutRevision: UInt64
    let signature: UInt64
    let traitSignature: UInt64
    let displayScale: CGFloat
    let layoutDirection: Int
    let measurementStrategyVersion: UInt64

    init(section: Int,
         width: CGFloat,
         version: Int,
         layoutRevision: UInt64 = 0,
         signature: UInt64 = 0,
         traitSignature: UInt64 = 0,
         displayScale: CGFloat = 1,
         layoutDirection: Int = 0,
         measurementStrategyVersion: UInt64 = 0) {
        self.section = section
        self.sectionIdentifier = nil
        self.width = width
        self.version = version
        self.layoutRevision = layoutRevision
        self.signature = signature
        self.traitSignature = traitSignature
        self.displayScale = displayScale
        self.layoutDirection = layoutDirection
        self.measurementStrategyVersion = measurementStrategyVersion
    }

    init(section: Int,
         sectionIdentifier: PTSectionIdentifier,
         width: CGFloat,
         version: Int,
         layoutRevision: UInt64 = 0,
         signature: UInt64 = 0,
         traitSignature: UInt64 = 0,
         displayScale: CGFloat = 1,
         layoutDirection: Int = 0,
         measurementStrategyVersion: UInt64 = 0) {
        self.section = section
        self.sectionIdentifier = sectionIdentifier
        self.width = width
        self.version = version
        self.layoutRevision = layoutRevision
        self.signature = signature
        self.traitSignature = traitSignature
        self.displayScale = displayScale
        self.layoutDirection = layoutDirection
        self.measurementStrategyVersion = measurementStrategyVersion
    }
}

// English: Waterfall geometry is more expensive than a normal section layout,
// so keep a real access-ordered cache instead of evicting an arbitrary
// Dictionary key. The cache remains MainActor-owned with the collection view.
// 中文：瀑布流几何比普通 Section 更昂贵，使用真正的访问顺序缓存，避免随机淘汰字典键。
@MainActor
final class PTCollectionWaterfallCacheStore {
    private let limit: Int
    private var values: [PTCollectionWaterfallCacheKey: PTCollectionWaterfallCache] = [:]
    private var accessOrder: [PTCollectionWaterfallCacheKey] = []

    init(limit: Int = 50) {
        self.limit = max(1, limit)
    }

    var count: Int { values.count }

    func value(for key: PTCollectionWaterfallCacheKey) -> PTCollectionWaterfallCache? {
        guard let value = values[key] else { return nil }
        touch(key)
        return value
    }

    func entries() -> [(key: PTCollectionWaterfallCacheKey, value: PTCollectionWaterfallCache)] {
        values.map { (key: $0.key, value: $0.value) }
    }

    func set(_ value: PTCollectionWaterfallCache, for key: PTCollectionWaterfallCacheKey) {
        values[key] = value
        touch(key)
        while values.count > limit, let oldest = accessOrder.first {
            accessOrder.removeFirst()
            values.removeValue(forKey: oldest)
        }
    }

    func remove(for key: PTCollectionWaterfallCacheKey) {
        values.removeValue(forKey: key)
        accessOrder.removeAll { $0 == key }
    }

    func removeAll() {
        values.removeAll(keepingCapacity: true)
        accessOrder.removeAll(keepingCapacity: true)
    }

    func removeAll(where shouldRemove: (PTCollectionWaterfallCacheKey) -> Bool) {
        let keys = values.keys.filter(shouldRemove)
        for key in keys { remove(for: key) }
    }

    private func touch(_ key: PTCollectionWaterfallCacheKey) {
        accessOrder.removeAll { $0 == key }
        accessOrder.append(key)
    }
}
