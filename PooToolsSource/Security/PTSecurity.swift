// English: Native security facade for iOS 17+ based on CryptoKit and Security.framework.
// Español: Fachada de seguridad nativa para iOS 17+ basada en CryptoKit y Security.framework.
// 中文：基于 CryptoKit 和 Security.framework 的 iOS 17+ 原生安全门面。

import Foundation
import CryptoKit
import Security
#if SWIFT_PACKAGE
import PToolsSecurityCore
#endif

public enum PTSecurityError: Error, LocalizedError, Sendable, Equatable {
    case invalidInput
    case keychain(OSStatus)
    case itemNotFound
    case authenticationRequired
    case userCancelled
    case policyConflict
    case encodingFailed
    case encryptionFailed
    case decryptionFailed
    case signingFailed
    case verificationFailed

    public var errorDescription: String? {
        switch self {
        case .invalidInput: return "安全参数无效 / Invalid security input / Entrada de seguridad no válida"
        case .keychain(let status): return "钥匙串错误 \(status) / Keychain error \(status) / Error de Keychain \(status)"
        case .itemNotFound: return "钥匙串项目不存在 / Keychain item not found / Elemento de Keychain no encontrado"
        case .userCancelled: return "用户取消了认证 / User authentication was cancelled / El usuario canceló la autenticación"
        case .policyConflict: return "钥匙串保护策略冲突 / Keychain protection policy conflict / Conflicto de política de protección de Keychain"
        case .authenticationRequired: return "需要用户认证 / User authentication is required / Se requiere autenticación del usuario"
        case .encodingFailed: return "编码失败 / Encoding failed / Error de codificación"
        case .encryptionFailed: return "加密失败 / Encryption failed / Error de cifrado"
        case .decryptionFailed: return "解密失败 / Decryption failed / Error de descifrado"
        case .signingFailed: return "签名失败 / Signing failed / Error de firma"
        case .verificationFailed: return "验签失败 / Verification failed / Error de verificación"
        }
    }
}

// English: Keep Security.framework behind a small injectable boundary. Production uses the
// system client; tests can assert exact lookup/write attributes and fault statuses without
// touching a user's Keychain.
// Español: Mantiene Security.framework detrás de un límite pequeño e inyectable. Producción
// usa el cliente del sistema; las pruebas pueden verificar atributos y estados sin tocar Keychain.
// 中文：将 Security.framework 放在一个小型可注入边界之后。生产环境使用系统客户端，测试可
// 精确断言查询/写入属性和故障状态，不触碰用户真实钥匙串。
internal protocol PTSecurityKeychainClient {
    func add(_ query: [CFString: Any]) -> OSStatus
    func update(_ query: [CFString: Any], attributes: [CFString: Any]) -> OSStatus
    func copyMatching(_ query: [CFString: Any], result: UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus
    func delete(_ query: [CFString: Any]) -> OSStatus
}

private struct PTSecuritySystemKeychainClient: PTSecurityKeychainClient {
    func add(_ query: [CFString: Any]) -> OSStatus {
        SecItemAdd(query as CFDictionary, nil)
    }

    func update(_ query: [CFString: Any], attributes: [CFString: Any]) -> OSStatus {
        SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
    }

    func copyMatching(_ query: [CFString: Any], result: UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus {
        SecItemCopyMatching(query as CFDictionary, result)
    }

    func delete(_ query: [CFString: Any]) -> OSStatus {
        SecItemDelete(query as CFDictionary)
    }
}

// English: Keep the injectable test seam behind one lock-protected Sendable owner.
// Español: Mantiene el punto de inyección de pruebas detrás de un único propietario
// Sendable protegido por bloqueo.
// 中文：将可注入的测试边界放入一个受锁保护的 Sendable 所有者中。
internal final class PTSecurityKeychainClientStore: @unchecked Sendable, PTSecurityKeychainClient {
    private let lock = NSLock()
    private var client: any PTSecurityKeychainClient

    init(client: any PTSecurityKeychainClient) {
        self.client = client
    }

    func replace(with client: any PTSecurityKeychainClient) {
        lock.lock()
        defer { lock.unlock() }
        self.client = client
    }

    func current() -> any PTSecurityKeychainClient {
        lock.lock()
        defer { lock.unlock() }
        return client
    }

