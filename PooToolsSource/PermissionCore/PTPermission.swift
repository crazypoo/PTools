//
//  PTPermission.swift
//  PooTools
//
//  SwiftPM facade for the canonical permission core.
//  Fachada SwiftPM para el núcleo canónico de permisos.
//  SwiftPM 入口统一转发到规范权限核心，避免旧的 direct-source duplicate。
//

import PToolsPermissionCore

// English: Keep one permission owner in SwiftPM. Feature targets and the umbrella
// target now use the same PToolsPermissionCore implementation.
// Español: Mantiene un único propietario de permisos en SwiftPM.
// 中文：SwiftPM 下只保留一个权限实现所有者，功能 target 与 umbrella 共用同一核心。
public typealias PTPermission = PToolsPermissionCore.PTPermission

@MainActor
public extension PTPermission {
    var localisedName: String {
        PTPermissionText.permission_name(for: kind)
    }
}
