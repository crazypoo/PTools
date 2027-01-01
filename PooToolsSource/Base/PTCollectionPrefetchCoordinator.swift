//
//  PTCollectionPrefetchCoordinator.swift
//  PooTools
//
// English: Keep PhotoKit prefetch callbacks separate from collection interactions.
// Español: Mantiene las devoluciones de precarga de PhotoKit separadas de las interacciones de colección.
// 中文：将 PhotoKit 预取回调与列表交互逻辑分离。
//

import UIKit
import Photos

// English: Centralize photo prefetching so duplicate batches and stale cancellations do not reach PhotoKit.
// Español: Centraliza la precarga de fotos para que los lotes duplicados y las cancelaciones obsoletas no lleguen a PhotoKit.
// 中文：集中管理图片预取，避免重复批次和过期取消请求直接进入 PhotoKit。
@MainActor
final class PTCollectionPhotoPrefetchCoordinator {
    private struct CachedAsset {
        let asset: PHAsset
        var leaseCount: Int
        var lastUseTick: UInt64
        var isStarted: Bool
    }

    private struct Generation: Equatable {
        let modelRevision: UInt64
        let attachmentRevision: UInt64
    }

    private struct Lease {
        let generation: Generation
        let assetIdentifiers: [String]
        let targetSize: CGSize
        var isReleased: Bool
    }

    // A prefetch callback may arrive while the bounded PhotoKit cache is full.
    // Keep only the latest bounded intent so a later cancellation can never
    // manufacture an empty lease, while a later release can reattach the
    // request without requiring UIKit to repeat the prefetch callback.
    private struct QuarantinedEntry {
        let generation: Generation
        let asset: PHAsset
        let targetSize: CGSize
    }

    private let imageManager = PHCachingImageManager()
    private let maximumCachedAssets = 256
    private let maximumRetainedLeases = 1024
    private let maximumRetainedIndexPaths = 512
    private let maximumAmbiguousIndexPaths = 512
    private let maximumQuarantinedEntries = 512
    private var cachedAssets: [String: CachedAsset] = [:]
    private var cachedTargetSize: CGSize = .zero
    private var activeGeneration: Generation?
    private var nextLeaseID: UInt64 = 0
    private var leases: [UInt64: Lease] = [:]
    private var leaseIDsByIndexPath: [IndexPath: [UInt64]] = [:]
    private var indexPathByLeaseID: [UInt64: IndexPath] = [:]
    // Logical path recency is independent from physical asset recency. A
    // collection can reuse many index paths while still sharing a small set
    // of PhotoKit assets, so one limit must not evict the other blindly.
    private var lastUseTickByIndexPath: [IndexPath: UInt64] = [:]
    // A released lease at the head of a path queue means UIKit is cancelling
    // an older callback. There is no generation in UICollectionView's cancel
    // callback, so the path is conservatively shielded instead of allowing a
    // duplicate/late callback to release a newer lease.
    private var ambiguousIndexPaths = Set<IndexPath>()
    private var ambiguousIndexPathOrder: [IndexPath] = []
    private var quarantinedEntries: [IndexPath: QuarantinedEntry] = [:]
    private var quarantineOrder: [IndexPath] = []
    // Once the ambiguity budget is exhausted, fail closed for every later
    // cancel callback until a new generation or teardown. This prevents an
    // unrepresentable late callback from consuming a newer lease.
    private var cancellationQuarantineActive = false
    private var accessTick: UInt64 = 0
    // Bounded authoritative near-viewport window used while draining an
    // older quarantined intent. This prevents the drain from evicting an
    // asset that is still held by a recent visible/adjacent lease.
    private var authoritativeHotAssetIdentifiers = Set<String>()
    private var authoritativeHotIndexPaths = Set<IndexPath>()
    private var authoritativeHotAssetOrder: [String] = []
    private var authoritativeHotIndexPathOrder: [IndexPath] = []

