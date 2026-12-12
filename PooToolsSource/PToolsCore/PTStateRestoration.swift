//
//  PTStateRestoration.swift
//  PToolsCore
//
// English: Keep state restoration typed, schema-versioned, and independent from UIKit navigation.
// Español: Mantiene la restauración tipada, versionada por esquema e independiente de la navegación UIKit.
// 中文：让状态恢复保持类型化、带 schema 版本，并与 UIKit 导航解耦。
//

import Foundation

public enum PTStateRestorationAnchor: Sendable, Equatable {
    case root
    case navigation(path: [String])
    case tab(index: Int)
    case split(primary: String, secondary: String?)
}

public struct PTStateRestorationSnapshot: Sendable, Equatable {
    public let schemaVersion: Int
    public let anchor: PTStateRestorationAnchor
    public let values: [String: PTCoreJSONValue]

    public init(schemaVersion: Int,
                anchor: PTStateRestorationAnchor,
                values: [String: PTCoreJSONValue] = [:]) {
        self.schemaVersion = max(1, schemaVersion)
        self.anchor = anchor
        self.values = values
    }
}

public enum PTStateRestorationOutcome: Sendable, Equatable {
    case restored(PTStateRestorationSnapshot)
    case schemaMismatch(expected: Int, actual: Int)
    case anchorUnavailable
    case missing
}

// English: Store only the newest snapshot per restoration key and make schema failures explicit.
// Español: Guarda solo la instantánea más nueva por clave y hace explícitos los fallos de esquema.
// 中文：每个恢复键只保存最新快照，并明确返回 schema 不匹配结果。
public final class PTStateRestorationCoordinator: Sendable {
    private let storage = PTLocked([String: PTStateRestorationSnapshot]())

    public init() {}

    public func save(_ snapshot: PTStateRestorationSnapshot, for key: String) {
        guard !key.isEmpty else { return }
        storage.withLock { $0[key] = snapshot }
    }

    public func restore(for key: String,
                        expectedSchemaVersion: Int,
                        availableAnchors: Set<PTStateRestorationAnchor> = []) -> PTStateRestorationOutcome {
        guard let snapshot = storage.withLock({ $0[key] }) else { return .missing }
        guard snapshot.schemaVersion == expectedSchemaVersion else {
            return .schemaMismatch(expected: expectedSchemaVersion, actual: snapshot.schemaVersion)
        }
        guard availableAnchors.isEmpty || availableAnchors.contains(snapshot.anchor) else {
            return .anchorUnavailable
        }
        return .restored(snapshot)
    }

    public func removeValue(for key: String) {
        storage.withLock { $0.removeValue(forKey: key) }
    }

    public func removeAll() {
        storage.replace(with: [:])
    }
}

extension PTStateRestorationAnchor: Hashable {}
