//
//  PTMediaLifecycle.swift
//  PooTools
//

import Foundation
import UIKit
@preconcurrency import AVFoundation
#if canImport(PToolsCore)
import PToolsCore
#endif

// English: UI-bound media owners expose one idempotent cleanup operation.
// Español: Los propietarios multimedia ligados a UI exponen una única limpieza idempotente.
// 中文：绑定 UI 的媒体持有者统一提供幂等的清理入口。
@MainActor
public protocol PTMediaInvalidating: AnyObject {
    func invalidate()
}

// English: Playback ownership is a value, not a view-controller reference. It
// lets browser, full-screen, and PiP transitions be retried safely.
// Español: La propiedad de reproducción es un valor, no una referencia al
// controlador. Así las transiciones se pueden repetir de forma segura.
// 中文：播放 owner 是值而不是控制器引用，浏览器、全屏和画中画转移可以安全重试。
public enum PTMediaPlaybackOwner: Hashable, Sendable {
    case browser(UUID)
    case fullScreen(UUID)
    case pictureInPicture(UUID)
}

@MainActor
public final class PTMediaPlaybackOwnershipCoordinator {
    private var owners: [UUID: PTMediaPlaybackOwner] = [:]

    public init() {}

    @discardableResult
    public func claim(resourceID: UUID,
                      owner: PTMediaPlaybackOwner) -> Bool {
        guard owners[resourceID] == nil || owners[resourceID] == owner else {
            return false
        }
        owners[resourceID] = owner
        return true
    }

    // Returns true for both a real transfer and an already-completed transfer.
    // This is the idempotency boundary used by UIKit callbacks that can arrive
    // more than once during dismissal/backgrounding.
    @discardableResult
    public func transfer(resourceID: UUID,
                         from oldOwner: PTMediaPlaybackOwner,
                         to newOwner: PTMediaPlaybackOwner) -> Bool {
        guard let current = owners[resourceID] else { return false }
        if current == newOwner { return true }
        guard current == oldOwner else { return false }
        owners[resourceID] = newOwner
        return true
    }

    @discardableResult
    public func release(resourceID: UUID,
                        owner: PTMediaPlaybackOwner) -> Bool {
        guard owners[resourceID] == owner else { return false }
        owners.removeValue(forKey: resourceID)
        return true
    }

    public func owner(of resourceID: UUID) -> PTMediaPlaybackOwner? {
        owners[resourceID]
    }

    public func removeAll() {
        owners.removeAll(keepingCapacity: false)
    }
}

// English: One browser instance owns this scope. It is intentionally small:
// cells register work here, while shared caches remain reusable and are never
// used as a lifecycle registry for another browser instance.
// Español: Cada navegador posee este ámbito. Las celdas registran aquí su
// trabajo, mientras las cachés compartidas siguen siendo reutilizables.
// 中文：每个浏览器实例拥有独立 scope；Cell 的任务、player、observer 和 lease
// 都登记在这里，共享缓存不再承担实例生命周期管理。
@MainActor
public final class PTMediaResourceScope: PTMediaInvalidating {
    public let identifier: UUID
    public let leaseStore: PTTemporaryResourceLeaseStore

    private var tasks: [UUID: Task<Void, Never>] = [:]
    private var players: [UUID: AVPlayer] = [:]
    private var observations: [UUID: NSKeyValueObservation] = [:]
    private var notificationTokens: [UUID: NSObjectProtocol] = [:]
    private var leaseIDs: Set<UUID> = []
    private(set) public var isInvalidated = false

    public let ownership = PTMediaPlaybackOwnershipCoordinator()

    public init(identifier: UUID = UUID(),
                leaseStore: PTTemporaryResourceLeaseStore = .init()) {
        self.identifier = identifier
        self.leaseStore = leaseStore
    }

