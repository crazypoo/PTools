//
//  PTLayerExports.swift
//  PooTools
//
//  Re-export the canonical SwiftPM layers.
//  Reexporta las capas SwiftPM canónicas.
//  重新导出规范 SwiftPM 层。
//

// English: PTools is distributed through SwiftPM; direct-source module bridges are not
// an active ownership path anymore.
// Español: PTools se distribuye mediante SwiftPM; los puentes de módulos por código directo
// ya no son una ruta de propiedad activa.
// 中文：PTools 只通过 SwiftPM 分发，direct-source 模块桥不再是 active ownership 路径。
#if SWIFT_PACKAGE
@_exported import PToolsCore
@_exported import PToolsApplicationLinks
@_exported import PToolsDate
@_exported import PToolsUIFoundation
@_exported import PToolsPermissionCore
#endif
