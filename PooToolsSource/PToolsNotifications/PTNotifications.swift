// English: Typed local and remote notification contracts for iOS 17 and Swift 6.
// Español: Contratos tipados de notificaciones locales y remotas para iOS 17 y Swift 6.
// 中文：面向 iOS 17 和 Swift 6 的类型化本地与远程通知契约。

import Foundation
#if SWIFT_PACKAGE
import PToolsRouteCore
import PTNotificationPermission
#endif

#if canImport(UserNotifications)
import UserNotifications
import UniformTypeIdentifiers
#if (os(iOS) || os(watchOS)) && canImport(CoreLocation)
import CoreLocation
#endif

public struct PTNotificationID: RawRepresentable, Codable, Hashable, Sendable, ExpressibleByStringLiteral {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { self.init(rawValue: value) }
}

public struct PTNotificationActionID: RawRepresentable, Codable, Hashable, Sendable, ExpressibleByStringLiteral {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { self.init(rawValue: value) }
}

public struct PTNotificationCategoryID: RawRepresentable, Codable, Hashable, Sendable, ExpressibleByStringLiteral {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { self.init(rawValue: value) }
}

public struct PTNotificationActionOptions: OptionSet, Codable, Sendable, Hashable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let authenticationRequired = Self(rawValue: 1 << 0)
    public static let destructive = Self(rawValue: 1 << 1)
    public static let foreground = Self(rawValue: 1 << 2)
}

public struct PTNotificationAction: Codable, Sendable, Hashable {
    public let id: PTNotificationActionID
    public let title: String
    public let options: PTNotificationActionOptions

    public init(id: PTNotificationActionID,
                title: String,
                options: PTNotificationActionOptions = []) {
        self.id = id
        self.title = title
        self.options = options
    }
}

public struct PTNotificationCategory: Codable, Sendable, Hashable {
    public let id: PTNotificationCategoryID
    public let actions: [PTNotificationAction]

    public init(id: PTNotificationCategoryID, actions: [PTNotificationAction] = []) {
        self.id = id
        self.actions = actions
    }
}

public enum PTNotificationPresentationPolicy: String, Codable, Sendable {
    case none
    case banner
    case list
    case sound
    case badge
    case all
}

public struct PTNotificationCalendarComponents: Codable, Sendable, Equatable {
    public let values: [String: Int]
    public init(values: [String: Int]) { self.values = values }
}

// English: Value-only location trigger input; Core Location objects stay inside scheduling.
// Español: Entrada de trigger de ubicación basada solo en valores; los objetos de Core Location quedan dentro del scheduling.
// 中文：位置触发器只暴露值类型，Core Location 对象限制在调度实现内部。
public struct PTNotificationLocationTrigger: Codable, Sendable, Equatable {
    public let identifier: String
    public let latitude: Double
    public let longitude: Double
    public let radius: Double
    public let repeats: Bool

    public init(identifier: String = "PTools.Notification.Location",
                latitude: Double,
                longitude: Double,
                radius: Double = 100,
                repeats: Bool = false) {
        self.identifier = identifier
        self.latitude = latitude
        self.longitude = longitude
        self.radius = radius
        self.repeats = repeats
    }
}

public enum PTNotificationTrigger: Codable, Sendable, Equatable {
    case timeInterval(TimeInterval, repeats: Bool)
    case calendar(PTNotificationCalendarComponents, repeats: Bool)
    case location(PTNotificationLocationTrigger)
    case remote
}

public struct PTNotificationAttachment: Codable, Sendable, Equatable {
    public let identifier: String
    public let fileURL: URL
    public let typeIdentifier: String?

    public init(identifier: String,
                fileURL: URL,
                typeIdentifier: String? = nil) {
        self.identifier = identifier
        self.fileURL = fileURL
        self.typeIdentifier = typeIdentifier
    }
}

public struct PTNotificationPayload: Codable, Sendable, Equatable {
    public let title: String?
    public let body: String?
    public let badge: Int?
    public let categoryID: PTNotificationCategoryID?
    public let userInfo: [String: String]
    public let route: PTRouteRequest?

    public init(title: String? = nil,
                body: String? = nil,
                badge: Int? = nil,
                categoryID: PTNotificationCategoryID? = nil,
                userInfo: [String: String] = [:],
                route: PTRouteRequest? = nil) {
        self.title = title
        self.body = body
        self.badge = badge
        self.categoryID = categoryID
        self.userInfo = userInfo
        self.route = route
    }
}

