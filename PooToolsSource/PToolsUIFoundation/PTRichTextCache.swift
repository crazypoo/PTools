// English: Rich-text matcher, conversion, and measurement caches share one
// bounded key contract. UIKit-facing caches are MainActor isolated; the
// Foundation matcher cache remains lock protected for value operations.
// Español: Las cachés comparten un contrato de claves acotado; UIKit usa el
// MainActor y la caché de Foundation protege sus operaciones con un bloqueo.
// 中文：富文本匹配、转换和测量缓存共用有界 key 契约；UIKit 缓存隔离在主线程，
// Foundation 匹配器缓存继续使用锁保护。

import Foundation
import UIKit
#if canImport(PToolsCore)
import PToolsCore
#endif

final class PTTextMatcherCache: @unchecked Sendable {
    private let lock = NSLock()
    private let regexCache = NSCache<NSString, NSRegularExpression>()
    private let detectorCache = NSCache<NSNumber, NSDataDetector>()

    init() {
        regexCache.countLimit = 64
        detectorCache.countLimit = 16
    }

    func regex(pattern: String, options: UInt32) -> NSRegularExpression? {
        let key = "\(options):\(pattern)" as NSString
        lock.lock()
        defer { lock.unlock() }
        if let cached = regexCache.object(forKey: key) { return cached }
        guard let compiled = try? NSRegularExpression(pattern: pattern,
                                                       options: NSRegularExpression.Options(rawValue: UInt(options))) else {
            return nil
        }
        regexCache.setObject(compiled, forKey: key)
        return compiled
    }

    func detector(for types: NSTextCheckingResult.CheckingType) -> NSDataDetector? {
        let key = NSNumber(value: types.rawValue)
        lock.lock()
        defer { lock.unlock() }
        if let cached = detectorCache.object(forKey: key) { return cached }
        guard let created = try? NSDataDetector(types: types.rawValue) else { return nil }
        detectorCache.setObject(created, forKey: key)
        return created
    }
}

public struct PTRichTextRenderContext: Hashable, Sendable {
    public let fontSignature: String
    public let themeIdentifier: String
    public let localeIdentifier: String
    public let constrainedWidth: Int64
    public let constrainedHeight: Int64
    public let displayScale: Int64
    public let contentSizeCategory: String
    public let maximumNumberOfLines: Int
    public let lineBreakMode: Int
    public let semanticRevision: String

    public init(fontSignature: String = "system",
                themeIdentifier: String = "default",
                localeIdentifier: String = Locale.current.identifier,
                constrainedWidth: CGFloat = 0,
                displayScale: CGFloat = 1,
                contentSizeCategory: String = "default",
                constrainedHeight: CGFloat = 0,
                maximumNumberOfLines: Int = 0,
                lineBreakMode: Int = 0,
                semanticRevision: String = "0") {
        self.fontSignature = fontSignature.isEmpty ? "system" : fontSignature
        self.themeIdentifier = themeIdentifier.isEmpty ? "default" : themeIdentifier
        self.localeIdentifier = localeIdentifier.isEmpty ? "default" : localeIdentifier
        self.constrainedWidth = Self.scaledKey(constrainedWidth)
        self.constrainedHeight = Self.scaledKey(constrainedHeight)
        self.displayScale = Self.scaledKey(displayScale)
        self.contentSizeCategory = contentSizeCategory.isEmpty ? "default" : contentSizeCategory
        self.maximumNumberOfLines = max(0, maximumNumberOfLines)
        self.lineBreakMode = lineBreakMode
        self.semanticRevision = semanticRevision.isEmpty ? "0" : semanticRevision
    }

