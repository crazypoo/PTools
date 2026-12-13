//
//  PTResourceBudget.swift
//  PToolsCore
//
// English: Keep memory, disk, and concurrency pressure decisions in a small cross-platform contract.
// Español: Mantiene las decisiones de presión de memoria, disco y concurrencia en un contrato multiplataforma pequeño.
// 中文：在小型跨平台契约中统一管理内存、磁盘和并发压力决策。
//

import Foundation

public enum PTResourcePressureLevel: Int, Sendable, Comparable {
    case normal = 0
    case elevated = 1
    case critical = 2

    public static func < (lhs: PTResourcePressureLevel, rhs: PTResourcePressureLevel) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

public struct PTResourcePressureSnapshot: Sendable, Equatable {
    public let level: PTResourcePressureLevel
    public let availableMemoryBytes: Int64?
    public let availableDiskBytes: Int64?
    public let activeTaskCount: Int

    public init(level: PTResourcePressureLevel = .normal,
                availableMemoryBytes: Int64? = nil,
                availableDiskBytes: Int64? = nil,
                activeTaskCount: Int = 0) {
        self.level = level
        self.availableMemoryBytes = availableMemoryBytes
        self.availableDiskBytes = availableDiskBytes
        self.activeTaskCount = max(0, activeTaskCount)
    }
}

public struct PTResourceBudget: Sendable, Equatable {
    public let maxConcurrentTasks: Int
    public let memoryBytes: Int64?
    public let diskBytes: Int64?

    public init(maxConcurrentTasks: Int = 4,
                memoryBytes: Int64? = nil,
                diskBytes: Int64? = nil) {
        self.maxConcurrentTasks = max(1, maxConcurrentTasks)
        self.memoryBytes = memoryBytes.flatMap { $0 > 0 ? $0 : nil }
        self.diskBytes = diskBytes.flatMap { $0 > 0 ? $0 : nil }
    }
}

public struct PTResourceBudgetDecision: Sendable, Equatable {
    public let allowed: Bool
    public let maxConcurrentTasks: Int
    public let shouldEvictCache: Bool

    public init(allowed: Bool,
                maxConcurrentTasks: Int,
                shouldEvictCache: Bool) {
        self.allowed = allowed
        self.maxConcurrentTasks = max(1, maxConcurrentTasks)
        self.shouldEvictCache = shouldEvictCache
    }
}

// English: A temporary-file lease is the only permission a cache maintainer
// needs before it may remove a media file.  Lease state is deliberately kept
// separate from disk-pressure decisions: low disk is never permission to
// delete a file that is still in use.
// Español: Un lease de archivo temporal es el único permiso que necesita el
// mantenedor de caché antes de borrar un archivo multimedia. La presión de
// disco nunca permite borrar un archivo que todavía está en uso.
// 中文：临时文件 lease 是缓存维护器删除媒体文件前唯一需要的授权；磁盘不足
// 不能绕过仍在使用文件的保护。
public struct PTTemporaryResourceLease: Sendable, Equatable, Hashable {
    public let id: UUID
    public let url: URL
    public let ownerID: UUID
    public let expiresAt: Date

