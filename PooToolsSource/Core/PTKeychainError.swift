//
//  PTKeychainError.swift
//  PooTools
//
// English: Keep one public Keychain error contract shared by iCloud and typed Keychain services.
// Español: Mantiene un único contrato público de errores de Keychain compartido por iCloud y los servicios tipados.
// 中文：为 iCloud 和类型化 Keychain 服务提供唯一的公开 Keychain 错误契约。
//

import Foundation

#if canImport(Security)
import Security
#endif

// English: The integer payload keeps this shared contract independent from the Security framework.
// Español: La carga entera mantiene este contrato compartido independiente del framework Security.
// 中文：使用整数错误码让共享契约不依赖 Security 框架。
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
            #if canImport(Security)
            return SecCopyErrorMessageString(OSStatus(status), nil) as String?
                ?? "Keychain OSStatus: \(status)"
            #else
            return "Keychain OSStatus: \(status)"
            #endif
        }
    }
}
