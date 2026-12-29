//
//  PTMediaCache.swift
//  PooTools
//

import Foundation
#if canImport(PToolsCore)
import PToolsCore
#endif

// English: Cache variants are part of the key so originals, thumbnails, GIF frames, and Live Photo resources never collide.
// Español: Las variantes forman parte de la clave para que originales, miniaturas, GIF y Live Photo nunca colisionen.
// 中文：缓存变体属于键的一部分，避免原图、缩略图、GIF 帧和 Live Photo 资源互相覆盖。
public enum PTMediaCacheVariant: String, Hashable, Sendable {
    case original
    case thumbnail
    case processed
    case gifFrame
    case livePhotoImage
    case livePhotoVideo
    case videoThumbnail
}

// English: A stable cache key is derived from media identity and rendering intent, not Swift's randomized hashValue.
// Español: La clave estable se basa en la identidad y la intención de renderizado, no en hashValue aleatorio de Swift.
// 中文：缓存键由媒体身份和渲染意图稳定生成，不使用 Swift 每次变化的 hashValue。
public struct PTMediaCacheKey: Hashable, Sendable {
    public let resourceIdentifier: String
    public let variant: PTMediaCacheVariant
    public let pixelWidth: Int?
    public let pixelHeight: Int?
    public let frameNumber: Int?

    public init(resourceIdentifier: String,
                variant: PTMediaCacheVariant,
                pixelWidth: Int? = nil,
                pixelHeight: Int? = nil,
                frameNumber: Int? = nil) {
        self.resourceIdentifier = resourceIdentifier
        self.variant = variant
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.frameNumber = frameNumber
    }

    var filename: String {
        let raw = [resourceIdentifier,
                   variant.rawValue,
                   pixelWidth.map(String.init) ?? "0",
                   pixelHeight.map(String.init) ?? "0",
                   frameNumber.map(String.init) ?? "0"].joined(separator: "|")
        return raw.data(using: .utf8)?.base64EncodedString()
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "+", with: "-") ?? UUID().uuidString
    }
}

