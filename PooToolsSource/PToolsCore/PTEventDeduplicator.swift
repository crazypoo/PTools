//
//  PTEventDeduplicator.swift
//  PToolsCore
//
// English: Deduplicate bounded event keys with an injectable clock and explicit TTL.
// Español: Deduplica claves de eventos limitadas con un reloj inyectable y un TTL explícito.
// 中文：使用可注入时钟和明确 TTL，对事件键进行有界去重。
//

import Foundation

public struct PTEventDeduplicationPolicy: Sendable, Equatable {
    public let capacity: Int
    public let ttl: TimeInterval

    public init(capacity: Int = 256, ttl: TimeInterval = 1) {
        self.capacity = max(1, capacity)
        self.ttl = ttl.isFinite ? max(0, ttl) : 0
    }
}

// English: Actor isolation keeps duplicate checks and insertion atomic.
// Español: El aislamiento del actor mantiene atómicas las comprobaciones e inserciones de duplicados.
// 中文：使用 actor 隔离，保证去重检查和写入是原子操作。
public actor PTEventDeduplicator<Key: Hashable & Sendable> {
    private struct Entry: Sendable {
        let timestamp: UInt64
    }

    private let policy: PTEventDeduplicationPolicy
    private let clock: any PTClock
    private var entries: [Key: Entry] = [:]

    public init(policy: PTEventDeduplicationPolicy = .init(),
                clock: any PTClock = PTSystemClock()) {
        self.policy = policy
        self.clock = clock
    }

    @discardableResult
    public func record(_ key: Key) -> Bool {
        let now = clock.nowNanoseconds()
        prune(now: now)
        if let entry = entries[key], isWithinTTL(entry.timestamp, now: now) {
            return false
        }

        if entries.count >= policy.capacity {
            let oldest = entries.min { $0.value.timestamp < $1.value.timestamp }?.key
            if let oldest { entries.removeValue(forKey: oldest) }
        }
        entries[key] = Entry(timestamp: now)
        return true
    }

    public func contains(_ key: Key) -> Bool {
        let now = clock.nowNanoseconds()
        prune(now: now)
        guard let entry = entries[key] else { return false }
        return isWithinTTL(entry.timestamp, now: now)
    }

    public func removeAll() {
        entries.removeAll(keepingCapacity: false)
    }

    private func isWithinTTL(_ timestamp: UInt64, now: UInt64) -> Bool {
        guard policy.ttl > 0 else { return false }
        let maximumSeconds = Double(UInt64.max) / 1_000_000_000
        let ttl: UInt64
        if policy.ttl >= maximumSeconds {
            ttl = UInt64.max
        } else {
            let raw = policy.ttl * 1_000_000_000
            guard raw.isFinite, raw < Double(UInt64.max) else { return true }
            ttl = UInt64(max(0, raw.rounded(.down)))
        }
        return now >= timestamp && now - timestamp <= ttl
    }

    private func prune(now: UInt64) {
        entries = entries.filter { isWithinTTL($0.value.timestamp, now: now) }
    }
}
