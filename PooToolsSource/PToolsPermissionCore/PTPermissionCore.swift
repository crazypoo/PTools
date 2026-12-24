//
//  PTPermissionCore.swift
//  PToolsPermissionCore
//
//  Foundation-first permission contracts and exactly-once request bridging.
//  Contratos de permisos con base Foundation y puente de solicitud exactly-once.
//  Foundation 优先的权限契约与只完成一次的请求桥接。
//

// English: Compile the shared permission contracts once. UIKit is imported only on iOS
// for the app settings fallback; other platform builds keep the Foundation-only path.
// Español: Compila los contratos una sola vez; UIKit solo se usa para ajustes en iOS.
// 中文：共享权限契约仅编译一次；UIKit 只在 iOS 设置页回退路径使用，其他平台保持 Foundation-only。
import Foundation
import os.lock
#if canImport(UIKit) && os(iOS)
import UIKit
#endif

// English: Keep the legacy callback shape available to standalone system-service targets.
// Español: Mantiene disponible la forma de callback heredada para los targets independientes de servicios del sistema.
// 中文：为独立系统服务 target 保留旧版回调形态。
public typealias PTActionTask = @Sendable () -> Void

public enum PTPermissionStatus: Int, CustomStringConvertible, Equatable, Sendable {
    case authorized
    case denied
    case notDetermined
    case notSupported

    public var description: String {
        switch self {
        case .authorized: return "authorized"
        case .denied: return "denied"
        case .notDetermined: return "not determined"
        case .notSupported: return "not supported"
        }
    }
}

public enum PTPermissionCalendarAccess: Sendable, Equatable {
    case full
    case write
}

public enum PTPermissionLocationAccess: Sendable, Equatable {
    case whenInUse
    case always
}

public enum PTPermissionKind: Sendable, Equatable {
    case camera
    case notification
    case photoLibrary
    case microphone
    case calendar(access: PTPermissionCalendarAccess)
    case contacts
    case reminders
    case speech
    case location(access: PTPermissionLocationAccess)
    case motion
    case mediaLibrary
    case bluetooth
    case tracking
    case faceID
    case siri
    case health
    case custom(String)

    public var name: String {
        switch self {
        case .camera: return "Camera"
        case .notification: return "Notification"
        case .photoLibrary: return "Photo Library"
        case .microphone: return "Microphone"
        case .calendar(access: .write): return "Calendar Only Write"
        case .calendar(access: .full): return "Calendar"
        case .contacts: return "Contacts"
        case .reminders: return "Reminders"
        case .speech: return "Speech"
        case .location(access: .always): return "Location Always"
        case .location(access: .whenInUse): return "Location When Use"
        case .motion: return "Motion"
        case .mediaLibrary: return "Media Library"
        case .bluetooth: return "Bluetooth"
        case .tracking: return "Tracking"
        case .faceID: return "FaceID"
        case .siri: return "Siri"
        case .health: return "Health"
        case .custom(let value): return value
        }
    }
}

public enum PTPermissionError: Error, Equatable, Sendable, CustomStringConvertible {
    case notSupported
    case requestCancelled
    case missingUsageDescription(String)
    case requestFailed(String)

    public var description: String {
        switch self {
        case .notSupported: return "Permission is not supported."
        case .requestCancelled: return "Permission request was cancelled."
        case .missingUsageDescription(let key): return "Missing usage description: \(key)"
        case .requestFailed(let message): return message
        }
    }
}

public struct PTPermissionResult: Equatable, Sendable {
    public let kind: PTPermissionKind
    public let status: PTPermissionStatus
    public let authorizationState: PTPermissionAuthorizationState
    public let error: PTPermissionError?
    public let didRequest: Bool

    public init(kind: PTPermissionKind,
                status: PTPermissionStatus,
                authorizationState: PTPermissionAuthorizationState? = nil,
                error: PTPermissionError? = nil,
                didRequest: Bool = true) {
        self.kind = kind
        self.status = status
        self.authorizationState = authorizationState ?? {
            switch status {
            case .authorized: return .authorized
            case .denied: return .denied
            case .notDetermined: return .notDetermined
            case .notSupported: return .unavailable
            }
        }()
        self.error = error
        self.didRequest = didRequest
    }
}