public struct PTNotificationRequest: Codable, Sendable, Equatable {
    public let id: PTNotificationID
    public let payload: PTNotificationPayload
    public let trigger: PTNotificationTrigger
    public let attachments: [PTNotificationAttachment]

    public init(id: PTNotificationID,
                payload: PTNotificationPayload,
                trigger: PTNotificationTrigger = .remote,
                attachments: [PTNotificationAttachment] = []) {
        self.id = id
        self.payload = payload
        self.trigger = trigger
        self.attachments = attachments
    }
}

@MainActor
public protocol PTNotificationRouteAdapter: AnyObject {
    func open(route: PTRouteRequest) async
}

private final class PTNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    private let policyLock = NSLock()
    private var policy: PTNotificationPresentationPolicy = .all
    private let routeLock = NSLock()
    private var routeHandler: (@MainActor @Sendable (PTRouteRequest) async -> Void)?
    private var handledRouteIDs: [String: Date] = [:]

    func setPolicy(_ policy: PTNotificationPresentationPolicy) {
        policyLock.lock()
        self.policy = policy
        policyLock.unlock()
    }

    func setRouteHandler(_ handler: (@MainActor @Sendable (PTRouteRequest) async -> Void)?) {
        routeLock.lock()
        routeHandler = handler
        routeLock.unlock()
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        policyLock.lock()
        let currentPolicy = policy
        policyLock.unlock()
        completionHandler(Self.options(for: currentPolicy))
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let routeHandler: (@MainActor @Sendable (PTRouteRequest) async -> Void)?
        routeLock.lock()
        routeHandler = self.routeHandler
        routeLock.unlock()
        completionHandler()

        // A tap without an installed route adapter must remain deliverable after
        // the host installs one; do not consume it in the de-duplication ledger.
        guard routeHandler != nil else { return }

        guard let encodedRoute = response.notification.request.content.userInfo["pt.route"] as? String,
              let data = Data(base64Encoded: encodedRoute),
              let route = try? JSONDecoder().decode(PTRouteRequest.self, from: data) else {
            return
        }
        let revision = response.notification.request.content.userInfo["pt.eventRevision"] as? String ?? ""
        let eventTimestamp = response.notification.date.timeIntervalSinceReferenceDate.bitPattern
        let eventID = "\(response.notification.request.identifier)|\(response.actionIdentifier)|\(revision)|\(eventTimestamp)"
        routeLock.lock()
        let now = Date()
        handledRouteIDs = handledRouteIDs.filter { now.timeIntervalSince($0.value) < 10 * 60 }
        let isNew = handledRouteIDs[eventID] == nil
        if isNew { handledRouteIDs[eventID] = now }
        routeLock.unlock()
        guard isNew else { return }
        Task { @MainActor in
            await routeHandler?(route)
        }
    }

    private static func options(for policy: PTNotificationPresentationPolicy) -> UNNotificationPresentationOptions {
        switch policy {
        case .none: return []
        case .banner: return [.banner]
        case .list: return [.list]
        case .sound: return [.sound]
        case .badge: return [.badge]
        case .all: return [.banner, .list, .sound, .badge]
        }
    }
}

// English: Forward notification callbacks to an existing host delegate instead of
// silently replacing its ownership. PTools routes are merged exactly once.
// Español: Reenvía callbacks al delegado del host existente en lugar de reemplazarlo
// silenciosamente. Las rutas de PTools se combinan una sola vez.
// 中文：把通知回调组合转发给宿主已有 delegate，避免静默夺取所有权；PTools 路由只处理一次。
private final class PTNotificationDelegateMultiplexer: NSObject, UNUserNotificationCenterDelegate {
    private weak var hostDelegate: UNUserNotificationCenterDelegate?
    private let ptoolsDelegate: PTNotificationDelegate