    func add(_ query: [CFString: Any]) -> OSStatus {
        withClient { $0.add(query) }
    }

    func update(_ query: [CFString: Any], attributes: [CFString: Any]) -> OSStatus {
        withClient { $0.update(query, attributes: attributes) }
    }

    func copyMatching(_ query: [CFString: Any], result: UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus {
        withClient { $0.copyMatching(query, result: result) }
    }

    func delete(_ query: [CFString: Any]) -> OSStatus {
        withClient { $0.delete(query) }
    }

    private func withClient<T>(_ operation: (any PTSecurityKeychainClient) -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return operation(client)
    }
}

public enum PTSecurityHashAlgorithm: Sendable {
    case sha256
    case sha384
    case sha512
}

public enum PTKeychainAccessibility: Sendable {
    case whenUnlockedThisDeviceOnly
    case afterFirstUnlockThisDeviceOnly
    case whenPasscodeSetThisDeviceOnly

    fileprivate var value: CFString {
        switch self {
        case .whenUnlockedThisDeviceOnly: return kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        case .afterFirstUnlockThisDeviceOnly: return kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        case .whenPasscodeSetThisDeviceOnly: return kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly
        }
    }

    fileprivate var isPasscodeProtected: Bool {
        switch self {
        case .whenPasscodeSetThisDeviceOnly:
            return true
        case .whenUnlockedThisDeviceOnly, .afterFirstUnlockThisDeviceOnly:
            return false
        }
    }

    fileprivate var isDeviceOnly: Bool {
        true
    }
}

public struct PTKeychainOptions: Sendable {
    public let service: String
    public let account: String
    public let accessibility: PTKeychainAccessibility
    public let requiresBiometry: Bool
    public let synchronizable: Bool
    public let accessGroup: String?

    public init(service: String,
                account: String,
                accessibility: PTKeychainAccessibility = .whenUnlockedThisDeviceOnly,
                requiresBiometry: Bool = false,
                synchronizable: Bool = false,
                accessGroup: String? = nil) {
        self.service = service
        self.account = account
        self.accessibility = accessibility
        self.requiresBiometry = requiresBiometry
        self.synchronizable = synchronizable
        self.accessGroup = accessGroup
    }

    // English: Preserve the 5.x four-argument keychain initializer.
    // Español: Conserva el inicializador de llavero de cuatro argumentos de 5.x.
    // 中文：保留 5.x 四参数 Keychain 初始化器。
    public init(service: String,
                account: String,
                accessibility: PTKeychainAccessibility,
                requiresBiometry: Bool) {
        self.init(service: service,
                  account: account,
                  accessibility: accessibility,
                  requiresBiometry: requiresBiometry,
                  synchronizable: false,
                  accessGroup: nil)
    }
}

public enum PTSecurity {
    // English: This is internal test seam only; the public API remains synchronous and stable.
    // Español: Este es solo un punto de inyección interno para pruebas; la API pública permanece estable.
    // 中文：这是仅供测试使用的内部注入点，公开 API 保持同步且稳定。
    internal static let keychainClient = PTSecurityKeychainClientStore(client: PTSecuritySystemKeychainClient())

    public static func save(_ data: Data, options: PTKeychainOptions) throws {
        guard !data.isEmpty, isValid(options) else {
            throw PTSecurityError.invalidInput
        }
        try withKeychainAccess {
            let lookupQuery = matchingKeychainQuery(options: options)
            var addQuery = lookupQuery
            addQuery[kSecValueData] = data
            if options.requiresBiometry {
                var accessControlError: Unmanaged<CFError>?
                guard let accessControl = SecAccessControlCreateWithFlags(nil,
                                                                           options.accessibility.value,
                                                                           .biometryCurrentSet,
                                                                           &accessControlError) else {
                    _ = accessControlError?.takeRetainedValue()
                    throw PTSecurityError.keychain(errSecParam)
                }
                addQuery[kSecAttrAccessControl] = accessControl
            } else {
                addQuery[kSecAttrAccessible] = options.accessibility.value
            }

            let addStatus = keychainClient.add(addQuery)
            guard addStatus == errSecDuplicateItem else {
                guard addStatus == errSecSuccess else { throw PTSecurityError.keychain(addStatus) }
                return
            }

            let existingPolicy = try existingPolicy(for: lookupQuery)
            guard existingPolicy.matches(options: options) else {
                // English: Changing protection is never an implicit data update. A caller must
                // explicitly migrate/delete the item with a separately reviewed policy change.
                // Español: Cambiar la protección nunca es una actualización implícita; la migración
                // debe ser explícita y revisada por el llamador.
                // 中文：更改保护策略绝不隐式发生；调用方必须显式迁移/删除并经过单独审查。
                throw PTSecurityError.policyConflict
            }

            let updateStatus = keychainClient.update(lookupQuery, attributes: [kSecValueData: data])
            guard updateStatus == errSecSuccess else { throw mapKeychainStatus(updateStatus) }
        }
    }