    // Each UIKit prefetch callback owns one lease per index path. Resolving the
    // asset again during cancellation is unsafe because a Diffable snapshot may
    // have replaced the asset at that path in the meantime.
    func prefetch(entries: [(indexPath: IndexPath, asset: PHAsset)],
                 authoritativeEntries: [(indexPath: IndexPath, asset: PHAsset)],
                 targetSize: CGSize,
                 modelRevision: UInt64,
                 attachmentRevision: UInt64,
                 displayScale: CGFloat) {
        let generation = Generation(modelRevision: modelRevision,
                                    attachmentRevision: attachmentRevision)
        activateGeneration(generation)
        let normalizedSize = normalizedTargetSize(targetSize, displayScale: displayScale)
        if cachedTargetSize != .zero, cachedTargetSize != normalizedSize {
            releaseCachedAssets()
        }
        cachedTargetSize = normalizedSize

        var uniqueEntries: [(indexPath: IndexPath, asset: PHAsset)] = []
        var seenIndexPaths = Set<IndexPath>()
        for entry in entries where seenIndexPaths.insert(entry.indexPath).inserted {
            let asset = entry.asset
            guard !asset.localIdentifier.isEmpty else { continue }
            uniqueEntries.append(entry)
        }

        let windowEntries = authoritativeEntries.isEmpty ? uniqueEntries : authoritativeEntries
        setAuthoritativeWindow(windowEntries)
        let protectedAssetIdentifiers = authoritativeHotAssetIdentifiers
        let protectedIndexPaths = authoritativeHotIndexPaths
        for entry in uniqueEntries {
            let identifier = entry.asset.localIdentifier
            accessTick &+= 1
            if accessTick == 0 { accessTick = 1 }
            lastUseTickByIndexPath[entry.indexPath] = accessTick
            if hasActiveLease(for: entry.indexPath,
                              assetIdentifier: identifier,
                              generation: generation,
                              targetSize: normalizedSize) {
                touchCachedAsset(identifier, tick: accessTick)
                removeQuarantine(for: entry.indexPath)
                continue
            }
            if cachedAssets[identifier] == nil {
                ensureAssetCapacity(protecting: protectedAssetIdentifiers)
            }
            ensureLogicalCapacity(protecting: protectedIndexPaths)
            // An ambiguous path is still allowed to acquire a new lease. Its
            // cancel callback is shielded, but prefetch must not be disabled
            // for the remainder of the view lifetime.
            guard canRetainLease(for: entry.indexPath) else {
                quarantine(entry, generation: generation, targetSize: normalizedSize)
                continue
            }
            var acquiredIdentifiers: [String] = []
            if var cachedAsset = cachedAssets[identifier] {
                cachedAsset.leaseCount += 1
                cachedAsset.lastUseTick = accessTick
                cachedAssets[identifier] = cachedAsset
                acquiredIdentifiers.append(identifier)
            } else if cachedAssets.count < maximumCachedAssets {
                cachedAssets[identifier] = CachedAsset(asset: entry.asset,
                                                       leaseCount: 1,
                                                       lastUseTick: accessTick,
                                                       isStarted: false)
                acquiredIdentifiers.append(identifier)
            }

            // A full asset pool is a valid no-op. Do not retain an empty lease
            // or an index-path mapping that a later cancel could misinterpret.
            guard !acquiredIdentifiers.isEmpty else {
                // The physical pool may have been full of active but cold
                // assets. Keep the intent bounded rather than retaining an
                // empty lease that a later ambiguous cancel could consume.
                quarantine(entry, generation: generation, targetSize: normalizedSize)
                continue
            }
            removeQuarantine(for: entry.indexPath)
            let leaseID = makeLeaseID()
            leases[leaseID] = Lease(generation: generation,
                                    assetIdentifiers: acquiredIdentifiers,
                                    targetSize: normalizedSize,
                                    isReleased: false)
            leaseIDsByIndexPath[entry.indexPath, default: []].append(leaseID)
            indexPathByLeaseID[leaseID] = entry.indexPath
        }
        pruneRetiredLeasesIfNeeded()
        pruneRetiredPathMappings()
        pruneLogicalRecency()
        refreshAuthoritativeWindow()
        drainQuarantine(protectingAssetIdentifiers: protectedAssetIdentifiers,
                        protectingIndexPaths: protectedIndexPaths)
        settlePhotoKitCache()
    }

