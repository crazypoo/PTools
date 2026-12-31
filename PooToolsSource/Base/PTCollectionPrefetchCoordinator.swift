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
    }

    private struct Generation: Equatable {
        let modelRevision: UInt64
        let attachmentRevision: UInt64
    }

    private struct Lease {
        let generation: Generation
        let assetIdentifiers: [String]
        var isReleased: Bool
    }

    private let imageManager = PHCachingImageManager()
    private let maximumCachedAssets = 256
    private let maximumRetainedLeases = 1024
    private var cachedAssets: [String: CachedAsset] = [:]
    private var cachedTargetSize: CGSize = .zero
    private var activeGeneration: Generation?
    private var nextLeaseID: UInt64 = 0
    private var leases: [UInt64: Lease] = [:]
    private var leaseIDsByIndexPath: [IndexPath: [UInt64]] = [:]

    // Each UIKit prefetch callback owns one lease per index path. Resolving the
    // asset again during cancellation is unsafe because a Diffable snapshot may
    // have replaced the asset at that path in the meantime.
    func prefetch(entries: [(indexPath: IndexPath, asset: PHAsset)],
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

        var assetsToStart: [PHAsset] = []
        var assetsStarted = Set<String>()
        for entry in uniqueEntries {
            let identifier = entry.asset.localIdentifier
            var acquiredIdentifiers: [String] = []
            if var cachedAsset = cachedAssets[identifier] {
                cachedAsset.leaseCount += 1
                cachedAssets[identifier] = cachedAsset
                acquiredIdentifiers.append(identifier)
            } else if cachedAssets.count < maximumCachedAssets {
                cachedAssets[identifier] = CachedAsset(asset: entry.asset, leaseCount: 1)
                acquiredIdentifiers.append(identifier)
                if assetsStarted.insert(identifier).inserted {
                    assetsToStart.append(entry.asset)
                }
            }

            let leaseID = makeLeaseID()
            leases[leaseID] = Lease(generation: generation,
                                    assetIdentifiers: acquiredIdentifiers,
                                    isReleased: false)
            leaseIDsByIndexPath[entry.indexPath, default: []].append(leaseID)
        }
        pruneRetiredLeasesIfNeeded()
        guard !assetsToStart.isEmpty else { return }
        imageManager.startCachingImages(for: assetsToStart,
                                        targetSize: normalizedSize,
                                        contentMode: .aspectFill,
                                        options: nil)
    }

    func cancel(indexPaths: [IndexPath], targetSize: CGSize, displayScale: CGFloat) {
        let normalizedSize = normalizedTargetSize(targetSize, displayScale: displayScale)
        guard cachedTargetSize == .zero || cachedTargetSize == normalizedSize else {
            releaseCachedAssets()
            return
        }
        var seenIndexPaths = Set<IndexPath>()
        for indexPath in indexPaths where seenIndexPaths.insert(indexPath).inserted {
            guard var leaseIDs = leaseIDsByIndexPath[indexPath],
                  !leaseIDs.isEmpty else { continue }
            let leaseID = leaseIDs.removeFirst()
            if leaseIDs.isEmpty {
                leaseIDsByIndexPath.removeValue(forKey: indexPath)
            } else {
                leaseIDsByIndexPath[indexPath] = leaseIDs
            }

            guard let lease = leases.removeValue(forKey: leaseID), !lease.isReleased else { continue }
            release(assetIdentifiers: lease.assetIdentifiers, targetSize: normalizedSize)
        }
    }

    func removeAll() {
        releaseCachedAssets()
    }

    private func activateGeneration(_ generation: Generation) {
        guard activeGeneration != generation else { return }
        activeGeneration = generation
        for (leaseID, var lease) in Array(leases) where !lease.isReleased && lease.generation != generation {
            release(assetIdentifiers: lease.assetIdentifiers, targetSize: cachedTargetSize)
            lease.isReleased = true
            leases[leaseID] = lease
        }
        pruneRetiredLeasesIfNeeded()
    }

    private func releaseCachedAssets() {
        if !cachedAssets.isEmpty {
            let assets = cachedAssets.values.map(\.asset)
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
        }
        pruneRetiredLeasesIfNeeded()
    }

    private func release(assetIdentifiers: [String], targetSize: CGSize) {
        guard !assetIdentifiers.isEmpty else { return }
        var assetsToStop: [PHAsset] = []
        for identifier in Set(assetIdentifiers) {
            guard var cachedAsset = cachedAssets[identifier] else { continue }
            cachedAsset.leaseCount -= 1
            if cachedAsset.leaseCount <= 0 {
                cachedAssets.removeValue(forKey: identifier)
                assetsToStop.append(cachedAsset.asset)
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

    private func makeLeaseID() -> UInt64 {
        nextLeaseID &+= 1
        if nextLeaseID == 0 { nextLeaseID = 1 }
        return nextLeaseID
    }

    private func pruneRetiredLeasesIfNeeded() {
        let overflow = leases.count - maximumRetainedLeases
        guard overflow > 0 else { return }
        let retired = leases
            .filter { $0.value.isReleased }
            .map(\.key)
            .sorted()
        guard !retired.isEmpty else { return }
        for leaseID in retired.prefix(overflow) {
            leases.removeValue(forKey: leaseID)
            for indexPath in Array(leaseIDsByIndexPath.keys) {
                guard var IDs = leaseIDsByIndexPath[indexPath] else { continue }
                IDs.removeAll { $0 == leaseID }
                if IDs.isEmpty {
                    leaseIDsByIndexPath.removeValue(forKey: indexPath)
                } else {
                    leaseIDsByIndexPath[indexPath] = IDs
                }
            }
        }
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
            performanceDiagnostics.increment(.prefetchRequest)
            photoPrefetchCoordinator.prefetch(entries: entries,
                                              targetSize: viewConfig.previewImageSize,
                                              modelRevision: modelStore.revision,
                                              attachmentRevision: runtimeAttachmentGeneration,
                                              displayScale: collectionView.window?.screen.scale ?? UIScreen.main.scale)
        }
    }
        
    public func collectionView(_ collectionView: UICollectionView, cancelPrefetchingForItemsAt indexPaths: [IndexPath]) {
        photoPrefetchCoordinator.cancel(indexPaths: indexPaths,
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