// English: The actor serializes disk reads, writes, and quota maintenance for all media adapters.
// Español: El actor serializa lecturas, escrituras y mantenimiento de cuota para todos los adaptadores multimedia.
// 中文：Actor 统一串行化所有媒体适配层的磁盘读写和容量维护。
public actor PTMediaCache {
    public static let shared = PTMediaCache()

    public let policy: PTCachePolicy
    private let directory: URL
    private let maximumDiskSize: Int64
    private let targetDiskSize: Int64
    private let maximumMemorySize: Int64 = 32 * 1024 * 1024
    private var memoryValues: [PTMediaCacheKey: Data] = [:]
    private var expirationDates: [PTMediaCacheKey: Date] = [:]
    private var memorySize: Int64 = 0
    private var lastMaintenanceUptime: TimeInterval = 0
    private var hitCount: UInt64 = 0
    private var missCount: UInt64 = 0
    private var insertionCount: UInt64 = 0
    private var evictionCount: UInt64 = 0
    private var expiredCount: UInt64 = 0
    private var lastEvictionReason: PTCacheEvictionReason?
    // Cache-owned leases and deletion reservations live in this actor. Keeping
    // both decisions in one isolation domain closes the await-then-delete
    // window that existed when leaseStore was queried and the file was removed
    // later by a re-entrant actor call.
    private var leases: [UUID: PTTemporaryResourceLease] = [:]
    private var deletionReservations: [URL: UInt64] = [:]
    private var fileGenerations: [URL: UInt64] = [:]

    public init(directory: URL? = nil,
                maximumDiskSize: Int64 = 150 * 1024 * 1024,
                targetDiskSize: Int64 = 100 * 1024 * 1024) {
        self.policy = PTCachePolicy(countLimit: 512,
                                    costLimit: 32 * 1024 * 1024,
                                    expiration: 7 * 24 * 60 * 60,
                                    namespace: "media",
                                    clearsOnMemoryWarning: true,
                                    lowDiskThreshold: 50 * 1024 * 1024,
                                    diskLimit: maximumDiskSize,
                                    diskTarget: targetDiskSize)
        let baseURL = directory ?? (FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory)
        self.directory = baseURL.appendingPathComponent("PTMediaCache", isDirectory: true)
        self.maximumDiskSize = max(1, maximumDiskSize)
        self.targetDiskSize = max(1, min(targetDiskSize, maximumDiskSize))
        try? FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
    }

    public func data(for key: PTMediaCacheKey) async -> Data? {
        if isExpired(key) {
            let url = fileURL(for: key)
            if !isLeased(url) {
                removeValue(for: key, reason: .expired)
                expiredCount += 1
                missCount += 1
                return nil
            }
        }
        if let data = memoryValues[key] {
            hitCount += 1
            return data
        }
        let url = fileURL(for: key)
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe), !data.isEmpty else {
            missCount += 1
            return nil
        }
        hitCount += 1
        storeInMemory(data, for: key)
        touch(url)
        return data
    }

    public func insert(_ data: Data, for key: PTMediaCacheKey) {
        guard !data.isEmpty else { return }
        let url = fileURL(for: key)
        // A new write owns the current file generation. Any stale deletion
        // candidate for this URL is invalidated before the atomic write.
        deletionReservations[url] = nil
        fileGenerations[url, default: 0] &+= 1
        storeInMemory(data, for: key)
        insertionCount += 1
        if let expiration = policy.expiration {
            expirationDates[key] = Date().addingTimeInterval(expiration)
        }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
        // Keep the legacy synchronous insert signature. Quota maintenance is
        // scheduled after the atomic write and still consults active leases.
        Task { [weak self] in
            await self?.trimIfNeeded()
        }
    }

    // English: Callers holding a decoded/playing media file can pin its cache
    // entry. Quota maintenance will skip it until the lease expires or is
    // released.
    // 中文：调用方在解码或播放文件期间可固定缓存条目；容量维护会跳过该文件，
    // 直到 lease 释放或过期。
    public func acquireLease(for key: PTMediaCacheKey,
                             ownerID: UUID,
                             ttl: TimeInterval = 10 * 60,
                             now: Date = .now) async -> PTTemporaryResourceLease? {
        guard ttl.isFinite, ttl > 0 else { return nil }
        let url = fileURL(for: key)
        let lease = PTTemporaryResourceLease(url: url,
                                              ownerID: ownerID,
                                              expiresAt: now.addingTimeInterval(ttl))
        leases[lease.id] = lease
        return lease
    }

    public func renewLease(_ lease: PTTemporaryResourceLease,
                           ttl: TimeInterval = 10 * 60,
                           now: Date = .now) async -> PTTemporaryResourceLease? {
        guard ttl.isFinite, ttl > 0,
              let current = leases[lease.id] else { return nil }
        let renewed = PTTemporaryResourceLease(id: current.id,
                                                url: current.url,
                                                ownerID: current.ownerID,
                                                expiresAt: now.addingTimeInterval(ttl))
        leases[lease.id] = renewed
        return renewed
    }

    public func releaseLease(_ lease: PTTemporaryResourceLease) async {
        leases[lease.id] = nil
    }

    @discardableResult
    public func reapExpiredLeases(now: Date = .now) async -> [URL] {
        reapExpiredLeaseURLs(now: now)
    }

    // Deletes only lease-expired orphan entries. Active leases are filtered by
    // the actor before this method receives the candidates.
    @discardableResult
    public func cleanupExpiredLeases(now: Date = .now) async -> [URL] {
        let candidates = reapExpiredLeaseURLs(now: now)
        var deleted: [URL] = []
        for url in candidates {
            guard reserveDeletion(of: url) else { continue }
            guard FileManager.default.fileExists(atPath: url.path) else {
                deletionReservations[url] = nil
                continue
            }
            let reservation = deletionReservations[url]
            let isCurrent = reservation == fileGenerations[url, default: 0]
            let isStillUnleased = !isLeased(url, now: now)
            if isCurrent, isStillUnleased,
               (try? FileManager.default.removeItem(at: url)) != nil {
                fileGenerations[url, default: 0] &+= 1
                deleted.append(url)
            }
            deletionReservations[url] = nil
        }
        return deleted
    }

    public func removeValue(for key: PTMediaCacheKey) {
        removeValue(for: key, reason: .manual)
    }

    public func metrics() -> PTCacheMetrics {
        PTCacheMetrics(hits: hitCount,
                       misses: missCount,
                       insertions: insertionCount,
                       evictions: evictionCount,
                       expiredEntries: expiredCount,
                       totalCost: Int(memorySize),
                       count: memoryValues.count,
                       lastEvictionReason: lastEvictionReason)
    }

    public func handleMemoryWarning() {
        memoryValues.removeAll(keepingCapacity: false)
        memorySize = 0
        evictionCount += 1
        lastEvictionReason = .memoryWarning
    }

    // Legacy fire-and-forget entry point. New callers that need deterministic
    // completion can use handleLowDiskAndWait().
    public func handleLowDisk() {
        Task { await trimIfNeeded(force: true, reason: .lowDisk) }
    }

    public func handleLowDiskAndWait() async {
        await trimIfNeeded(force: true, reason: .lowDisk)
    }

    private func removeValue(for key: PTMediaCacheKey, reason: PTCacheEvictionReason) {
        let url = fileURL(for: key)
        guard !isLeased(url) else { return }
        guard reserveDeletion(of: url) else { return }
        removeFromMemory(key)
        expirationDates.removeValue(forKey: key)
        if (try? FileManager.default.removeItem(at: url)) != nil {
            fileGenerations[url, default: 0] &+= 1
        }
        deletionReservations[url] = nil
        if reason != .manual {
            evictionCount += 1
            lastEvictionReason = reason
        }
    }

    public func removeAll() {
        _ = removeAllUnleased()
    }

    /// Cache-owner entry point used by cleanup coordinators that need to know
    /// whether an actual unleased file was removed. The legacy removeAll()
    /// signature remains source-compatible for existing callers.
    public func clearUnleasedEntries() -> Int {
        removeAllUnleased()
    }

    private func removeAllUnleased() -> Int {
        var removedCount = 0
        for key in Array(memoryValues.keys) {
            if !isLeased(fileURL(for: key)) {
                removeFromMemory(key)
            }
        }
        for key in Array(expirationDates.keys) {
            if !isLeased(fileURL(for: key)) {
                expirationDates.removeValue(forKey: key)
            }
        }
        guard let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return removedCount }
        for url in files {
            guard !isLeased(url), reserveDeletion(of: url) else { continue }
            if (try? FileManager.default.removeItem(at: url)) != nil {
                fileGenerations[url, default: 0] &+= 1
                removedCount += 1
            }
            deletionReservations[url] = nil
        }
        return removedCount
    }

    private func fileURL(for key: PTMediaCacheKey) -> URL {
        directory.appendingPathComponent(key.filename, isDirectory: false)
    }

    private func touch(_ url: URL) {
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
    }

    private func storeInMemory(_ data: Data, for key: PTMediaCacheKey) {
        if let oldData = memoryValues.updateValue(data, forKey: key) {
            memorySize -= Int64(oldData.count)
        }
        memorySize += Int64(data.count)
        while memorySize > maximumMemorySize, let oldestKey = memoryValues.keys.first {
            removeFromMemory(oldestKey)
        }
    }

    private func removeFromMemory(_ key: PTMediaCacheKey) {
        guard let data = memoryValues.removeValue(forKey: key) else { return }
        memorySize -= Int64(data.count)
    }

    private func trimIfNeeded(force: Bool = false, reason: PTCacheEvictionReason = .costLimit) async {
        let now = ProcessInfo.processInfo.systemUptime
        guard force || now - lastMaintenanceUptime >= 60 else { return }
        lastMaintenanceUptime = now

        guard let files = try? FileManager.default.contentsOfDirectory(at: directory,
                                                                        includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey],
                                                                        options: [.skipsHiddenFiles]) else { return }
        var entries: [(url: URL, size: Int64, date: Date)] = []
        var totalSize: Int64 = 0
        for url in files {
            autoreleasepool {
                guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]),
                      let fileSize = values.fileSize,
                      fileSize > 0 else { return }
                let size = Int64(fileSize)
                totalSize += size
                entries.append((url, size, values.contentModificationDate ?? .distantPast))
            }
        }
        guard totalSize > maximumDiskSize else { return }
        entries.sort { $0.date < $1.date }
        for entry in entries {
            guard !isLeased(entry.url), reserveDeletion(of: entry.url) else { continue }
            if (try? FileManager.default.removeItem(at: entry.url)) != nil {
                fileGenerations[entry.url, default: 0] &+= 1
                totalSize -= entry.size
                evictionCount += 1
                lastEvictionReason = reason
            }
            deletionReservations[entry.url] = nil
            if totalSize <= targetDiskSize { break }
        }
    }

    private func isLeased(_ url: URL, now: Date = .now) -> Bool {
        leases.values.contains { $0.url == url && $0.expiresAt > now }
    }

    private func reapExpiredLeaseURLs(now: Date) -> [URL] {
        let expired = leases.values.filter { $0.expiresAt <= now }
        expired.forEach { leases.removeValue(forKey: $0.id) }
        let activeURLs = Set(leases.values.filter { $0.expiresAt > now }.map(\.url))
        var result = Set<URL>()
        for lease in expired where !activeURLs.contains(lease.url) {
            result.insert(lease.url)
        }
        return result.sorted { $0.absoluteString < $1.absoluteString }
    }

    private func reserveDeletion(of url: URL) -> Bool {
        guard !isLeased(url), deletionReservations[url] == nil else { return false }
        deletionReservations[url] = fileGenerations[url, default: 0]
        return true
    }

    private func isExpired(_ key: PTMediaCacheKey) -> Bool {
        if let expirationDate = expirationDates[key] {
            return expirationDate <= .now
        }
        guard let expiration = policy.expiration else { return false }
        let url = fileURL(for: key)
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let modified = attributes[.modificationDate] as? Date else { return false }
        return modified.addingTimeInterval(expiration) <= .now
    }
}