    func cancel(indexPaths: [IndexPath],
                authoritativeEntries: [(indexPath: IndexPath, asset: PHAsset)],
                targetSize: CGSize,
                displayScale: CGFloat) {
        let normalizedSize = normalizedTargetSize(targetSize, displayScale: displayScale)
        guard cachedTargetSize == .zero || cachedTargetSize == normalizedSize else {
            // This is normally a stale callback from a previous image-size
            // request. Releasing the whole cache here could tear down the new
            // request, so only an explicit removeAll may perform that cleanup.
            return
        }
        setAuthoritativeWindow(authoritativeEntriesForCancellation(authoritativeEntries,
                                                                   cancelledIndexPaths: Set(indexPaths)))
        var seenIndexPaths = Set<IndexPath>()
        for indexPath in indexPaths where seenIndexPaths.insert(indexPath).inserted {
            if cancellationQuarantineActive {
                // A callback without an identity cannot be allowed to consume
                // a newer lease. It may still retire a pending intent because
                // that intent has not acquired a physical PhotoKit lease yet.
                if !authoritativeHotIndexPaths.contains(indexPath) {
                    removeQuarantine(for: indexPath)
                }
                continue
            }
            if ambiguousIndexPaths.contains(indexPath) {
                if !authoritativeHotIndexPaths.contains(indexPath) {
                    removeQuarantine(for: indexPath)
                }
                continue
            }
            if quarantinedEntries[indexPath] != nil {
                let hasActiveLease = (leaseIDsByIndexPath[indexPath] ?? []).contains {
                    leases[$0]?.isReleased == false
                }
                let isCurrentWindow = authoritativeHotIndexPaths.contains(indexPath)
                if !isCurrentWindow {
                    removeQuarantine(for: indexPath)
                }
                if hasActiveLease && !isCurrentWindow {
                    // There is no identity in UIKit's cancellation callback.
                    // Do not guess whether this cancel belongs to the active
                    // lease or the quarantined request.
                    shieldAmbiguousPath(indexPath,
                                        leaseIDs: leaseIDsByIndexPath[indexPath] ?? [])
                }
                continue
            }
            guard var leaseIDs = leaseIDsByIndexPath[indexPath],
                  !leaseIDs.isEmpty else { continue }
            // A visible/current-window path still has a live demand even when
            // UIKit emits a cancellation for an older prefetch callback. The
            // callback has no request identity, so never release the current
            // owner merely because the path is still hot.
            if authoritativeHotIndexPaths.contains(indexPath) {
                continue
            }
            let activeLeaseIDs = leaseIDs.filter { leaseID in
                guard let lease = leases[leaseID] else { return false }
                return !lease.isReleased
            }
            // More than one queued lease (or a released tombstone beside an
            // active lease) is not attributable to this identity-free cancel.
            // Preserve the queue and fail closed for this path.
            guard activeLeaseIDs.count == 1, leaseIDs.count == 1 else {
                shieldAmbiguousPath(indexPath, leaseIDs: leaseIDs)
                continue
            }
            let leaseID = leaseIDs[0]
            guard let lease = leases[leaseID] else {
                // The mapping is stale but the callback is still ambiguous;
                // shield this path rather than looking at a newer lease.
                shieldAmbiguousPath(indexPath, leaseIDs: leaseIDs)
                continue
            }
            guard !lease.isReleased,
                  lease.generation == activeGeneration,
                  lease.targetSize == normalizedSize else {
                // Never walk past an old tombstone. A late A cancellation must
                // not consume the newer B lease for the same IndexPath.
                shieldAmbiguousPath(indexPath, leaseIDs: leaseIDs)
                continue
            }

            leaseIDs.removeFirst()
            if leaseIDs.isEmpty {
                leaseIDsByIndexPath.removeValue(forKey: indexPath)
            } else {
                leaseIDsByIndexPath[indexPath] = leaseIDs
            }
            leases.removeValue(forKey: leaseID)
            indexPathByLeaseID.removeValue(forKey: leaseID)
            release(assetIdentifiers: lease.assetIdentifiers, targetSize: lease.targetSize)
        }
        pruneRetiredLeasesIfNeeded()
        pruneRetiredPathMappings()
        pruneLogicalRecency()
        refreshAuthoritativeWindow()
        drainQuarantine(protectingAssetIdentifiers: authoritativeHotAssetIdentifiers,
                        protectingIndexPaths: authoritativeHotIndexPaths)
        settlePhotoKitCache()
    }

    func removeAll() {
        // Cache cleanup is intentionally not a callback-evidence teardown.
        // UIKit may still deliver a cancellation for an older index-path
        // occupant after a reset or memory warning; keep released tombstones
        // and path queues so that callback cannot consume a newer lease.
        quarantinedEntries.removeAll(keepingCapacity: true)
        quarantineOrder.removeAll(keepingCapacity: true)
        clearAuthoritativeWindow()
        releaseCachedAssets()
        pruneRetiredLeasesIfNeeded()
        pruneLogicalRecency()
    }

    /// Releases the physical PhotoKit cache when the collection temporarily
    /// leaves a window, but deliberately keeps callback tombstones and path
    /// queues. UIKit can deliver a cancellation after detach; clearing the
    /// evidence here would let that old callback consume a new lease after
    /// reattachment.
    func detach() {
        quarantinedEntries.removeAll(keepingCapacity: true)
        quarantineOrder.removeAll(keepingCapacity: true)
        clearAuthoritativeWindow()
        releaseCachedAssets()
        pruneRetiredLeasesIfNeeded()
        pruneRetiredPathMappings()
        pruneLogicalRecency()
    }

    /// Clear callback evidence only when the collection leaves its lifecycle
    /// session for good. `removeAll()` is deliberately weaker because it is
    /// also used for memory pressure and structural refreshes.
    func teardown() {
        releaseCachedAssets()
        leases.removeAll(keepingCapacity: false)
        leaseIDsByIndexPath.removeAll(keepingCapacity: false)
        indexPathByLeaseID.removeAll(keepingCapacity: false)
        lastUseTickByIndexPath.removeAll(keepingCapacity: false)
        ambiguousIndexPaths.removeAll(keepingCapacity: false)
        ambiguousIndexPathOrder.removeAll(keepingCapacity: false)
        quarantinedEntries.removeAll(keepingCapacity: false)
        quarantineOrder.removeAll(keepingCapacity: false)
        cancellationQuarantineActive = false
        accessTick = 0
        authoritativeHotAssetIdentifiers.removeAll(keepingCapacity: false)
        authoritativeHotIndexPaths.removeAll(keepingCapacity: false)
        authoritativeHotAssetOrder.removeAll(keepingCapacity: false)
        authoritativeHotIndexPathOrder.removeAll(keepingCapacity: false)
        activeGeneration = nil
    }

