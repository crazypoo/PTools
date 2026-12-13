//
//  PTSessionScope.swift
//  PToolsCore
//
// English: Keep short-lived session ownership and stale-result rejection in one Foundation-only contract.
// Español: Mantiene la propiedad de sesiones cortas y el rechazo de resultados obsoletos en un contrato Foundation-only.
// 中文：在 Foundation-only 契约中统一管理短生命周期会话和陈旧结果拒绝。
//

import Foundation

// English: An immutable session identity can cross actors without carrying UI or feature state.
// Español: Una identidad de sesión inmutable puede cruzar actores sin transportar estado de UI o de función.
// 中文：不可变会话身份可以跨 actor 传递，不携带 UI 或业务状态。
// English: One session context is shared by lifecycle and observability APIs so aggregate builds cannot define two public symbols.
// Español: Un único contexto de sesión lo comparten ciclo de vida y observabilidad para evitar dos símbolos públicos en builds agregados.
// 中文：生命周期和可观测性 API 共用一个会话上下文，避免聚合构建产生两个公共同名符号。
public struct PTSessionContext: Codable, Sendable, Hashable {
    public let accountID: String?
    public let conversationID: String?
    public let sessionID: String
    public let startedAt: Date

    public init(sessionID: String = UUID().uuidString,
                startedAt: Date = .now,
                accountID: String? = nil,
                conversationID: String? = nil) {
        self.accountID = Self.normalized(accountID)
        self.conversationID = Self.normalized(conversationID)
        self.sessionID = sessionID
        self.startedAt = startedAt
    }

    private static func normalized(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

public struct PTSessionToken: Sendable, Hashable {
    public let sequence: UInt64
    public let id: UUID
    public let context: PTSessionContext

    public var accountID: String? { context.accountID }
    public var conversationID: String? { context.conversationID }

    fileprivate init(sequence: UInt64,
                     id: UUID = UUID(),
                     context: PTSessionContext = .init()) {
        self.sequence = sequence
        self.id = id
        self.context = context
    }
}

private struct PTSessionState: Sendable {
    var sequence: UInt64 = 0
    var current: PTSessionToken?
    var context = PTSessionContext()
    var observers: [UUID: @Sendable (PTSessionToken?) -> Void] = [:]
}

// English: Coordinate begin, advance, observation, and invalidation for one owner lifecycle.
// Español: Coordina begin, advance, observación e invalidación para el ciclo de vida de un propietario.
// 中文：为一个所有者生命周期统一协调开始、推进、观察和失效。
public final class PTSessionCoordinator: Sendable, PTInvalidating {
    private let state = PTLocked(PTSessionState())

    public init() {}

    public var current: PTSessionToken? {
        state.withLock { $0.current }
    }

    public var currentContext: PTSessionContext? {
        state.withLock { $0.current?.context }
    }

    // English: Begin creates the first session or advances the existing one and notifies observers once.
    // Español: Begin crea la primera sesión o avanza la existente y notifica una vez a los observadores.
    // 中文：开始会创建首个会话或推进现有会话，并只通知观察者一次。
    @discardableResult
    public func begin(accountID: String? = nil,
                      conversationID: String? = nil) -> PTSessionToken {
        advance(accountID: accountID, conversationID: conversationID)
    }

    @discardableResult
    public func advance(accountID: String? = nil,
                        conversationID: String? = nil) -> PTSessionToken {
        let result = state.withLock { state -> (PTSessionToken, [@Sendable (PTSessionToken?) -> Void]) in
            state.sequence &+= 1
            state.context = PTSessionContext(accountID: accountID,
                                             conversationID: conversationID)
            let token = PTSessionToken(sequence: state.sequence, context: state.context)
            state.current = token
            return (token, Array(state.observers.values))
        }
        result.1.forEach { $0(result.0) }
        return result.0
    }

    public func isCurrent(_ token: PTSessionToken) -> Bool {
        state.withLock { $0.current == token }
    }

    // English: Observation is immediately replayed with the current value so late subscribers have a deterministic state.
    // Español: La observación se reproduce inmediatamente con el valor actual para que los suscriptores tardíos tengan un estado determinista.
    // 中文：注册观察时立即回放当前值，让晚加入的观察者获得确定状态。
    @discardableResult
    public func observe(_ handler: @escaping @Sendable (PTSessionToken?) -> Void) -> PTCancellationRegistration {
        let identifier = UUID()
        let current = state.withLock { state -> PTSessionToken? in
            state.observers[identifier] = handler
            return state.current
        }
        handler(current)
        return PTCancellationRegistration { [weak self] in
            self?.state.withLock { $0.observers.removeValue(forKey: identifier) }
        }
    }

    public func invalidate() {
        let observers = state.withLock { state -> [@Sendable (PTSessionToken?) -> Void] in
            state.sequence &+= 1
            state.current = nil
            state.context = PTSessionContext()
            return Array(state.observers.values)
        }
        observers.forEach { $0(nil) }
    }
}
