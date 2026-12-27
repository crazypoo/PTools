// English: Canonical typed Keychain facade shared by storage and iCloud adapters.
// Español: Fachada tipada canónica de Keychain compartida por Storage y los adaptadores de iCloud.
// 中文：Storage 与 iCloud 适配器共享的规范类型化 Keychain 门面。

import Foundation
import Security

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

public final class PTKeychainService: @unchecked Sendable {
    public static let shared = PTKeychainService()

    public init() {}

    @discardableResult
    public func set(_ value: Data, for query: PTKeychainQuery) -> Result<Void, PTKeychainError> {
        guard isValid(query) else { return .failure(.invalidQuery) }
        guard !value.isEmpty else { return .failure(.invalidData) }
        return withExclusiveAccess {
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
        return withExclusiveAccess {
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
        return withExclusiveAccess {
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
    public func removeAll(service: String,
                          accessGroup: String? = nil,
                          synchronizable: Bool = false) -> Result<Void, PTKeychainError> {
        guard !service.isEmpty, accessGroup?.isEmpty != true else { return .failure(.invalidQuery) }
        return withExclusiveAccess {
            var query: [CFString: Any] = [
                kSecClass: kSecClassGenericPassword,
                kSecAttrService: service as NSString
            ]
            if synchronizable { query[kSecAttrSynchronizable] = kCFBooleanTrue as Any }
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

    private func queryCandidates(for query: PTKeychainQuery) -> [[CFString: Any]] {
        PTSecurityKeychainQueryBuilder.makeCandidates(
            for: PTSecurityKeychainQuerySpec(service: query.service,
                                             account: query.account,
                                             synchronizable: query.synchronizable,
                                             accessGroup: query.accessGroup)
        )
    }

    private func withExclusiveAccess<T>(_ operation: () -> T) -> T {
        PTSecurityKeychainEngine.shared.withExclusiveAccess(operation)
    }
}