    public static func read(options: PTKeychainOptions) throws -> Data {
        guard isValid(options) else {
            throw PTSecurityError.invalidInput
        }
        return try withKeychainAccess {
            var query = matchingKeychainQuery(options: options)
            query[kSecReturnData] = kCFBooleanTrue
            query[kSecMatchLimit] = kSecMatchLimitOne

            var result: CFTypeRef?
            let status = keychainClient.copyMatching(query, result: &result)
            guard status == errSecSuccess else {
                throw mapKeychainStatus(status)
            }
            guard let data = result as? Data else { throw PTSecurityError.encodingFailed }
            return data
        }
    }

    public static func delete(options: PTKeychainOptions) throws {
        guard isValid(options) else {
            throw PTSecurityError.invalidInput
        }
        try withKeychainAccess {
            let status = keychainClient.delete(matchingKeychainQuery(options: options))
            guard status == errSecSuccess || status == errSecItemNotFound else {
                throw mapKeychainStatus(status)
            }
        }
    }

    public static func deleteAll(service: String) throws {
        guard !service.isEmpty else { throw PTSecurityError.invalidInput }
        try withKeychainAccess {
            let query: [CFString: Any] = [
                kSecClass: kSecClassGenericPassword,
                kSecAttrService: service
            ]
            let status = keychainClient.delete(query)
            guard status == errSecSuccess || status == errSecItemNotFound else {
                throw mapKeychainStatus(status)
            }
        }
    }

    public static func digest(_ data: Data, algorithm: PTSecurityHashAlgorithm = .sha256) -> Data {
        switch algorithm {
        case .sha256: return Data(SHA256.hash(data: data))
        case .sha384: return Data(SHA384.hash(data: data))
        case .sha512: return Data(SHA512.hash(data: data))
        }
    }

    public static func hmacSHA256(_ data: Data, key: Data) -> Data {
        Data(HMAC<SHA256>.authenticationCode(for: data, using: SymmetricKey(data: key)))
    }

    public static func encrypt(_ data: Data, key: Data) throws -> Data {
        guard isValidAESKey(key) else { throw PTSecurityError.invalidInput }
        do {
            let sealedBox = try AES.GCM.seal(data, using: SymmetricKey(data: key))
            guard let combined = sealedBox.combined else { throw PTSecurityError.encryptionFailed }
            return combined
        } catch let error as PTSecurityError {
            throw error
        } catch {
            throw PTSecurityError.encryptionFailed
        }
    }

    public static func decrypt(_ data: Data, key: Data) throws -> Data {
        guard isValidAESKey(key) else { throw PTSecurityError.invalidInput }
        do {
            return try AES.GCM.open(AES.GCM.SealedBox(combined: data), using: SymmetricKey(data: key))
        } catch {
            throw PTSecurityError.decryptionFailed
        }
    }

    public static func makeSigningKey() -> (privateKey: Data, publicKey: Data) {
        let privateKey = P256.Signing.PrivateKey()
        return (privateKey.rawRepresentation, privateKey.publicKey.x963Representation)
    }

    public static func sign(_ data: Data, privateKey: Data) throws -> Data {
        do {
            let key = try P256.Signing.PrivateKey(rawRepresentation: privateKey)
            return try key.signature(for: data).derRepresentation
        } catch {
            throw PTSecurityError.signingFailed
        }
    }

    public static func verify(_ signature: Data, data: Data, publicKey: Data) throws -> Bool {
        do {
            let key = try P256.Signing.PublicKey(x963Representation: publicKey)
            return key.isValidSignature(try P256.Signing.ECDSASignature(derRepresentation: signature), for: data)
        } catch {
            throw PTSecurityError.verificationFailed
        }
    }

