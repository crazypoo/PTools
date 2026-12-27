// English: Re-export the SecurityCore-owned Keychain error for legacy imports.
// Español: Reexporta el error de Keychain propiedad de SecurityCore para los imports heredados.
// 中文：为历史 import 重新导出由 SecurityCore 所有的 Keychain 错误。

#if SWIFT_PACKAGE
@_exported import PToolsSecurityCore
#else
import Foundation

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
            return "Keychain OSStatus: \(status)"
        }
    }
}
#endif