    @MainActor
    public init(font: UIFont? = nil,
                themeIdentifier: String = "default",
                locale: Locale = .current,
                constrainedWidth: CGFloat = 0,
                displayScale: CGFloat = PTUIKitSceneResolver.displayScale(),
                contentSizeCategory: String = UIApplication.shared.preferredContentSizeCategory.rawValue,
                constrainedHeight: CGFloat = 0,
                maximumNumberOfLines: Int = 0,
                lineBreakMode: Int = 0,
                semanticRevision: String = "0") {
        let resolvedFont = font ?? UIFont.systemFont(ofSize: UIFont.systemFontSize)
        self.init(fontSignature: "\(resolvedFont.fontName):\(resolvedFont.pointSize):\(resolvedFont.fontDescriptor.symbolicTraits.rawValue)",
                  themeIdentifier: themeIdentifier,
                  localeIdentifier: locale.identifier,
                  constrainedWidth: constrainedWidth,
                  displayScale: displayScale,
                  contentSizeCategory: contentSizeCategory,
                  constrainedHeight: constrainedHeight,
                  maximumNumberOfLines: maximumNumberOfLines,
                  lineBreakMode: lineBreakMode,
                  semanticRevision: semanticRevision)
    }

    private static func scaledKey(_ value: CGFloat) -> Int64 {
        guard value.isFinite else { return 0 }
        let scaled = Double(value) * 1000
        guard scaled.isFinite else { return 0 }
        if scaled >= Double(Int64.max) { return Int64.max }
        if scaled <= Double(Int64.min) { return Int64.min }
        return Int64(scaled.rounded())
    }
}

public struct PTRichTextCacheKey: Hashable, Sendable {
    public let contentHash: String
    public let fontSignature: String
    public let themeIdentifier: String
    public let localeIdentifier: String
    public let constrainedWidth: Int64
    public let constrainedHeight: Int64
    public let displayScale: Int64
    public let contentSizeCategory: String
    public let maximumNumberOfLines: Int
    public let lineBreakMode: Int
    public let semanticRevision: String
    public let kind: String

    public init(contentHash: String,
                context: PTRichTextRenderContext,
                kind: String = "attributed") {
        self.contentHash = contentHash
        self.fontSignature = context.fontSignature
        self.themeIdentifier = context.themeIdentifier
        self.localeIdentifier = context.localeIdentifier
        self.constrainedWidth = context.constrainedWidth
        self.constrainedHeight = context.constrainedHeight
        self.displayScale = context.displayScale
        self.contentSizeCategory = context.contentSizeCategory
        self.maximumNumberOfLines = context.maximumNumberOfLines
        self.lineBreakMode = context.lineBreakMode
        self.semanticRevision = context.semanticRevision
        self.kind = kind
    }

    fileprivate var storageKey: String {
        // Length-prefix every field instead of joining raw values with a
        // delimiter. Locales, semantic revisions, and content hashes may all
        // contain punctuation; the old delimiter form could alias two
        // different contexts. The version prefix makes future key changes
        // explicit while keeping the hot path allocation-light.
        let fields = [
            kind,
            contentHash,
            fontSignature,
            themeIdentifier,
            localeIdentifier,
            String(constrainedWidth),
            String(constrainedHeight),
            String(displayScale),
            contentSizeCategory,
            String(maximumNumberOfLines),
            String(lineBreakMode),
            semanticRevision
        ]
        return fields.reduce(into: "pt-rich-text-key-v2") { key, field in
            key.append(":")
            key.append(String(field.utf8.count))
            key.append(":")
            key.append(field)
        }
    }
}

public struct PTRichTextCacheMetrics: Sendable, Equatable {
    public let hits: UInt64
    public let misses: UInt64
    public let evictions: UInt64
    public let count: Int
    public let totalCost: Int

    public init(hits: UInt64 = 0,
                misses: UInt64 = 0,
                evictions: UInt64 = 0,
                count: Int = 0,
                totalCost: Int = 0) {
        self.hits = hits
        self.misses = misses
        self.evictions = evictions
        self.count = count
        self.totalCost = totalCost
    }
}

@MainActor
public final class PTRichTextCache: NSObject {
    private struct Entry {
        let value: NSAttributedString
        let cost: Int
        let expiresAt: Date?
    }

    public static let shared = PTRichTextCache()
    public let policy: PTCachePolicy
    private let now: () -> Date
    private var values: [String: Entry] = [:]
    private var order: [String] = []
    private var totalCost = 0
    private var hits: UInt64 = 0
    private var misses: UInt64 = 0
    private var evictions: UInt64 = 0