    private struct ExistingKeychainPolicy {
        let usesAccessControl: Bool
        let accessibility: CFTypeRef?

        func matches(options: PTKeychainOptions) -> Bool {
            if options.requiresBiometry {
                // Security.framework does not expose enough portable information here to prove
                // that an existing ACL is specifically biometryCurrentSet. Fail closed instead
                // of treating any access-control object as biometric protection.
                return false
            }
            guard !usesAccessControl, let accessibility else { return false }
            return CFEqual(accessibility, options.accessibility.value)
        }
    }

    private static func existingPolicy(for lookupQuery: [CFString: Any]) throws -> ExistingKeychainPolicy {
        var query = lookupQuery
        query[kSecReturnAttributes] = kCFBooleanTrue
        query[kSecMatchLimit] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = keychainClient.copyMatching(query, result: &result)
        guard status == errSecSuccess else { throw mapKeychainStatus(status) }
        guard let attributes = result as? NSDictionary else {
            throw PTSecurityError.keychain(errSecDecode)
        }
        let accessControl = attributes.object(forKey: kSecAttrAccessControl) as Any?
        let accessibility = attributes.object(forKey: kSecAttrAccessible) as CFTypeRef?
        return ExistingKeychainPolicy(
            usesAccessControl: accessControl != nil,
            accessibility: accessibility
        )
    }

    private static func mapKeychainStatus(_ status: OSStatus) -> PTSecurityError {
#if SWIFT_PACKAGE
        switch PTSecurityKeychainQueryBuilder.map(status) {
        case .success:
            return .keychain(status)
        case .itemNotFound:
            return .itemNotFound
        case .authenticationRequired:
            return .authenticationRequired
        case .userCancelled:
            return .userCancelled
        case .osStatus:
            return .keychain(status)
        }
#else
        switch status {
        case errSecItemNotFound:
            return .itemNotFound
        case errSecInteractionNotAllowed, errSecAuthFailed:
            return .authenticationRequired
        case errSecUserCanceled:
            return .userCancelled
        default:
            return .keychain(status)
        }
#endif
    }

    private static func isValidAESKey(_ key: Data) -> Bool {
        [16, 24, 32].contains(key.count)
    }

    private static func matchingKeychainQuery(options: PTKeychainOptions) -> [CFString: Any] {
#if SWIFT_PACKAGE
        return PTSecurityKeychainQueryBuilder.makeQuery(for: PTSecurityKeychainQuerySpec(
            service: options.service,
            account: options.account,
            synchronizable: options.synchronizable,
            accessGroup: options.accessGroup
        ))
#else
        var query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: options.service,
            kSecAttrAccount: options.account
        ]
        if options.synchronizable { query[kSecAttrSynchronizable] = kCFBooleanTrue as Any }
        if let accessGroup = options.accessGroup { query[kSecAttrAccessGroup] = accessGroup }
        return query
#endif
    }

    private static func isValid(_ options: PTKeychainOptions) -> Bool {
#if SWIFT_PACKAGE
        return PTSecurityKeychainQueryBuilder.isValid(
            PTSecurityKeychainQuerySpec(service: options.service,
                                        account: options.account,
                                        synchronizable: options.synchronizable,
                                        accessGroup: options.accessGroup),
            requiresBiometry: options.requiresBiometry,
            passcodeProtectedAccessibility: options.accessibility.isPasscodeProtected,
            isDeviceOnlyAccessibility: options.accessibility.isDeviceOnly
        )
#else
        guard !options.service.isEmpty, !options.account.isEmpty else { return false }
        guard options.accessGroup?.isEmpty != true else { return false }
        guard !(options.requiresBiometry && options.synchronizable) else { return false }
        guard !(options.accessibility.isPasscodeProtected && options.synchronizable) else { return false }
        return !(options.accessibility.isDeviceOnly && options.synchronizable)
#endif
    }

    private static func withKeychainAccess<T>(_ operation: () throws -> T) rethrows -> T {
#if SWIFT_PACKAGE
        try PTSecurityKeychainEngine.shared.withExclusiveAccess(operation)
#else
        try operation()
#endif
    }
}
