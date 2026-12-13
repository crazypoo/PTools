//
//  PTAudioCache.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 27/1/2026.
//  Copyright © 2026 crazypoo. All rights reserved.
//

import Foundation
import AVFoundation
import ObjectiveC
#if canImport(PToolsCore)
import PToolsCore
#endif
#if canImport(PToolsTransferCore)
import PToolsTransferCore
#endif

// Progress callback shared by Core media caches.
// Callback de progreso compartido por las cachés multimedia de Core.
// Core 媒体缓存共用的进度回调类型。
public typealias FileDownloadProgress = @MainActor @Sendable (Int64, Int64, Double) -> Void

/// Retain this handle for the entire asynchronous read or playback. Its
/// lifetime, not a wall-clock TTL, protects the published cache file.
@MainActor
public final class PTAudioFileLease {
    public let url: URL
    fileprivate let id: UUID
    private let owner: PTAudioCacheFileManager

    fileprivate init(url: URL, id: UUID, owner: PTAudioCacheFileManager) {
        self.url = url
        self.id = id
        self.owner = owner
    }

    deinit {
        let id = id
        let owner = owner
        Task { @MainActor in owner.release(id) }
    }
}

@MainActor
public final class PTAudioCacheFileManager {
    public static let shared = PTAudioCacheFileManager()

    private let cachePolicy: PTCachePolicy
    private let cacheDirectory: URL
    private struct Subscriber {
        let progress: FileDownloadProgress?
        let completion: @MainActor (PTAudioFileLease?) -> Void
    }
    // Single MainActor owner of publication, reader reservations and eviction.
    private var pending: [URL: [Subscriber]] = [:]
    private var active: [UUID: URL] = [:]
    private var trimDeferred = false

    private convenience init() {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        self.init(directory: base.appendingPathComponent("PTAudio", isDirectory: true),
                  policy: PTCachePolicy(namespace: "media.audio-file",
                                        diskLimit: 256 * 1024 * 1024, diskTarget: 192 * 1024 * 1024))
    }