    public init(policy: PTCachePolicy = PTCachePolicy(countLimit: 128,
                                                       costLimit: 8 * 1024 * 1024,
                                                       expiration: 10 * 60,
                                                       namespace: "rich-text"),
                now: @escaping () -> Date = { .now }) {
        self.policy = policy
        self.now = now
        super.init()
        // English: Selector observers avoid retaining non-Sendable observer tokens in a MainActor deinit.
        // Español: Los observadores por selector evitan retener tokens no Sendable durante deinit en MainActor.
        // 中文：使用 selector 观察者，避免在 MainActor 的 deinit 中访问不可 Sendable 的 token。
        NotificationCenter.default.addObserver(self,
                                                selector: #selector(handleMemoryWarningNotification),
                                                name: UIApplication.didReceiveMemoryWarningNotification,
                                                object: nil)
        NotificationCenter.default.addObserver(self,
                                                selector: #selector(handleContentSizeCategoryNotification),
                                                name: UIContentSizeCategory.didChangeNotification,
                                                object: nil)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // English: UIKit may post notifications outside the actor; hop back before touching either cache.
    // Español: UIKit puede publicar notificaciones fuera del actor; vuelve al actor antes de tocar las cachés.
    // 中文：UIKit 可能在 actor 外发布通知，先切回 MainActor 再访问两个缓存。
    @objc nonisolated private func handleMemoryWarningNotification() {
        Task { @MainActor [weak self] in
            self?.removeAll()
            PTRichTextMeasurementCache.shared.invalidate()
        }
    }

    @objc nonisolated private func handleContentSizeCategoryNotification() {
        Task { @MainActor [weak self] in
            self?.removeAll()
            PTRichTextMeasurementCache.shared.invalidate()
        }
    }

    public func value(for key: PTRichTextCacheKey) -> NSAttributedString? {
        purgeExpired()
        guard let entry = values[key.storageKey] else {
            misses += 1
            return nil
        }
        hits += 1
        order.removeAll { $0 == key.storageKey }
        order.append(key.storageKey)
        return NSAttributedString(attributedString: entry.value)
    }

    public func insert(_ value: NSAttributedString,
                       for key: PTRichTextCacheKey,
                       cost: Int? = nil) {
        purgeExpired()
        let safeCost = max(1, cost ?? max(1, value.length * 2))
        guard safeCost <= policy.costLimit else { return }
        removeValue(forStorageKey: key.storageKey)
        values[key.storageKey] = Entry(value: NSAttributedString(attributedString: value),
                                       cost: safeCost,
                                       expiresAt: policy.expiration.map { now().addingTimeInterval($0) })
        order.append(key.storageKey)
        totalCost += safeCost
        trimToPolicy()
    }

    public func removeAll() {
        values.removeAll(keepingCapacity: false)
        order.removeAll(keepingCapacity: false)
        totalCost = 0
        evictions += 1
    }

    public func invalidate(themeIdentifier: String? = nil,
                           localeIdentifier: String? = nil,
                           contentSizeCategory: String? = nil) {
        _ = themeIdentifier
        _ = localeIdentifier
        _ = contentSizeCategory
        removeAll()
    }

    public func purgeExpired(now: Date? = nil) {
        let current = now ?? self.now()
        let expired = values.compactMap { key, entry -> String? in
            guard let expiresAt = entry.expiresAt, expiresAt <= current else { return nil }
            return key
        }
        expired.forEach { removeValue(forStorageKey: $0); evictions += 1 }
    }

    public func metrics() -> PTRichTextCacheMetrics {
        purgeExpired()
        return PTRichTextCacheMetrics(hits: hits,
                                      misses: misses,
                                      evictions: evictions,
                                      count: values.count,
                                      totalCost: totalCost)
    }

    private func trimToPolicy() {
        while values.count > policy.countLimit || totalCost > policy.costLimit {
            guard let oldest = order.first else { break }
            removeValue(forStorageKey: oldest)
            evictions += 1
        }
    }

    private func removeValue(forStorageKey key: String) {
        guard let entry = values.removeValue(forKey: key) else { return }
        totalCost = max(0, totalCost - entry.cost)
        order.removeAll { $0 == key }
    }
}

@MainActor
public final class PTRichTextMeasurementCache {
    private struct Entry {
        let value: CGSize
        let cost: Int
        let expiresAt: Date?
    }

