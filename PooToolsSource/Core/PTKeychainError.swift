// English: Re-export the SecurityCore-owned Keychain error for legacy imports.
// Español: Reexporta el error de Keychain propiedad de SecurityCore para los imports heredados.
// 中文：为历史 import 重新导出由 SecurityCore 所有的 Keychain 错误。

#if SWIFT_PACKAGE
// SwiftPM is the supported distribution boundary. Keep the public historical
// import spelling, but let SecurityCore remain the only PTKeychainError owner.
@_exported import PToolsSecurityCore
#endif