    init(directory: URL, policy: PTCachePolicy) {
        cacheDirectory = directory
        cachePolicy = policy
        try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        // Only our uniquely named, hidden staging files can be abandoned by a crash.
        let files = (try? FileManager.default.contentsOfDirectory(at: cacheDirectory,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey])) ?? []
        for file in files where file.lastPathComponent.hasPrefix(".pt-audio-") {
            guard let info = try? file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey]),
                  info.isRegularFile == true, info.isSymbolicLink != true,
                  let modified = info.contentModificationDate, Date().timeIntervalSince(modified) >= 86_400 else { continue }
            try? FileManager.default.removeItem(at: file)
        }
    }

    public func cacheFileURL(for url: URL) -> URL {
        let originalExt = url.pathExtension.lowercased()
        let ext = originalExt.isEmpty ? "m4a" : originalExt
        let name = (url.absoluteString.urlToUnicodeURLString() ?? url.absoluteString).md5
        return cacheDirectory.appendingPathComponent("\(name).\(ext)")
    }

    private func isUsable(_ url: URL) -> Bool {
        guard url.isFileURL,
              let info = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]),
              info.isRegularFile == true, info.isSymbolicLink != true,
              let size = info.fileSize, size > 0 else { return false }
        return true
    }

    /// Also supports an already published file URL. External local recordings
    /// are never deleted by this cache; their owner remains responsible for them.
    public func leaseLocalFile(_ url: URL) -> PTAudioFileLease? {
        guard isUsable(url) else { return nil }
        let id = UUID()
        active[id] = url.standardizedFileURL
        return PTAudioFileLease(url: url, id: id, owner: self)
    }

    public func isManagedCacheFile(_ url: URL) -> Bool {
        url.isFileURL && !url.lastPathComponent.hasPrefix(".") &&
            url.standardizedFileURL.deletingLastPathComponent() == cacheDirectory.standardizedFileURL
    }

    fileprivate func release(_ id: UUID) {
        guard active.removeValue(forKey: id) != nil else { return }
        if trimDeferred { trimCacheIfNeeded() }
    }

    /// Compatibility API: the URL is protected during the synchronous callback.
    /// Consumers that keep it or read it asynchronously must use the leased API.
    public func prepareLocalFile(for url: URL, progress: FileDownloadProgress? = nil,
                                 completion: @escaping @MainActor (URL?) -> Void) {
        prepareLeasedLocalFile(for: url, progress: progress) { lease in
            withExtendedLifetime(lease) { completion(lease?.url) }
        }
    }

    public func prepareLeasedLocalFile(for url: URL, progress: FileDownloadProgress? = nil,
                                       completion: @escaping @MainActor (PTAudioFileLease?) -> Void) {
        if url.isFileURL {
            completion(leaseLocalFile(url))
            return
        }
        let local = cacheFileURL(for: url)
        let final = local.deletingPathExtension().appendingPathExtension("m4a")
        // The same published key coalesces both download and transcode.
        let subscriber = Subscriber(progress: progress, completion: completion)
        if pending[final] != nil {
            pending[final]?.append(subscriber)
            return
        }
        if let lease = leaseLocalFile(final) {
            completion(lease)
            return
        }
        pending[final] = [subscriber]
        Task { @MainActor in
            let nonce = ".pt-audio-" + UUID().uuidString
            let source = self.cacheDirectory.appendingPathComponent(nonce)
                .appendingPathExtension(local.pathExtension)
            let converted = self.cacheDirectory.appendingPathComponent(nonce + "-converted")
                .appendingPathExtension("m4a")
            defer {
                try? FileManager.default.removeItem(at: source)
                try? FileManager.default.removeItem(at: converted)
            }
            var result: URL?
            do {
                _ = try await PTTransferFileDownloadService.shared.download(from: url,
                    to: source, allowsResume: false, progress: { snapshot in
                        await self.publishProgress(final, completed: snapshot.completed,
                                                   total: snapshot.total ?? 0, fraction: snapshot.fraction)
                    })
                var output = source
                if PTAudioTranscoder.needTranscode(source) {
                    guard let transcoded = await PTAudioTranscoder.transcodeToM4A(from: source, to: converted) else {
                        self.finish(final, result: nil)
                        return
                    }
                    output = transcoded
                }
                guard self.isUsable(output) else { self.finish(final, result: nil); return }
                // Never replace a file being read. Publish only complete audio.
                if !self.isUsable(final) {
                    if FileManager.default.fileExists(atPath: final.path) {
                        guard !self.active.values.contains(final.standardizedFileURL) else {
                            self.finish(final, result: nil)
                            return
                        }
                        try FileManager.default.removeItem(at: final)
                    }
                    try FileManager.default.moveItem(at: output, to: final)
                }
                result = final
            } catch {
                result = nil
            }
            self.finish(final, result: result)
        }
    }

    private func publishProgress(_ key: URL, completed: Int64, total: Int64, fraction: Double) {
        for subscriber in pending[key] ?? [] {
            subscriber.progress?(completed, total, fraction)
        }
    }

    private func finish(_ key: URL, result: URL?) {
        let subscribers = pending.removeValue(forKey: key) ?? []
        // Reserve every subscriber before invoking any callback or trimming;
        // callbacks may synchronously start another request.
        let deliveries = subscribers.map { subscriber in
            (subscriber, result.flatMap { leaseLocalFile($0) })
        }
        trimCacheIfNeeded()
        for (subscriber, lease) in deliveries { subscriber.completion(lease) }
    }

    func trimCacheIfNeeded() {
        guard let maximumSize = cachePolicy.diskLimit,
              let directoryTarget = cachePolicy.diskTarget else { return }
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey, .isSymbolicLinkKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: cacheDirectory,
            includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])) ?? []
        var entries = files.compactMap { url -> (url: URL, size: Int64, date: Date)? in
            guard let values = try? url.resourceValues(forKeys: keys),
                  values.isRegularFile == true, values.isSymbolicLink != true,
                  let size = values.fileSize, let date = values.contentModificationDate else { return nil }
            return (url, Int64(size), date)
        }
        var totalSize = entries.reduce(Int64.zero) { $0 + $1.size }
        guard totalSize > maximumSize || trimDeferred else { return }
        let protected = Set(active.values).union(pending.keys.map { $0.standardizedFileURL })
        entries.sort { $0.date < $1.date }
        for entry in entries where totalSize > directoryTarget {
            guard !protected.contains(entry.url.standardizedFileURL) else { continue }
            do {
                try FileManager.default.removeItem(at: entry.url)
                totalSize = max(0, totalSize - entry.size)
            } catch { /* A failed deletion does not reduce recorded disk cost. */ }
        }
        trimDeferred = totalSize > directoryTarget
    }
}

@MainActor
public final class PTAudioService {

    public static let shared = PTAudioService()

    // English: Derived durations use an explicit bounded cache policy.
    // Español: Las duraciones derivadas usan una política de caché acotada explícita.
    // 中文：派生时长使用明确的有界缓存策略。
    private let durationCachePolicy = PTCachePolicy(countLimit: 256,
                                                    costLimit: 256 * MemoryLayout<Float>.size,
                                                    namespace: "media.audio-duration")
    private let durationCache: NSCache<NSString, NSNumber> = {
        let cache = NSCache<NSString, NSNumber>()
        cache.countLimit = 256
        cache.totalCostLimit = 256 * MemoryLayout<Float>.size
        return cache
    }()