    init(hostDelegate: UNUserNotificationCenterDelegate?,
         ptoolsDelegate: PTNotificationDelegate) {
        self.hostDelegate = hostDelegate
        self.ptoolsDelegate = ptoolsDelegate
        super.init()
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        let merger = PTNotificationPresentationMerger(completion: completionHandler)
        ptoolsDelegate.userNotificationCenter(center, willPresent: notification) { merger.submit($0) }
        guard let hostDelegate,
              hostDelegate.responds(to: #selector(UNUserNotificationCenterDelegate.userNotificationCenter(_:willPresent:withCompletionHandler:))) else {
            merger.submit([])
            return
        }
        hostDelegate.userNotificationCenter?(center,
                                             willPresent: notification,
                                             withCompletionHandler: { merger.submit($0) })
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let merger = PTNotificationCompletionMerger(completion: completionHandler)
        ptoolsDelegate.userNotificationCenter(center, didReceive: response) { merger.submit() }
        guard let hostDelegate,
              hostDelegate.responds(to: #selector(UNUserNotificationCenterDelegate.userNotificationCenter(_:didReceive:withCompletionHandler:))) else {
            merger.submit()
            return
        }
        hostDelegate.userNotificationCenter?(center,
                                             didReceive: response,
                                             withCompletionHandler: { merger.submit() })
    }
}

private final class PTNotificationPresentationMerger: @unchecked Sendable {
    private let lock = NSLock()
    private var remaining = 2
    private var options: UNNotificationPresentationOptions = []
    private let completion: (UNNotificationPresentationOptions) -> Void

    init(completion: @escaping (UNNotificationPresentationOptions) -> Void) {
        self.completion = completion
    }

    func submit(_ options: UNNotificationPresentationOptions) {
        lock.lock()
        self.options.formUnion(options)
        remaining -= 1
        let shouldComplete = remaining == 0
        let result = self.options
        lock.unlock()
        if shouldComplete { completion(result) }
    }
}

private final class PTNotificationCompletionMerger: @unchecked Sendable {
    private let lock = NSLock()
    private var remaining = 2
    private let completion: () -> Void

    init(completion: @escaping () -> Void) {
        self.completion = completion
    }

    func submit() {
        lock.lock()
        remaining -= 1
        let shouldComplete = remaining == 0
        lock.unlock()
        if shouldComplete { completion() }
    }
}

@MainActor
public final class PTNotificationCenter: NSObject {
    public static let shared = PTNotificationCenter()
    public var presentationPolicy: PTNotificationPresentationPolicy = .all {
        didSet { delegateProxy.setPolicy(presentationPolicy) }
    }
    public weak var routeAdapter: (any PTNotificationRouteAdapter)? {
        didSet {
            guard routeAdapter != nil else {
                delegateProxy.setRouteHandler(nil)
                return
            }
            delegateProxy.setRouteHandler { [weak self] route in
                await self?.routeAdapter?.open(route: route)
            }
        }
    }

    public private(set) var deviceToken: String?
    public var onDeviceTokenChange: (@MainActor @Sendable (String) -> Void)?

    private let center: UNUserNotificationCenter
    private let delegateProxy = PTNotificationDelegate()
    private var delegateMultiplexer: PTNotificationDelegateMultiplexer!
    private let permission = PTPermissionNotification()

    public init(center: UNUserNotificationCenter = .current()) {
        self.center = center
        super.init()
        delegateProxy.setPolicy(presentationPolicy)
        delegateMultiplexer = PTNotificationDelegateMultiplexer(hostDelegate: center.delegate,
                                                                 ptoolsDelegate: delegateProxy)
        center.delegate = delegateMultiplexer
    }

    public func requestAuthorization(options: UNAuthorizationOptions = [.alert, .sound, .badge]) async throws -> Bool {
        _ = await permission.requestAuthorization(options: options)
        return permission.authorizationState.isGranted
    }

    public func authorizationStatus() async -> UNAuthorizationStatus {
        _ = await permission.refreshAuthorizationState()
        switch permission.authorizationState {
        case .authorized, .limited: return .authorized
        case .provisional: return .provisional
        case .notDetermined: return .notDetermined
        case .denied, .restricted, .unavailable: return .denied
#if os(iOS)
        case .ephemeral: return .ephemeral
#else
        case .ephemeral: return .authorized
#endif
        }
    }

    public func register(categories: [PTNotificationCategory]) {
        let values = categories.map { category in
            UNNotificationCategory(identifier: category.id.rawValue,
                                   actions: category.actions.map(makeAction),
                                   intentIdentifiers: [],
                                   options: [])
        }
        center.setNotificationCategories(Set(values))
    }