// English: This protocol is MainActor-isolated because concrete services own system objects and delegate callbacks.
// Español: Este protocolo está aislado en MainActor porque los servicios concretos poseen objetos del sistema y callbacks de delegados.
// 中文：该协议隔离在 MainActor，因为具体服务持有系统对象并处理代理回调。
@MainActor
public protocol PTPermissionRequesting: AnyObject {
    var kind: PTPermissionKind { get }
    var status: PTPermissionStatus { get }
    var authorizationState: PTPermissionAuthorizationState { get }
    func request(completion: @escaping PTActionTask)
    func requestStatus() async -> PTPermissionStatus
    func requestAuthorizationState() async -> PTPermissionAuthorizationState
    func request() async -> PTPermissionResult
}

// English: The settings URL is a value-only boundary; UIKit decides how to present it in the optional UI layer.
// Español: La URL de ajustes es un límite de solo valores; UIKit decide cómo presentarla en la capa UI opcional.
// 中文：设置页 URL 是纯值边界，具体展示方式由可选的 UIKit UI 层决定。
public enum PTPermissionSettings {
    public static let applicationURL = URL(string: "app-settings:")
}

// English: Allow hosts to override settings presentation. iOS apps get a native fallback
// without requiring an explicit installation; non-UIKit clients keep the optional bridge.
// Español: Permite personalizar la presentación; las apps iOS tienen una ruta nativa predeterminada.
// 中文：支持宿主自定义设置页跳转；iOS App 无需手动注册即可使用系统默认跳转。
@MainActor
public enum PTPermissionSettingsRouter {
    private static var handler: (@MainActor @Sendable (URL?) -> Void)?

    public static func install(_ handler: @escaping @MainActor @Sendable (URL?) -> Void) {
        self.handler = handler
    }

    /// Remove a custom handler and restore the system fallback on supported iOS apps.
    public static func uninstall() {
        handler = nil
    }

    /// Convert the legacy Foundation-only app-settings value to the official UIKit URL.
    /// Custom URLs remain unchanged for permission subclasses that override settingsURL.
    @available(iOSApplicationExtension, unavailable)
    public static func resolvedURL(_ url: URL?) -> URL? {
#if canImport(UIKit) && os(iOS)
        guard let url else { return nil }
        if url == PTPermissionSettings.applicationURL {
            return URL(string: UIApplication.openSettingsURLString)
        }
#endif
        return url
    }

    @available(iOSApplicationExtension, unavailable)
    public static func open(_ url: URL? = PTPermissionSettings.applicationURL) {
        if let handler {
            handler(url)
            return
        }

#if canImport(UIKit) && os(iOS)
        guard let targetURL = resolvedURL(url) else {
            NSLog("[PTPermission] Could not construct the app settings URL.")
            return
        }
        UIApplication.shared.open(targetURL, options: [:]) { didOpen in
            if !didOpen {
                NSLog("[PTPermission] Failed to open settings: %@", targetURL.absoluteString)
            }
        }
#else
        NSLog("[PTPermission] No settings handler installed for this platform.")
#endif
    }
}

@MainActor
open class PTPermission: PTPermissionRequesting {
    public typealias Status = PTPermissionStatus
    public typealias Kind = PTPermissionKind
    public typealias CalendarAccess = PTPermissionCalendarAccess
    public typealias LocationAccess = PTPermissionLocationAccess

    open var authorized: Bool { status == .authorized }
    open var denied: Bool { status == .denied }
    open var notDetermined: Bool { status == .notDetermined }
    open var debugName: String { kind.name }

    // English: Expose one normalized state while keeping the legacy status API source-compatible.
    // Español: Expone un estado normalizado y conserva la API de estado heredada compatible con el código existente.
    // 中文：提供统一状态，同时保持旧版 status API 的源码兼容性。
    open var authorizationState: PTPermissionAuthorizationState {
        switch status {
        case .authorized: return .authorized
        case .denied: return .denied
        case .notDetermined: return .notDetermined
        case .notSupported: return .unavailable
        }
    }

    open var kind: Kind { .custom(String(describing: type(of: self))) }
    open var status: Status { .notSupported }
    open var settingsURL: URL? { PTPermissionSettings.applicationURL }
    open var canBePresentWithCustomInterface: Bool { true }