    private func activateGeneration(_ generation: Generation) {
        guard activeGeneration != generation else { return }
        quarantinedEntries.removeAll(keepingCapacity: true)
        quarantineOrder.removeAll(keepingCapacity: true)
        clearAuthoritativeWindow()
        // A model/size generation change is not proof that UIKit stopped
        // delivering callbacks from the previous generation. Only final
        // teardown may discard the callback shield.
        activeGeneration = generation
        for (leaseID, var lease) in Array(leases) where !lease.isReleased && lease.generation != generation {
            release(assetIdentifiers: lease.assetIdentifiers, targetSize: lease.targetSize)
            lease.isReleased = true
            leases[leaseID] = lease
            if let indexPath = indexPathByLeaseID[leaseID] {
                shieldAmbiguousPath(indexPath, leaseIDs: leaseIDsByIndexPath[indexPath] ?? [])
            }
        }
        pruneRetiredLeasesIfNeeded()
        pruneRetiredPathMappings()
        pruneLogicalRecency()
    }

    private func releaseCachedAssets() {
        if !cachedAssets.isEmpty {
            let assets = cachedAssets.values
                .filter { $0.isStarted }
                .map(\.asset)
            let targetSize = cachedTargetSize
            cachedAssets.removeAll(keepingCapacity: false)
            cachedTargetSize = .zero
            imageManager.stopCachingImages(for: assets,
                                           targetSize: targetSize,
                                           contentMode: .aspectFill,
                                           options: nil)
        } else {
            cachedTargetSize = .zero
        }
        for leaseID in Array(leases.keys) {
            guard var lease = leases[leaseID], !lease.isReleased else { continue }
            lease.isReleased = true
            leases[leaseID] = lease
            if let indexPath = indexPathByLeaseID[leaseID] {
                shieldAmbiguousPath(indexPath, leaseIDs: leaseIDsByIndexPath[indexPath] ?? [])
            }
        }
        pruneRetiredLeasesIfNeeded()
        pruneRetiredPathMappings()
        pruneLogicalRecency()
    }

    private func release(assetIdentifiers: [String], targetSize: CGSize) {
        guard !assetIdentifiers.isEmpty else { return }
        var assetsToStop: [PHAsset] = []
        for identifier in Set(assetIdentifiers) {
            guard var cachedAsset = cachedAssets[identifier] else { continue }
            cachedAsset.leaseCount -= 1
            if cachedAsset.leaseCount <= 0 {
                cachedAssets.removeValue(forKey: identifier)
                if cachedAsset.isStarted {
                    assetsToStop.append(cachedAsset.asset)
                }
            } else {
                cachedAssets[identifier] = cachedAsset
            }
        }
        guard !assetsToStop.isEmpty else { return }
        imageManager.stopCachingImages(for: assetsToStop,
                                       targetSize: targetSize,
                                       contentMode: .aspectFill,
                                       options: nil)
    }

    private func touchCachedAsset(_ identifier: String, tick: UInt64) {
        guard var cachedAsset = cachedAssets[identifier] else { return }
        cachedAsset.lastUseTick = tick
        cachedAssets[identifier] = cachedAsset
    }

    /// Reclaims a cold physical asset before a new near-viewport intent is
    /// rejected. This is an authoritative hot-window eviction: a lease that
    /// loses its asset is retired and its path becomes conservatively shielded,
    /// so an old UIKit cancel cannot consume a later occupant.
    private func ensureAssetCapacity(protecting hotIdentifiers: Set<String>) {
        guard cachedAssets.count >= maximumCachedAssets else { return }
        let candidate = cachedAssets.values
            .filter { !hotIdentifiers.contains($0.asset.localIdentifier) }
            .min { $0.lastUseTick < $1.lastUseTick }
        guard let candidate else { return }
        evictCachedAsset(identifier: candidate.asset.localIdentifier)
    }

    private func evictCachedAsset(identifier: String) {
        guard let cachedAsset = cachedAssets.removeValue(forKey: identifier) else { return }
        if cachedAsset.isStarted {
            imageManager.stopCachingImages(for: [cachedAsset.asset],
                                           targetSize: cachedTargetSize,
                                           contentMode: .aspectFill,
                                           options: nil)
        }

        for (leaseID, var lease) in Array(leases) {
            guard !lease.isReleased,
                  lease.assetIdentifiers.contains(identifier) else { continue }
            release(assetIdentifiers: lease.assetIdentifiers,
                    targetSize: lease.targetSize)
            lease.isReleased = true
            leases[leaseID] = lease
            if let indexPath = indexPathByLeaseID[leaseID] {
                shieldAmbiguousPath(indexPath,
                                    leaseIDs: leaseIDsByIndexPath[indexPath] ?? [])
            }
        }
        pruneRetiredLeasesIfNeeded()
        pruneRetiredPathMappings()
    }

    private func hasActiveLease(for indexPath: IndexPath,
                                assetIdentifier: String,
                                generation: Generation,
                                targetSize: CGSize) -> Bool {
        (leaseIDsByIndexPath[indexPath] ?? []).contains { leaseID in
            guard let lease = leases[leaseID],
                  !lease.isReleased,
                  lease.generation == generation,
                  lease.targetSize == targetSize else { return false }
            return lease.assetIdentifiers.contains(assetIdentifier)
        }
    }