    private init() {
        durationCache.countLimit = durationCachePolicy.countLimit
        durationCache.totalCostLimit = durationCachePolicy.costLimit
        // English: Drop derived durations under memory pressure; disk media remains available for reuse.
        // Español: Libera las duraciones derivadas bajo presión de memoria; los medios en disco siguen disponibles.
        // 中文：内存紧张时释放派生的时长缓存，磁盘媒体仍可继续复用。
        _ = PTMemoryWarningCoordinator.shared.register { [weak self] in
            self?.durationCache.removeAllObjects()
        }
    }

    /// Compatibility wrapper. Keep a lease instead when retaining the local file.
    public func fetchDuration(for url: URL, progress: FileDownloadProgress? = nil,
                              completion: @escaping (Float, URL?) -> Void) {
        fetchLeasedDuration(for: url, progress: progress) { duration, lease in
            withExtendedLifetime(lease) { completion(duration, lease?.url) }
        }
    }

    public func fetchLeasedDuration(for url: URL, progress: FileDownloadProgress? = nil,
                                    completion: @escaping @MainActor (Float, PTAudioFileLease?) -> Void) {
        PTAudioCacheFileManager.shared.prepareLeasedLocalFile(for: url, progress: progress) { lease in
            guard let lease else { completion(0, nil); return }
            let key = NSString(string: lease.url.path)
            if let value = self.durationCache.object(forKey: key) {
                completion(value.floatValue, lease)
                return
            }
            let asset = AVURLAsset(url: lease.url)
            Task { @MainActor in
                do {
                    let duration = try await asset.load(.duration)
                    let raw = Float(CMTimeGetSeconds(duration))
                    let seconds = raw.isFinite && raw >= 0 ? raw : 0
                    self.durationCache.setObject(NSNumber(value: seconds), forKey: key,
                                                 cost: MemoryLayout<Float>.size)
                    completion(seconds, lease)
                } catch {
                    completion(0, lease)
                }
            }
        }
    }

    private static var playerLeaseKey: UInt8 = 0

    public func playerItem(for url: URL, progress: FileDownloadProgress? = nil,
                           completion: @escaping (AVPlayerItem?) -> Void) {
        PTAudioCacheFileManager.shared.prepareLeasedLocalFile(for: url, progress: progress) { lease in
            guard let lease else { completion(nil); return }
            let item = AVPlayerItem(url: lease.url)
            // The item can outlive this callback or move between players.
            objc_setAssociatedObject(item, &Self.playerLeaseKey, lease, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            completion(item)
        }
    }
}

public enum PTAudioTranscoder {

    /// 是否需要转码
    public static func needTranscode(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return ext != "m4a"
    }

    /// 转成 m4a（Swift 6 原生 async/await 方案）
    /// - Parameters:
    ///   - sourceURL: 源音频路径
    ///   - targetURL: 目标输出路径
    /// - Returns: 成功则返回 targetURL，失败则返回 nil
    public static func transcodeToM4A(from sourceURL: URL, to targetURL: URL) async -> URL? {
        let asset = AVURLAsset(url: sourceURL)

        // 🌟 核心适配改动：使用 iOS 16+ 的原生异步方法判断兼容性
        let isCompatible = await AVAssetExportSession.compatibility(
            ofExportPreset: AVAssetExportPresetAppleM4A,
            with: asset,
            outputFileType: .m4a
        )

        // 如果不兼容，或者无法创建 Exporter，则直接返回 nil
        guard isCompatible,
              let exporter = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            return nil
        }

        try? FileManager.default.removeItem(at: targetURL)
        exporter.outputURL = targetURL
        exporter.outputFileType = .m4a
        exporter.shouldOptimizeForNetworkUse = true

        // 🚀 核心逻辑：使用原生的 async export() 方法。
        // 代码会在这里挂起等待，直到导出完成或失败，完全消除了闭包和多线程抢占的风险
        await exporter.export()

        // 导出结束后，直接在当前上下文中读取 status
        if exporter.status == .completed,
           let attributes = try? FileManager.default.attributesOfItem(atPath: targetURL.path),
           let size = attributes[.size] as? NSNumber,
           size.int64Value > 0 {
            return targetURL
        } else {
            // 可选调试：如果出错，可以在这里打印 exporter.error 了解具体原因
            if let error = exporter.error {
                print("导出失败: \(error.localizedDescription)")
            }
            return nil
        }
    }
}
