// English: Shared typed Keychain errors owned by the SecurityCore boundary.
// Español: Errores tipados compartidos de Keychain propiedad del límite SecurityCore.
// 中文：由 SecurityCore 统一拥有的类型化 Keychain 错误。

import Foundation
import Security

public enum PTKeychainError: Error, LocalizedError, Sendable, Equatable {
    case invalidQuery
    case invalidData
    case itemNotFound
    case osStatus(Int32)
    case unhandledError(Int32)

    public var errorDescription: String? {
        switch self {
        case .invalidQuery:
            return "The Keychain query is invalid."
        case .invalidData:
            return "The Keychain data is invalid."
        case .itemNotFound:
            return "The requested Keychain item was not found."
        case .osStatus(let status), .unhandledError(let status):
            return SecCopyErrorMessageString(OSStatus(status), nil) as String?
                ?? "Keychain OSStatus: \(status)"
        }
    }
}