    private func quarantine(_ entry: (indexPath: IndexPath, asset: PHAsset),
                            generation: Generation,
                            targetSize: CGSize) {
        guard generation == activeGeneration,
              !entry.asset.localIdentifier.isEmpty else { return }
        if !pathHasActiveLease(entry.indexPath) {
            lastUseTickByIndexPath.removeValue(forKey: entry.indexPath)
        }
        if quarantinedEntries[entry.indexPath] == nil {
            quarantineOrder.append(entry.indexPath)
        }
        quarantinedEntries[entry.indexPath] = QuarantinedEntry(generation: generation,
                                                               asset: entry.asset,
                                                               targetSize: targetSize)
        while quarantineOrder.count > maximumQuarantinedEntries {
            let removed = quarantineOrder.removeFirst()
            quarantinedEntries.removeValue(forKey: removed)
            if !pathHasActiveLease(removed) {
                lastUseTickByIndexPath.removeValue(forKey: removed)
            }
            // An evicted intent still needs a bounded tombstone. Otherwise a
            // late cancel for this path could consume a future lease at the
            // same IndexPath.
            shieldAmbiguousPath(removed,
                                leaseIDs: leaseIDsByIndexPath[removed] ?? [])
        }
    }

    private func removeQuarantine(for indexPath: IndexPath) {
        quarantinedEntries.removeValue(forKey: indexPath)
        quarantineOrder.removeAll { $0 == indexPath }
    }

    private func drainQuarantine(protectingAssetIdentifiers: Set<String>,
                                 protectingIndexPaths: Set<IndexPath>) {
        guard let generation = activeGeneration,
              cachedTargetSize != .zero,
              !quarantineOrder.isEmpty else { return }

        let orderedQuarantine = quarantineOrder.sorted { lhs, rhs in
            let lhsHot = protectingIndexPaths.contains(lhs)
            let rhsHot = protectingIndexPaths.contains(rhs)
            if lhsHot != rhsHot { return lhsHot && !rhsHot }
            return (lastUseTickByIndexPath[lhs] ?? 0) > (lastUseTickByIndexPath[rhs] ?? 0)
        }
        for indexPath in orderedQuarantine {
            guard let entry = quarantinedEntries[indexPath] else {
                quarantineOrder.removeAll { $0 == indexPath }
                continue
            }
            guard entry.generation == generation, entry.targetSize == cachedTargetSize else {
                removeQuarantine(for: indexPath)
                continue
            }
            ensureLogicalCapacity(protecting: protectingIndexPaths.union([indexPath]))
            guard canRetainLease(for: indexPath) else {
                continue
            }

            let identifier = entry.asset.localIdentifier
            accessTick &+= 1
            if accessTick == 0 { accessTick = 1 }
            lastUseTickByIndexPath[indexPath] = accessTick
            var acquiredIdentifiers: [String] = []
            if var cachedAsset = cachedAssets[identifier] {
                cachedAsset.leaseCount += 1
                cachedAsset.lastUseTick = accessTick
                cachedAssets[identifier] = cachedAsset
                acquiredIdentifiers.append(identifier)
            } else {
                ensureAssetCapacity(protecting: protectingAssetIdentifiers.union([identifier]))
                if cachedAssets.count < maximumCachedAssets {
                    cachedAssets[identifier] = CachedAsset(asset: entry.asset,
                                                           leaseCount: 1,
                                                           lastUseTick: accessTick,
                                                           isStarted: false)
                    acquiredIdentifiers.append(identifier)
                }
            }
            guard !acquiredIdentifiers.isEmpty else {
                continue
            }

            removeQuarantine(for: indexPath)
            let leaseID = makeLeaseID()
            leases[leaseID] = Lease(generation: generation,
                                    assetIdentifiers: acquiredIdentifiers,
                                    targetSize: cachedTargetSize,
                                    isReleased: false)
            leaseIDsByIndexPath[indexPath, default: []].append(leaseID)
            indexPathByLeaseID[leaseID] = indexPath
        }
        pruneRetiredLeasesIfNeeded()
        pruneRetiredPathMappings()
    }

    /// Completes one physical PhotoKit transaction after all logical lease
    /// changes and evictions have settled. Only assets still retained by the
    /// final ledger are started, and an asset is stopped only if it was really
    /// started earlier in this coordinator.
    private func settlePhotoKitCache() {
        guard cachedTargetSize != .zero else { return }
        let pending = cachedAssets.values.filter { !$0.isStarted }
        guard !pending.isEmpty else { return }

        let assets = pending.map(\.asset)
        imageManager.startCachingImages(for: assets,
                                        targetSize: cachedTargetSize,
                                        contentMode: .aspectFill,
                                        options: nil)
        for asset in assets {
            let identifier = asset.localIdentifier
            guard var cachedAsset = cachedAssets[identifier] else { continue }
            cachedAsset.isStarted = true
            cachedAssets[identifier] = cachedAsset
        }
    }

    private func makeLeaseID() -> UInt64 {
        nextLeaseID &+= 1
        if nextLeaseID == 0 { nextLeaseID = 1 }
        return nextLeaseID
    }

    private func pathHasActiveLease(_ indexPath: IndexPath) -> Bool {
        (leaseIDsByIndexPath[indexPath] ?? []).contains {
            leases[$0]?.isReleased == false
        }
    }

