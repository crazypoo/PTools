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
#endif

public struct PTKeychainQuery: Sendable, Hashable {
    public let service: String
    public let account: String
    public let synchronizable: Bool

    public init(service: String,
                account: String,
                synchronizable: Bool = false) {
        self.service = service
        self.account = account
        self.synchronizable = synchronizable
    }
}

// English: Keep Security calls synchronous and stateless so callers can choose their own actor boundary.
// Español: Mantiene las llamadas Security síncronas y sin estado para que el llamador elija su límite de actor.
// 中文：保持 Security 调用同步且无状态，让调用方自行选择 actor 边界。
public final class PTKeychainService: Sendable {
    public static let shared = PTKeychainService()

    public init() {}

    @discardableResult
    public func set(_ value: Data, for query: PTKeychainQuery) -> Result<Void, PTKeychainError> {
        guard isValid(query) else { return .failure(.invalidQuery) }
        var lookup = baseQuery(for: query)
        let status = SecItemCopyMatching(lookup as CFDictionary, nil)

        if status == errSecSuccess {
            let updateStatus = SecItemUpdate(lookup as CFDictionary,
                                             [kSecValueData: value] as CFDictionary)
            return updateStatus == errSecSuccess ? .success(()) : .failure(.osStatus(updateStatus))
        }

        guard status == errSecItemNotFound else { return .failure(.osStatus(status)) }
        lookup[kSecValueData] = value
        let addStatus = SecItemAdd(lookup as CFDictionary, nil)
        return addStatus == errSecSuccess ? .success(()) : .failure(.osStatus(addStatus))
    }

    public func data(for query: PTKeychainQuery) -> Result<Data?, PTKeychainError> {
        guard isValid(query) else { return .failure(.invalidQuery) }
        var lookup = baseQuery(for: query)
        lookup[kSecReturnData] = kCFBooleanTrue as Any
        lookup[kSecMatchLimit] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(lookup as CFDictionary, &item)
        if status == errSecItemNotFound { return .success(nil) }
        guard status == errSecSuccess else { return .failure(.osStatus(status)) }
        guard let value = item as? Data else { return .failure(.osStatus(errSecDecode)) }
        return .success(value)
    }

    @discardableResult
    public func remove(_ query: PTKeychainQuery) -> Result<Void, PTKeychainError> {
        guard isValid(query) else { return .failure(.invalidQuery) }
        let status = SecItemDelete(baseQuery(for: query) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            return .failure(.osStatus(status))
        }
        return .success(())
    }

    private func isValid(_ query: PTKeychainQuery) -> Bool {
        !query.service.isEmpty && !query.account.isEmpty
    }

    private func baseQuery(for query: PTKeychainQuery) -> [CFString: Any] {
        var values: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: query.service as NSString,
            kSecAttrAccount: query.account as NSString
        ]
        if query.synchronizable {
            values[kSecAttrSynchronizable] = kCFBooleanTrue as Any
        }
        return values
    }
}