    // English: Coalesce concurrent authorization requests so one UI prompt and one
    // system callback serve all callers. The task is MainActor-owned and never crosses
    // the public boundary as a UIKit object.
    // Español: Agrupa solicitudes concurrentes para que una sola alerta y callback del
    // sistema atiendan a todos los llamadores.
    // 中文：合并并发权限请求，让一次系统弹窗和一次回调服务所有调用方。
    private var inFlightStatusTask: Task<Status, Never>?

    // English: Provide a safe fallback for compatibility UIs when the concrete permission target is not linked.
    // Español: Proporciona una alternativa segura para las UI compatibles cuando no se enlaza el target de permiso concreto.
    // 中文：当具体权限 target 未链接时，为兼容 UI 提供安全的兜底状态。
    public static func status(for kind: Kind) -> Status {
        .notSupported
    }

    public init() {}

    // English: The base implementation completes immediately instead of trapping, so an unsupported service cannot crash a caller.
    // Español: La implementación base finaliza inmediatamente en lugar de provocar un trap, para que un servicio no compatible no bloquee al llamador.
    // 中文：基类实现直接完成而不是触发 trap，避免不支持的服务导致调用方崩溃。
    open func request(completion: @escaping PTActionTask) {
        Self.completeRequest(completion)
    }

    public func currentStatus() -> Status { status }

    public nonisolated static func completeRequest(_ completion: @escaping @MainActor @Sendable () -> Void) {
        Task { @MainActor in
            completion()
        }
    }

    // English: Gate compatibility callbacks before crossing to MainActor so duplicate system callbacks complete only once.
    // Español: Filtra los callbacks compatibles antes de cruzar a MainActor para que callbacks duplicados solo completen una vez.
    // 中文：在进入 MainActor 前先给兼容回调加闸门，确保系统重复回调只完成一次。
    public nonisolated static func makeCompletionOnce(_ completion: @escaping PTActionTask) -> PTActionTask {
        let gate = OSAllocatedUnfairLock(initialState: false)
        return {
            let shouldComplete = gate.withLock { completed in
                guard !completed else { return false }
                completed = true
                return true
            }
            guard shouldComplete else { return }
            Self.completeRequest(completion)
        }
    }

    public func requestStatus() async -> Status {
        if status != .notDetermined {
            return status
        }

        if let inFlightStatusTask {
            return await inFlightStatusTask.value
        }

        let task = Task { @MainActor [weak self] in
            guard let self else { return Status.notSupported }
            return await self.requestStatusOnce()
        }
        inFlightStatusTask = task
        let result = await task.value
        inFlightStatusTask = nil
        return result
    }

    private func requestStatusOnce() async -> Status {
        if status != .notDetermined {
            return status
        }

        return await withCheckedContinuation { [weak self] continuation in
            let gate = OSAllocatedUnfairLock(initialState: false)
            guard let self else {
                continuation.resume(returning: .notSupported)
                return
            }

            self.request { [weak self] in
                let shouldResume = gate.withLock { didResume in
                    guard !didResume else { return false }
                    didResume = true
                    return true
                }
                guard shouldResume else { return }
                Task { @MainActor in
                    continuation.resume(returning: self?.status ?? .notSupported)
                }
            }
        }
    }

    // English: Provide the new normalized async entry without changing the legacy status return type.
    // Español: Proporciona la nueva entrada async normalizada sin cambiar el tipo de retorno de estado heredado.
    // 中文：新增统一状态的异步入口，不改变旧版 status 返回类型。
    public func requestAuthorizationState() async -> PTPermissionAuthorizationState {
        _ = await requestStatus()
        return authorizationState
    }

    @discardableResult
    public func request() async -> PTPermissionResult {
        let status = await requestStatus()
        let error: PTPermissionError? = status == .notSupported ? .notSupported : nil
        return PTPermissionResult(kind: kind,
                                  status: status,
                                  authorizationState: authorizationState,
                                  error: error)
    }

    @available(iOSApplicationExtension, unavailable)
    open func openSettingPage() {
        PTPermissionSettingsRouter.open(settingsURL)
    }

    @available(iOSApplicationExtension, unavailable)
    open func openSettings() {
        openSettingPage()
    }
}