    private func pruneLogicalRecency() {
        let activePaths = Set(leaseIDsByIndexPath.keys.filter { pathHasActiveLease($0) })
        lastUseTickByIndexPath = lastUseTickByIndexPath.filter {
            activePaths.contains($0.key)
        }
    }

    /// Cancellation callbacks do not carry the request identity. Keep the
    /// supplied visible window first, then retain only still-active,
    /// non-cancelled logical paths in recent-use order. This preserves a
    /// nearby prefetch lease without restoring the unbounded historical union
    /// that V7 removed.
    private func authoritativeEntriesForCancellation(
        _ visibleEntries: [(indexPath: IndexPath, asset: PHAsset)],
        cancelledIndexPaths: Set<IndexPath>
    ) -> [(indexPath: IndexPath, asset: PHAsset)] {
        var result: [(indexPath: IndexPath, asset: PHAsset)] = []
        var seen = Set<IndexPath>()
        for entry in visibleEntries where seen.insert(entry.indexPath).inserted {
            result.append(entry)
        }

        let recentActivePaths = leaseIDsByIndexPath.keys
            .filter { !cancelledIndexPaths.contains($0) && !seen.contains($0) && pathHasActiveLease($0) }
            .sorted { (lastUseTickByIndexPath[$0] ?? 0) > (lastUseTickByIndexPath[$1] ?? 0) }

        for indexPath in recentActivePaths.prefix(max(0, maximumRetainedIndexPaths - result.count)) {
            guard let leaseID = (leaseIDsByIndexPath[indexPath] ?? []).first(where: {
                guard let lease = leases[$0] else { return false }
                return !lease.isReleased
            }),
                  let lease = leases[leaseID],
                  let identifier = lease.assetIdentifiers.first,
                  let asset = cachedAssets[identifier]?.asset,
                  seen.insert(indexPath).inserted else { continue }
            result.append((indexPath: indexPath, asset: asset))
        }
        return result
    }

    private func setAuthoritativeWindow(_ entries: [(indexPath: IndexPath, asset: PHAsset)]) {
        var paths: [IndexPath] = []
        var seenPaths = Set<IndexPath>()
        var assets: [String] = []
        var seenAssets = Set<String>()
        for entry in entries {
            let identifier = entry.asset.localIdentifier
            guard !identifier.isEmpty,
                  seenPaths.insert(entry.indexPath).inserted else { continue }
            paths.append(entry.indexPath)
            if seenAssets.insert(identifier).inserted {
                assets.append(identifier)
            }
            accessTick &+= 1
            if accessTick == 0 { accessTick = 1 }
            lastUseTickByIndexPath[entry.indexPath] = accessTick
        }

        authoritativeHotIndexPathOrder = Array(paths.prefix(maximumRetainedIndexPaths))
        authoritativeHotIndexPaths = Set(authoritativeHotIndexPathOrder)
        authoritativeHotAssetOrder = Array(assets.prefix(maximumCachedAssets))
        authoritativeHotAssetIdentifiers = Set(authoritativeHotAssetOrder)
        refreshAuthoritativeWindow()
    }

    private func clearAuthoritativeWindow() {
        authoritativeHotAssetIdentifiers.removeAll(keepingCapacity: false)
        authoritativeHotIndexPaths.removeAll(keepingCapacity: false)
        authoritativeHotAssetOrder.removeAll(keepingCapacity: false)
        authoritativeHotIndexPathOrder.removeAll(keepingCapacity: false)
    }

    /// Keeps the protected near-viewport window derived from active leases,
    /// rather than from every historical prefetch callback.  The caller owns
    /// the current window; this method only adds the assets held by leases for
    /// those current paths and keeps both protection lists bounded.
    private func refreshAuthoritativeWindow() {
        pruneLogicalRecency()
        authoritativeHotIndexPathOrder = Array(authoritativeHotIndexPathOrder
            .filter { authoritativeHotIndexPaths.contains($0) }
            .prefix(maximumRetainedIndexPaths))
        authoritativeHotIndexPaths = Set(authoritativeHotIndexPathOrder)

        var assetOrder = authoritativeHotAssetOrder
        for indexPath in authoritativeHotIndexPathOrder {
            for leaseID in leaseIDsByIndexPath[indexPath] ?? [] {
                guard let lease = leases[leaseID], !lease.isReleased else { continue }
                for identifier in lease.assetIdentifiers where !assetOrder.contains(identifier) {
                    assetOrder.append(identifier)
                }
            }
        }
        authoritativeHotAssetOrder = Array(assetOrder.prefix(maximumCachedAssets))
        authoritativeHotAssetIdentifiers = Set(authoritativeHotAssetOrder)
    }

    private func pruneRetiredLeasesIfNeeded(reserving additionalLeaseCount: Int = 0) {
        // Reserve the slot before inserting the next lease. At exactly the
        // retention cap the old implementation calculated zero overflow and
        // rejected every subsequent prefetch forever.
        let target = max(0, maximumRetainedLeases - max(0, additionalLeaseCount))
        let overflow = leases.count - target
        guard overflow > 0 else { return }
        let retired = leases
            .filter { $0.value.isReleased }
            .map(\.key)
            .sorted()
        guard !retired.isEmpty else { return }
        for leaseID in retired.prefix(overflow) {
            leases.removeValue(forKey: leaseID)
            guard let indexPath = indexPathByLeaseID.removeValue(forKey: leaseID),
                  var IDs = leaseIDsByIndexPath[indexPath] else { continue }
            IDs.removeAll { $0 == leaseID }
            if IDs.isEmpty {
                leaseIDsByIndexPath.removeValue(forKey: indexPath)
            } else {
                leaseIDsByIndexPath[indexPath] = IDs
            }
        }
        compactLeaseMappings()
    }

