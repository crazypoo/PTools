//
//  PTSecurityKeychainQuery.swift
//  PTools
//
// English: One query builder and OSStatus vocabulary shared by the native security facades.
// Español: Un único constructor de consultas y vocabulario OSStatus compartido por las fachadas de seguridad nativas.
// 中文：由原生安全门面共享的统一查询构造器和 OSStatus 语义。
//

import Foundation
import Security

public struct PTSecurityKeychainQuerySpec: Sendable, Hashable {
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

public enum PTSecurityKeychainStatus: Sendable, Equatable {
    case success
    case itemNotFound
    case authenticationRequired
    case userCancelled
    case osStatus(Int32)
}

// English: Serialize every Keychain facade through one process-wide critical
// section. The system Keychain is shared by PTSecurity, PTKeychainService and
// other adapters, so per-facade locks do not prevent cross-facade races.
// Español: Serializa todas las fachadas de Keychain mediante una única sección
// crítica de proceso. Las cerraduras por fachada no evitan carreras cruzadas.
// 中文：所有 Keychain 门面共享进程级临界区，避免不同门面各自加锁仍发生竞态。
public final class PTSecurityKeychainEngine: @unchecked Sendable {
    public static let shared = PTSecurityKeychainEngine()

    private let lock = NSLock()

    public init() {}

    public func withExclusiveAccess<T>(_ operation: () throws -> T) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        return try operation()
    }
}

public enum PTSecurityKeychainQueryBuilder {
    /// Validates only constraints that can be proven locally. Access-group ownership
    /// remains an entitlement responsibility of the host application.
    public static func isValid(_ spec: PTSecurityKeychainQuerySpec,
                               requiresBiometry: Bool = false,
                               passcodeProtectedAccessibility: Bool = false) -> Bool {
        isValid(spec,
                requiresBiometry: requiresBiometry,
                passcodeProtectedAccessibility: passcodeProtectedAccessibility,
                isDeviceOnlyAccessibility: false)
    }

    public static func isValid(_ spec: PTSecurityKeychainQuerySpec,
                               requiresBiometry: Bool,
                               passcodeProtectedAccessibility: Bool,
                               isDeviceOnlyAccessibility: Bool) -> Bool {
        guard !spec.service.isEmpty, !spec.account.isEmpty else { return false }
        if let accessGroup = spec.accessGroup, accessGroup.isEmpty { return false }
        guard !(requiresBiometry && spec.synchronizable) else { return false }
        guard !(passcodeProtectedAccessibility && spec.synchronizable) else { return false }
        guard !(isDeviceOnlyAccessibility && spec.synchronizable) else { return false }
        return true
    }

    public static func makeQuery(for spec: PTSecurityKeychainQuerySpec) -> [CFString: Any] {
        var query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: spec.service as NSString,
            kSecAttrAccount: spec.account as NSString
        ]
        if spec.synchronizable {
            query[kSecAttrSynchronizable] = kCFBooleanTrue as Any
        }
        if let accessGroup = spec.accessGroup {
            query[kSecAttrAccessGroup] = accessGroup as NSString
        }
        return query
    }

    public static func makeCandidates(for spec: PTSecurityKeychainQuerySpec) -> [[CFString: Any]] {
        let canonical = makeQuery(for: spec)
        var legacy = canonical
        legacy[kSecAttrAccount] = Data(spec.account.utf8)
        return [canonical, legacy]
    }

    public static func map(_ status: OSStatus) -> PTSecurityKeychainStatus {
        switch status {
        case errSecSuccess:
            return .success
        case errSecItemNotFound:
            return .itemNotFound
        case errSecInteractionNotAllowed, errSecAuthFailed:
            return .authenticationRequired
        case errSecUserCanceled:
            return .userCancelled
        default:
            return .osStatus(status)
        }
    }
}