    @discardableResult
    public func register(task: Task<Void, Never>) -> UUID? {
        guard !isInvalidated else {
            task.cancel()
            return nil
        }
        let id = UUID()
        tasks[id] = task
        // Remove completed work from the browser scope instead of retaining
        // every historical load until the browser is dismissed.
        Task { @MainActor [weak self] in
            _ = await task.value
            self?.removeTask(id)
        }
        return id
    }

    public func removeTask(_ id: UUID) {
        tasks.removeValue(forKey: id)
    }

    public func cancelTask(_ id: UUID) {
        tasks.removeValue(forKey: id)?.cancel()
    }

    @discardableResult
    public func track(player: AVPlayer,
                      owner: PTMediaPlaybackOwner? = nil) -> UUID? {
        guard !isInvalidated else {
            player.pause()
            return nil
        }
        let id = UUID()
        players[id] = player
        if let owner {
            _ = ownership.claim(resourceID: id, owner: owner)
        }
        return id
    }

    public func player(for id: UUID) -> AVPlayer? { players[id] }

    public func resourceID(for player: AVPlayer) -> UUID? {
        players.first { $0.value === player }?.key
    }

    @discardableResult
    public func releasePlayer(_ id: UUID,
                              owner: PTMediaPlaybackOwner? = nil) -> Bool {
        if let owner, !ownership.release(resourceID: id, owner: owner) {
            return false
        }
        guard let player = players.removeValue(forKey: id) else { return false }
        player.pause()
        return true
    }

    @discardableResult
    public func register(observation: NSKeyValueObservation) -> UUID? {
        guard !isInvalidated else {
            observation.invalidate()
            return nil
        }
        let id = UUID()
        observations[id] = observation
        return id
    }

    @discardableResult
    public func register(notificationToken: NSObjectProtocol) -> UUID? {
        guard !isInvalidated else {
            NotificationCenter.default.removeObserver(notificationToken)
            return nil
        }
        let id = UUID()
        notificationTokens[id] = notificationToken
        return id
    }

    public func acquireTemporaryFileLease(url: URL,
                                           ttl: TimeInterval = 10 * 60,
                                           now: Date = .now) async -> PTTemporaryResourceLease? {
        guard !isInvalidated else { return nil }
        guard let lease = await leaseStore.acquire(url: url,
                                                   ownerID: identifier,
                                                   ttl: ttl,
                                                   now: now) else { return nil }
        guard !isInvalidated else {
            await leaseStore.release(lease.id)
            return nil
        }
        leaseIDs.insert(lease.id)
        return lease
    }

    @discardableResult
    public func renewTemporaryFileLease(_ lease: PTTemporaryResourceLease,
                                        ttl: TimeInterval = 10 * 60,
                                        now: Date = .now) async -> PTTemporaryResourceLease? {
        guard !isInvalidated, leaseIDs.contains(lease.id) else { return nil }
        return await leaseStore.renew(lease.id, ttl: ttl, now: now)
    }

    public func releaseTemporaryFileLease(_ lease: PTTemporaryResourceLease) async {
        guard leaseIDs.remove(lease.id) != nil else { return }
        await leaseStore.release(lease.id)
    }

    public func invalidate() {
        guard !isInvalidated else { return }
        isInvalidated = true

        tasks.values.forEach { $0.cancel() }
        tasks.removeAll(keepingCapacity: false)
        players.values.forEach { $0.pause() }
        players.removeAll(keepingCapacity: false)
        ownership.removeAll()
        observations.values.forEach { $0.invalidate() }
        observations.removeAll(keepingCapacity: false)
        notificationTokens.values.forEach { NotificationCenter.default.removeObserver($0) }
        notificationTokens.removeAll(keepingCapacity: false)

        let oldLeaseIDs = leaseIDs
        leaseIDs.removeAll(keepingCapacity: false)
        if !oldLeaseIDs.isEmpty {
            let store = leaseStore
            Task {
                for id in oldLeaseIDs {
                    await store.release(id)
                }
            }
        }
    }
}