    public func schedule(_ request: PTNotificationRequest) async throws {
        let content = UNMutableNotificationContent()
        content.title = request.payload.title ?? ""
        content.body = request.payload.body ?? ""
        content.badge = request.payload.badge.map(NSNumber.init(value:))
        content.categoryIdentifier = request.payload.categoryID?.rawValue ?? ""
        content.userInfo = request.payload.userInfo.reduce(into: [AnyHashable: Any]()) { result, item in
            result[item.key] = item.value
        }
        // A newly scheduled request gets a fresh delivery revision even when
        // its public identifier is reused.
        content.userInfo["pt.eventRevision"] = UUID().uuidString
        if let route = request.payload.route,
           let data = try? JSONEncoder().encode(route) {
            content.userInfo["pt.route"] = data.base64EncodedString()
        }
        guard request.attachments.count <= 4 else { throw PTNotificationError.invalidAttachment }
        content.attachments = try request.attachments.map { attachment in
            guard !attachment.identifier.isEmpty,
                  attachment.fileURL.isFileURL,
                  FileManager.default.fileExists(atPath: attachment.fileURL.path),
                  let fileSize = try? attachment.fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                  fileSize >= 0,
                  fileSize <= 10 * 1024 * 1024 else {
                throw PTNotificationError.invalidAttachment
            }
            let options = attachment.typeIdentifier.map {
                [UNNotificationAttachmentOptionsTypeHintKey: $0] as [AnyHashable: Any]
            }
            return try UNNotificationAttachment(identifier: attachment.identifier,
                                                url: attachment.fileURL,
                                                options: options)
        }

        let notificationTrigger: UNNotificationTrigger?
        switch request.trigger {
        case .remote:
            throw PTNotificationError.remoteRequiresServerDelivery
        case .timeInterval(let interval, let repeats):
            guard interval.isFinite, interval > 0,
                  !repeats || interval >= 60 else { throw PTNotificationError.invalidTrigger }
            notificationTrigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: repeats)
        case .calendar(let components, let repeats):
            guard !components.values.isEmpty else { throw PTNotificationError.invalidTrigger }
            var dateComponents = DateComponents()
            for (key, value) in components.values {
                switch key {
                case "era": dateComponents.era = value
                case "year": dateComponents.year = value
                case "month": dateComponents.month = value
                case "day": dateComponents.day = value
                case "hour": dateComponents.hour = value
                case "minute": dateComponents.minute = value
                case "second": dateComponents.second = value
                case "weekday": dateComponents.weekday = value
                default: continue
                }
            }
            notificationTrigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: repeats)
        case .location(let location):
#if (os(iOS) || os(watchOS)) && canImport(CoreLocation)
            guard !location.identifier.isEmpty,
                  location.latitude.isFinite,
                  location.longitude.isFinite,
                  location.radius.isFinite,
                  (-90...90).contains(location.latitude),
                  (-180...180).contains(location.longitude),
                  location.radius > 0,
                  location.radius <= 100_000 else { throw PTNotificationError.invalidTrigger }
            let region = CLCircularRegion(center: CLLocationCoordinate2D(latitude: location.latitude,
                                                                          longitude: location.longitude),
                                          radius: location.radius,
                                          identifier: location.identifier)
            region.notifyOnEntry = true
            region.notifyOnExit = false
            notificationTrigger = UNLocationNotificationTrigger(region: region, repeats: location.repeats)
#else
            throw PTNotificationError.locationUnavailable
#endif
        }

        try await center.add(UNNotificationRequest(identifier: request.id.rawValue,
                                                    content: content,
                                                    trigger: notificationTrigger))
    }

    public func removePending(ids: [PTNotificationID]) {
        center.removePendingNotificationRequests(withIdentifiers: ids.map(\.rawValue))
    }

    public func updateDeviceToken(_ token: Data) -> String {
        let value = token.map { String(format: "%02x", $0) }.joined()
        guard deviceToken != value else { return value }
        deviceToken = value
        onDeviceTokenChange?(value)
        return value
    }

    private func makeAction(_ action: PTNotificationAction) -> UNNotificationAction {
        var options: UNNotificationActionOptions = []
        if action.options.contains(.authenticationRequired) { options.insert(.authenticationRequired) }
        if action.options.contains(.destructive) { options.insert(.destructive) }
        if action.options.contains(.foreground) { options.insert(.foreground) }
        return UNNotificationAction(identifier: action.id.rawValue, title: action.title, options: options)
    }
}

public enum PTNotificationError: Error, Sendable, Equatable {
    case invalidTrigger
    case invalidAttachment
    case remoteRequiresServerDelivery
    case locationUnavailable
}

#else

public enum PTNotificationError: Error, Sendable, Equatable { case unavailable }

#endif