    public static let shared = PTRichTextMeasurementCache()
    private let policy: PTCachePolicy
    private let now: () -> Date
    private var values: [String: Entry] = [:]
    private var order: [String] = []
    private var totalCost = 0
    private var hits: UInt64 = 0
    private var misses: UInt64 = 0

    public init(policy: PTCachePolicy = PTCachePolicy(countLimit: 256,
                                                       costLimit: 256 * 1024,
                                                       expiration: 5 * 60,
                                                       namespace: "rich-text-measurement"),
                now: @escaping () -> Date = { .now }) {
        self.policy = policy
        self.now = now
    }

    public func measure(_ richText: PTRichText,
                        constrainedTo size: CGSize,
                        context: PTRichTextRenderContext? = nil) -> CGSize {
        let safeSize = CGSize(width: max(0, size.width.isFinite ? size.width : 0),
                              height: max(0, size.height.isFinite ? size.height : .greatestFiniteMagnitude))
        let renderContext = context ?? PTRichTextRenderContext(
            fontSignature: "system",
            themeIdentifier: "default",
            localeIdentifier: Locale.current.identifier,
            constrainedWidth: safeSize.width,
            displayScale: PTUIKitSceneResolver.displayScale(),
            contentSizeCategory: UIApplication.shared.preferredContentSizeCategory.rawValue,
            constrainedHeight: safeSize.height)
        let key = PTRichTextCacheKey(contentHash: richText.contentHash,
                                     context: renderContext,
                                     kind: "measurement")
        purgeExpired()
        if let cached = values[key.storageKey] {
            hits += 1
            order.removeAll { $0 == key.storageKey }
            order.append(key.storageKey)
            return cached.value
        }
        misses += 1
        let result = richText.value.boundingRect(with: safeSize,
                                                 options: [.usesLineFragmentOrigin, .usesFontLeading],
                                                 context: nil).integral.size
        let safeCost = max(1, MemoryLayout<CGSize>.size)
        guard safeCost <= policy.costLimit else { return result }
        removeValue(forStorageKey: key.storageKey)
        values[key.storageKey] = Entry(value: result,
                                       cost: safeCost,
                                       expiresAt: policy.expiration.map { now().addingTimeInterval($0) })
        order.append(key.storageKey)
        totalCost += safeCost
        trimToPolicy()
        return result
    }

    public func invalidate() {
        values.removeAll(keepingCapacity: false)
        order.removeAll(keepingCapacity: false)
        totalCost = 0
    }

    public func purgeExpired(now: Date? = nil) {
        let current = now ?? self.now()
        let expired = values.compactMap { key, entry -> String? in
            guard let expiresAt = entry.expiresAt, expiresAt <= current else { return nil }
            return key
        }
        for key in expired {
            removeValue(forStorageKey: key)
        }
    }

    public func metrics() -> PTRichTextCacheMetrics {
        purgeExpired()
        return PTRichTextCacheMetrics(hits: hits,
                                      misses: misses,
                                      count: values.count,
                                      totalCost: totalCost)
    }

    private func trimToPolicy() {
        while values.count > policy.countLimit || totalCost > policy.costLimit {
            guard let oldest = order.first else { break }
            removeValue(forStorageKey: oldest)
        }
    }

    private func removeValue(forStorageKey key: String) {
        guard let entry = values.removeValue(forKey: key) else { return }
        totalCost = max(0, totalCost - entry.cost)
        order.removeAll { $0 == key }
    }
}

// Stable enough for cache identity within and across process launches; it is
// deliberately independent from Swift's randomized hashValue.
internal func ptRichTextContentHash(_ value: NSAttributedString) -> String {
    var hash: UInt64 = 14695981039346656037
    func feed(_ string: String) {
        for byte in string.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1099511628211
        }
    }
    feed(value.string)
    value.enumerateAttributes(in: NSRange(location: 0, length: value.length), options: []) { attributes, range, _ in
        feed("\(range.location):\(range.length)")
        attributes.keys.sorted { $0.rawValue < $1.rawValue }.forEach { key in
            feed(key.rawValue)
            feed(String(describing: attributes[key] ?? ""))
        }
    }
    return String(format: "%016llx", hash)
}