    public init(id: UUID = UUID(),
                url: URL,
                ownerID: UUID,
                expiresAt: Date) {
        self.id = id
        self.url = url
        self.ownerID = ownerID
        self.expiresAt = expiresAt
    }
}

// English: The actor is deterministic when supplied with a clock and never
// performs file deletion itself.  Callers can therefore inspect the returned
// orphan list and delete only entries that are no longer leased.
// Español: El actor es determinista con un reloj inyectado y nunca borra
// archivos por sí mismo. El llamador decide qué huérfanos eliminar.
// 中文：注入时钟后该 Actor 具备确定性，且不直接删除文件；调用方只删除已无 lease
// 的过期孤儿。
public actor PTTemporaryResourceLeaseStore {
    private var leases: [UUID: PTTemporaryResourceLease] = [:]

    public init() {}

    public func acquire(url: URL,
                        ownerID: UUID,
                        ttl: TimeInterval,
                        now: Date = .now) -> PTTemporaryResourceLease? {
        guard ttl.isFinite, ttl > 0 else { return nil }
        let lease = PTTemporaryResourceLease(url: url,
                                              ownerID: ownerID,
                                              expiresAt: now.addingTimeInterval(ttl))
        leases[lease.id] = lease
        return lease
    }

    @discardableResult
    public func renew(_ leaseID: UUID,
                      ttl: TimeInterval,
                      now: Date = .now) -> PTTemporaryResourceLease? {
        guard ttl.isFinite, ttl > 0,
              let current = leases[leaseID] else { return nil }
        let renewed = PTTemporaryResourceLease(id: current.id,
                                                url: current.url,
                                                ownerID: current.ownerID,
                                                expiresAt: now.addingTimeInterval(ttl))
        leases[leaseID] = renewed
        return renewed
    }

    public func release(_ leaseID: UUID) {
        leases.removeValue(forKey: leaseID)
    }

    public func isLeased(_ url: URL, now: Date = .now) -> Bool {
        leases.values.contains { $0.url == url && $0.expiresAt > now }
    }

    public func activeLeases(now: Date = .now) -> [PTTemporaryResourceLease] {
        leases.values.filter { $0.expiresAt > now }
    }

    // Removes expired lease records and returns only URLs which have no
    // remaining active lease.  A file with two owners is never reported while
    // either owner is alive.
    @discardableResult
    public func reapExpired(now: Date = .now) -> [URL] {
        let expired = leases.values.filter { $0.expiresAt <= now }
        expired.forEach { leases.removeValue(forKey: $0.id) }
        let activeURLs = Set(leases.values.filter { $0.expiresAt > now }.map(\.url))
        var result = Set<URL>()
        for lease in expired where !activeURLs.contains(lease.url) {
            result.insert(lease.url)
        }
        return result.sorted { $0.absoluteString < $1.absoluteString }
    }

    public func removeAll() {
        leases.removeAll(keepingCapacity: false)
    }
}

// English: Broadcast resource-pressure changes without exposing platform-specific notifications to Core.
// Español: Difunde cambios de presión de recursos sin exponer notificaciones específicas de plataforma a Core.
// 中文：广播资源压力变化，不让 Core 暴露平台专属通知。
public actor PTResourcePressureCoordinator {
    private var snapshot: PTResourcePressureSnapshot
    private var observers: [UUID: @Sendable (PTResourcePressureSnapshot) -> Void] = [:]

    public init(snapshot: PTResourcePressureSnapshot = .init()) {
        self.snapshot = snapshot
    }

    public func update(_ snapshot: PTResourcePressureSnapshot) {
        self.snapshot = snapshot
        observers.values.forEach { $0(snapshot) }
    }

    public func current() -> PTResourcePressureSnapshot { snapshot }

    @discardableResult
    public func observe(_ handler: @escaping @Sendable (PTResourcePressureSnapshot) -> Void) -> PTCancellationRegistration {
        let identifier = UUID()
        observers[identifier] = handler
        handler(snapshot)
        return PTCancellationRegistration { [weak self] in
            Task { await self?.removeObserver(identifier) }
        }
    }

    public func decision(for budget: PTResourceBudget) -> PTResourceBudgetDecision {
        let memoryTooLow = budget.memoryBytes.map { (snapshot.availableMemoryBytes ?? .max) < $0 } ?? false
        let diskTooLow = budget.diskBytes.map { (snapshot.availableDiskBytes ?? .max) < $0 } ?? false
        // English: Critical pressure collapses new work to one lane; active work must not hide that safety limit.
        // Español: La presión crítica reduce el trabajo nuevo a un carril; el trabajo activo no puede ocultar ese límite.
        // 中文：临界压力下新任务固定收敛到一个并发通道，已有任务数量不能掩盖这个安全上限。
        let pressureLimit: Int
        switch snapshot.level {
        case .critical:
            pressureLimit = 1
        case .elevated:
            pressureLimit = max(1, budget.maxConcurrentTasks / 2)
        case .normal:
            pressureLimit = budget.maxConcurrentTasks
        }
        let availableSlots = max(1, budget.maxConcurrentTasks - snapshot.activeTaskCount)
        let concurrency = max(1, min(pressureLimit, availableSlots))
        return PTResourceBudgetDecision(allowed: !memoryTooLow && !diskTooLow,
                                        maxConcurrentTasks: concurrency,
                                        shouldEvictCache: snapshot.level != .normal || memoryTooLow || diskTooLow)
    }

    private func removeObserver(_ identifier: UUID) {
        observers.removeValue(forKey: identifier)
    }
}