    private func activeLogicalPathCount() -> Int {
        leaseIDsByIndexPath.values.reduce(into: 0) { count, IDs in
            if IDs.contains(where: { leases[$0]?.isReleased == false }) {
                count += 1
            }
        }
    }

    /// Reclaims cold logical paths whenever there is safe local cancellation
    /// evidence. A path is shielded before retirement so an old identity-free
    /// callback cannot consume the next occupant. Once the bounded shield is
    /// full, the coordinator enters global fail-closed mode and may retire any
    /// non-hot cold path because later cancels are ignored for the session.
    private func ensureLogicalCapacity(protecting hotIndexPaths: Set<IndexPath>) {
        pruneRetiredLeasesIfNeeded(reserving: 1)
        pruneRetiredPathMappings(reserving: 1)

        while leases.count >= maximumRetainedLeases
                || activeLogicalPathCount() >= maximumRetainedIndexPaths {
            guard let candidate = leaseIDsByIndexPath.keys
                .filter({ indexPath in
                    !hotIndexPaths.contains(indexPath)
                        && (leaseIDsByIndexPath[indexPath] ?? []).contains {
                            leases[$0]?.isReleased == false
                        }
                })
                .min(by: { (lastUseTickByIndexPath[$0] ?? 0) < (lastUseTickByIndexPath[$1] ?? 0) }) else {
                return
            }
            guard retireColdLogicalPath(candidate) else { return }
        }
    }

    private func retireColdLogicalPath(_ indexPath: IndexPath) -> Bool {
        guard !cancellationQuarantineActive else {
            retireLogicalPath(indexPath)
            return true
        }
        if !ambiguousIndexPaths.contains(indexPath) {
            let before = ambiguousIndexPaths.count
            shieldAmbiguousPath(indexPath,
                                leaseIDs: leaseIDsByIndexPath[indexPath] ?? [])
            if !cancellationQuarantineActive,
               !ambiguousIndexPaths.contains(indexPath),
               ambiguousIndexPaths.count == before {
                // The local shield could not represent this path yet; do not
                // reuse its IndexPath while an old cancel remains ambiguous.
                return false
            }
        }
        retireLogicalPath(indexPath)
        return true
    }

    private func retireLogicalPath(_ indexPath: IndexPath) {
        let leaseIDs = leaseIDsByIndexPath.removeValue(forKey: indexPath) ?? []
        lastUseTickByIndexPath.removeValue(forKey: indexPath)
        removeQuarantine(for: indexPath)
        for leaseID in leaseIDs {
            guard let lease = leases.removeValue(forKey: leaseID) else { continue }
            indexPathByLeaseID.removeValue(forKey: leaseID)
            guard !lease.isReleased else { continue }
            release(assetIdentifiers: lease.assetIdentifiers,
                    targetSize: lease.targetSize)
        }
    }

    private func canRetainLease(for indexPath: IndexPath) -> Bool {
        pruneRetiredLeasesIfNeeded(reserving: 1)
        pruneRetiredPathMappings(reserving: 1)
        if leases.count >= maximumRetainedLeases { return false }
        if let IDs = leaseIDsByIndexPath[indexPath],
           IDs.contains(where: { leases[$0]?.isReleased == true }) {
            shieldAmbiguousPath(indexPath, leaseIDs: IDs)
            compactLeaseMappings(removingReleasedForAmbiguousPaths: true)
        }
        let activePathCount = activeLogicalPathCount()
        if leaseIDsByIndexPath[indexPath] == nil,
           activePathCount >= maximumRetainedIndexPaths {
            return false
        }
        return true
    }

    private func compactLeaseMappings(removingReleasedForAmbiguousPaths: Bool = false) {
        for indexPath in Array(leaseIDsByIndexPath.keys) {
            guard var IDs = leaseIDsByIndexPath[indexPath] else { continue }
            IDs.removeAll {
                guard let lease = leases[$0] else { return true }
                return removingReleasedForAmbiguousPaths
                    && ambiguousIndexPaths.contains(indexPath)
                    && lease.isReleased
            }
            if IDs.isEmpty {
                leaseIDsByIndexPath.removeValue(forKey: indexPath)
            } else {
                leaseIDsByIndexPath[indexPath] = IDs
            }
        }
    }

