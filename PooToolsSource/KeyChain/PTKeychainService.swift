//
//  PTKeychainService.swift
//  PooTools
//
// English: Provide a typed Security boundary with update, synchronizable, and OSStatus-aware operations.
// Español: Proporciona un límite Security tipado con actualización, sincronización y operaciones conscientes de OSStatus.
// 中文：提供类型化的 Security 边界，支持更新、同步和 OSStatus 错误处理。
//

import Foundation
import Security

#if SWIFT_PACKAGE
// English: Re-export the Core-owned error contract for the standalone Swift Package target.
// Español: Reexporta el contrato de errores propiedad de Core para el target Swift Package independiente.
// 中文：为独立的 Swift Package target 重新导出 Core 所有的错误契约。
@_exported import ptools
import PToolsSecurityCore
#endif

public struct PTKeychainQuery: Sendable, Hashable {
    public let service: String
    public let account: String
    public let synchronizable: Bool
    public let accessGroup: String?

    public init(service: String,
                account: String,
                synchronizable: Bool = false,
                accessGroup: String? = nil) {
        self.service = service
        self.account = account
        self.synchronizable = synchronizable
        self.accessGroup = accessGroup
    }
}

// English: Keep Security calls synchronous and stateless so callers can choose their own actor boundary.
// Español: Mantiene las llamadas Security síncronas y sin estado para que el llamador elija su límite de actor.
// 中文：保持 Security 调用同步且无状态，让调用方自行选择 actor 边界。
public final class PTKeychainService: @unchecked Sendable {
    public static let shared = PTKeychainService()

    public init() {}

    @discardableResult
    public func set(_ value: Data, for query: PTKeychainQuery) -> Result<Void, PTKeychainError> {
        guard isValid(query) else { return .failure(.invalidQuery) }
        guard !value.isEmpty else { return .failure(.invalidData) }
        return withKeychainAccess {
            for candidate in queryCandidates(for: query) {
                let status = SecItemCopyMatching(candidate as CFDictionary, nil)
                if status == errSecSuccess {
                    let updateStatus = SecItemUpdate(candidate as CFDictionary,
                                                     [kSecValueData: value] as CFDictionary)
                    return updateStatus == errSecSuccess ? .success(()) : .failure(.osStatus(updateStatus))
                }
                if status != errSecItemNotFound {
                    return .failure(.osStatus(status))
                }
            }

            var lookup = canonicalQuery(for: query)
            lookup[kSecValueData] = value
            let addStatus = SecItemAdd(lookup as CFDictionary, nil)
            if addStatus == errSecSuccess { return .success(()) }
            guard addStatus == errSecDuplicateItem else { return .failure(.osStatus(addStatus)) }
            for candidate in queryCandidates(for: query) {
                if SecItemCopyMatching(candidate as CFDictionary, nil) == errSecSuccess {
                    let updateStatus = SecItemUpdate(candidate as CFDictionary,
                                                     [kSecValueData: value] as CFDictionary)
                    return updateStatus == errSecSuccess ? .success(()) : .failure(.osStatus(updateStatus))
                }
            }
            return .failure(.osStatus(addStatus))
        }
    }

    public func data(for query: PTKeychainQuery) -> Result<Data?, PTKeychainError> {
        guard isValid(query) else { return .failure(.invalidQuery) }
        return withKeychainAccess {
            for candidate in queryCandidates(for: query) {
                var lookup = candidate
                lookup[kSecReturnData] = kCFBooleanTrue as Any
                lookup[kSecMatchLimit] = kSecMatchLimitOne

                var item: CFTypeRef?
                let status = SecItemCopyMatching(lookup as CFDictionary, &item)
                if status == errSecSuccess {
                    guard let value = item as? Data else { return .failure(.osStatus(errSecDecode)) }
                    return .success(value)
                }
                if status != errSecItemNotFound { return .failure(.osStatus(status)) }
            }
            return .success(nil)
        }
    }

    @discardableResult
    public func remove(_ query: PTKeychainQuery) -> Result<Void, PTKeychainError> {
        guard isValid(query) else { return .failure(.invalidQuery) }
        return withKeychainAccess {
            for candidate in queryCandidates(for: query) {
                let status = SecItemDelete(candidate as CFDictionary)
                guard status == errSecSuccess || status == errSecItemNotFound else {
                    return .failure(.osStatus(status))
                }
            }
            return .success(())
        }
    }

    @discardableResult
    public func removeAll(service: String, accessGroup: String? = nil) -> Result<Void, PTKeychainError> {
        guard !service.isEmpty, accessGroup?.isEmpty != true else { return .failure(.invalidQuery) }
        return withKeychainAccess {
            var query: [CFString: Any] = [
                kSecClass: kSecClassGenericPassword,
                kSecAttrService: service as NSString
            ]
            if let accessGroup, !accessGroup.isEmpty {
                query[kSecAttrAccessGroup] = accessGroup as NSString
            }
            let status = SecItemDelete(query as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else {
                return .failure(.osStatus(status))
            }
            return .success(())
        }
    }

    private func isValid(_ query: PTKeychainQuery) -> Bool {
        PTSecurityKeychainQueryBuilder.isValid(
            PTSecurityKeychainQuerySpec(service: query.service,
                                        account: query.account,
                                        synchronizable: query.synchronizable,
                                        accessGroup: query.accessGroup)
        )
    }

    private func canonicalQuery(for query: PTKeychainQuery) -> [CFString: Any] {
        PTSecurityKeychainQueryBuilder.makeQuery(
            for: PTSecurityKeychainQuerySpec(service: query.service,
                                             account: query.account,
                                             synchronizable: query.synchronizable,
                                             accessGroup: query.accessGroup)
        )
    }

    // PTKeyChain historically stored kSecAttrAccount as UTF-8 Data. Keep the
    // legacy candidate after the canonical String account so updates do not
    // create duplicate records for an existing service/account pair.
    private func queryCandidates(for query: PTKeychainQuery) -> [[CFString: Any]] {
        PTSecurityKeychainQueryBuilder.makeCandidates(
            for: PTSecurityKeychainQuerySpec(service: query.service,
                                             account: query.account,
                                             synchronizable: query.synchronizable,
                                             accessGroup: query.accessGroup)
        )
    }

    private func withKeychainAccess<T>(_ operation: () -> T) -> T {
#if SWIFT_PACKAGE
        PTSecurityKeychainEngine.shared.withExclusiveAccess(operation)
#else
        operation()
#endif
    }
}