    private func pruneRetiredPathMappings(reserving additionalPathCount: Int = 0) {
        compactLeaseMappings(removingReleasedForAmbiguousPaths: true)
        let target = max(0, maximumRetainedIndexPaths - max(0, additionalPathCount))
        guard leaseIDsByIndexPath.count > target else { return }

        let retiredPaths = leaseIDsByIndexPath.keys.filter { indexPath in
            !(leaseIDsByIndexPath[indexPath] ?? []).contains {
                leases[$0]?.isReleased == false
            }
        }
        for indexPath in retiredPaths {
            guard leaseIDsByIndexPath.count > target else { break }
            let IDs = leaseIDsByIndexPath[indexPath] ?? []
            shieldAmbiguousPath(indexPath, leaseIDs: IDs)
            leaseIDsByIndexPath.removeValue(forKey: indexPath)
            lastUseTickByIndexPath.removeValue(forKey: indexPath)
            for leaseID in IDs {
                indexPathByLeaseID.removeValue(forKey: leaseID)
            }
        }
    }

    private func shieldAmbiguousPath(_ indexPath: IndexPath, leaseIDs: [UInt64]) {
        if !ambiguousIndexPaths.contains(indexPath) {
            if ambiguousIndexPaths.count >= maximumAmbiguousIndexPaths {
                // The callback has no identity and the bounded shield cannot
                // represent another path. Ignore later cancellation callbacks
                // for the session instead of releasing an unknown newer lease.
                cancellationQuarantineActive = true
                return
            }
            ambiguousIndexPaths.insert(indexPath)
            ambiguousIndexPathOrder.append(indexPath)
        }
        while ambiguousIndexPathOrder.count > maximumAmbiguousIndexPaths {
            guard let removableIndex = ambiguousIndexPathOrder.firstIndex(where: { candidate in
                let IDs = leaseIDsByIndexPath[candidate] ?? []
                return !IDs.contains { leases[$0]?.isReleased == false }
            }) else { break }
            let removed = ambiguousIndexPathOrder.remove(at: removableIndex)
            ambiguousIndexPaths.remove(removed)
            if let IDs = leaseIDsByIndexPath.removeValue(forKey: removed) {
                for leaseID in IDs {
                    indexPathByLeaseID.removeValue(forKey: leaseID)
                }
            }
            lastUseTickByIndexPath.removeValue(forKey: removed)
        }
        // Retain the queue and active leases while the path is shielded. A
        // later cancellation for this path is ignored conservatively, so
        // removing the queue before this point could free a newer lease.
        _ = leaseIDs
    }

    private func normalizedTargetSize(_ targetSize: CGSize, displayScale: CGFloat) -> CGSize {
        let scale = max(displayScale.isFinite ? displayScale : 1, 1)
        let width = targetSize.width.isFinite ? targetSize.width : 1
        let height = targetSize.height.isFinite ? targetSize.height : 1
        return CGSize(width: min(max(width, 1) * scale, 4096),
                      height: min(max(height, 1) * scale, 4096))
    }
}

//MARK: For Photos
extension PTCollectionView:UICollectionViewDataSourcePrefetching {
    public func collectionView(_ collectionView: UICollectionView, prefetchItemsAt indexPaths: [IndexPath]) {
        let entries = photoAssetEntries(for: indexPaths)
        if !entries.isEmpty {
            let authoritativeEntries = photoAssetEntries(for: collectionView.indexPathsForVisibleItems + indexPaths)
            performanceDiagnostics.increment(.prefetchRequest)
            photoPrefetchCoordinator.prefetch(entries: entries,
                                              authoritativeEntries: authoritativeEntries,
                                              targetSize: viewConfig.previewImageSize,
                                              modelRevision: modelStore.revision,
                                              attachmentRevision: runtimeAttachmentGeneration,
                                              displayScale: collectionView.window?.screen.scale ?? UIScreen.main.scale)
        }
    }
        
    public func collectionView(_ collectionView: UICollectionView, cancelPrefetchingForItemsAt indexPaths: [IndexPath]) {
        let authoritativeEntries = photoAssetEntries(for: collectionView.indexPathsForVisibleItems)
        photoPrefetchCoordinator.cancel(indexPaths: indexPaths,
                                        authoritativeEntries: authoritativeEntries,
                                        targetSize: viewConfig.previewImageSize,
                                        displayScale: collectionView.window?.screen.scale ?? UIScreen.main.scale)
    }
}

private extension PTCollectionView {
    func photoAssetEntries(for indexPaths: [IndexPath]) -> [(indexPath: IndexPath, asset: PHAsset)] {
        guard let config = viewConfig,
              config.viewForPhoto,
              !photoAssets.isEmpty else { return [] }

        let dataSource = diffableDataSource
        let snapshot = dataSource?.snapshot()
        var seenIndexPaths = Set<IndexPath>()

        return indexPaths.compactMap { indexPath in
            guard seenIndexPaths.insert(indexPath).inserted else { return nil }
            let fallbackIndex = indexPath.item
            let snapshotIndex: Int?
            if let dataSource,
               let row = dataSource.itemIdentifier(for: indexPath) {
                snapshotIndex = snapshot?.indexOfItem(row)
            } else {
                snapshotIndex = nil
            }

            let assetIndex = snapshotIndex ?? fallbackIndex
            guard photoAssets.indices.contains(assetIndex) else { return nil }

            let asset = photoAssets[assetIndex]
            guard !asset.localIdentifier.isEmpty else { return nil }
            return (indexPath: indexPath, asset: asset)
        }
    }
}
