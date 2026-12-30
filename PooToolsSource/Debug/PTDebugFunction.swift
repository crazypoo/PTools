//
//  PTDebugFunction.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 22/4/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import UIKit
#if SWIFT_PACKAGE
import PToolsDebugInspectorUI
import PToolsDebugConsoleUI
import PToolsOverlay
import ptools
import PToolsStorage
import PToolsDebugCore
import PToolsDebugNetworkCore
import PooToolsNetwork
#endif
import Kingfisher
import CoreLocation

@objcMembers
public class PTDebugFunction: NSObject {
    //MARK: App測試模式的檢測
    ///App測試模式的檢測
    @MainActor class open func registerDefaultsFromSettingsBundle(pod:Bool = false) {
        // English: Install the optional adapter before Core asks for debug-aware behavior.
        // Español: Instala el adaptador opcional antes de que Core solicite un comportamiento consciente del diagnóstico.
        // 中文：在 Core 请求诊断相关行为前，先安装可选适配器。
        PTDebugRuntimeAdapter.install()
        let bundleSelected: Bundle
        if pod {
            bundleSelected = PTResourceResolver.bundle
        } else {
            bundleSelected = Bundle.main
        }
        
        if let settingsBundle = bundleSelected.path(forResource: "Settings", ofType: "bundle") {
            guard let settings = NSDictionary(contentsOfFile: settingsBundle.nsString.appendingPathComponent("Root.plist")),
                  let prefernces = settings["PreferenceSpecifiers"] as? [NSDictionary] else {
                PTNSLogConsole("Settings.bundle Root.plist 格式无效", levelType: .error, loggerType: .settings)
                return
            }
            var defaultsToRegister: [String: Any] = [:]
            for prefSpecification in prefernces {
                if let key :String = prefSpecification["Key"] as? String {
                    defaultsToRegister[key] = prefSpecification["DefaultValue"]
                }
            }
            UserDefaults.standard.register(defaults: defaultsToRegister)
        } else {
            PTNSLogConsole("没有发现Settings.bundle",levelType: PTLogMode,loggerType: .settings)
        }
    }

}

// English: Keep legacy Debug preference keys in the Debug product so Core no longer owns Debug configuration symbols.
// Español: Mantén las claves de preferencias heredadas de Debug en el producto Debug para que Core no posea símbolos de configuración de Debug.
// 中文：将旧 Debug 偏好 key 放回 Debug 产品，避免 Core 持有 Debug 配置符号。
public let PTDevMaskTouchBubbleKey = "PTDevMaskTouchBubbleKey"
public let PTDevMaskKey = "PTDevMaskKey"
public let ConsoleDebug = "UI_debug"
public let TouchInspectorDebug = "TS_debug"
public let TouchInspectorHitsDebug = "TS_Hit_debug"

// English: Immutable configuration crosses the Debug foundation boundary without carrying UIKit or UserDefaults state.
// Español: La configuración inmutable cruza el límite de Debug Foundation sin transportar estado de UIKit ni UserDefaults.
// 中文：不可变配置跨越 Debug Foundation 边界时不携带 UIKit 或 UserDefaults 状态。
public struct PTDebugConfiguration: Equatable, Sendable {
    public let consoleEnabled: Bool
    public let touchBubbleEnabled: Bool
    public let maskEnabled: Bool
    public let touchOverlayEnabled: Bool
    public let hitTestingEnabled: Bool
    public let mockLocationEnabled: Bool
    public let writesLogToFile: Bool

    public init(consoleEnabled: Bool = false,
                touchBubbleEnabled: Bool = true,
                maskEnabled: Bool = true,
                touchOverlayEnabled: Bool = true,
                hitTestingEnabled: Bool = true,
                mockLocationEnabled: Bool = false,
                writesLogToFile: Bool = false) {
        self.consoleEnabled = consoleEnabled
        self.touchBubbleEnabled = touchBubbleEnabled
        self.maskEnabled = maskEnabled
        self.touchOverlayEnabled = touchOverlayEnabled
        self.hitTestingEnabled = hitTestingEnabled
        self.mockLocationEnabled = mockLocationEnabled
        self.writesLogToFile = writesLogToFile
    }
}

// English: Keep legacy keys readable and writable while the Debug layer owns their typed accessors.
// Español: Mantén las claves heredadas legibles y escribibles mientras la capa Debug posee sus accesores tipados.
// 中文：由 Debug 层统一管理类型化访问，同时继续读写旧 key，保证 5.x 配置无损兼容。
@MainActor
public final class PTDebugPreferences {
    public static let shared = PTDebugPreferences()

    private let defaults: UserDefaults
    private let limits = PTDebugConfigurationLimits.default

    private enum Key {
        static let migrationMarker = "PTools.Debug.preferencesMigrated"
        static let console = "PTools.Debug.consoleEnabled"
        static let legacyConsole = ConsoleDebug
        static let touchBubble = "PTools.Debug.touchBubbleEnabled"
        static let legacyTouchBubble = PTDevMaskTouchBubbleKey
        static let mask = "PTools.Debug.maskEnabled"
        static let legacyMask = PTDevMaskKey
        static let touchOverlay = "PTools.Debug.touchOverlayEnabled"
        static let legacyTouchOverlay = TouchInspectorDebug
        static let hitTesting = "PTools.Debug.hitTestingEnabled"
        static let legacyHitTesting = TouchInspectorHitsDebug
        static let fontSize = "PTools.Debug.consoleFontSize"
        static let legacyFontSize = "LocalConsoleFontSize"
        static let fontColor = "PTools.Debug.consoleFontColorHex"
        static let legacyFontColor = "LocalConsoleFontColor"
        static let width = "PTools.Debug.consoleWidth"
        static let legacyWidth = "LocalConsole.Width"
        static let height = "PTools.Debug.consoleHeight"
        static let legacyHeight = "LocalConsole.Height"
        static let x = "PTools.Debug.consoleX"
        static let legacyX = "LocalConsole.X"
        static let y = "PTools.Debug.consoleY"
        static let legacyY = "LocalConsole.Y"
        static let latitude = "PTools.Debug.mockLocationLatitude"
        static let legacyLatitude = "MockLocationLat"
        static let longitude = "PTools.Debug.mockLocationLongitude"
        static let legacyLongitude = "MockLocationLng"
        static let mockLocation = "PTools.Debug.mockLocationEnabled"
        static let legacyMockLocation = "MockLocationOpen"
        static let writesLog = "PTools.Debug.writesLogToFile"
        static let legacyWritesLog = "LogWriteToTextFile"
    }

    public init(userDefaults: UserDefaults = .standard) {
        defaults = userDefaults
        migrateLegacyValuesIfNeeded()
        PTLogRuntimeConfiguration.defaultWritesToFile = writesLogToFile
    }

    public var configuration: PTDebugConfiguration {
        get {
            PTDebugConfiguration(consoleEnabled: isConsoleEnabled,
                                 touchBubbleEnabled: isTouchBubbleEnabled,
                                 maskEnabled: isMaskEnabled,
                                 touchOverlayEnabled: isTouchOverlayEnabled,
                                 hitTestingEnabled: isHitTestingEnabled,
                                 mockLocationEnabled: isMockLocationEnabled,
                                 writesLogToFile: writesLogToFile)
        }
        set {
            isConsoleEnabled = newValue.consoleEnabled
            isTouchBubbleEnabled = newValue.touchBubbleEnabled
            isMaskEnabled = newValue.maskEnabled
            isTouchOverlayEnabled = newValue.touchOverlayEnabled
            isHitTestingEnabled = newValue.hitTestingEnabled
            isMockLocationEnabled = newValue.mockLocationEnabled
            writesLogToFile = newValue.writesLogToFile
        }
    }

    public var isConsoleEnabled: Bool {
        get { bool(canonical: Key.console, legacy: Key.legacyConsole, defaultValue: false) }
        set { set(newValue, canonical: Key.console, legacy: Key.legacyConsole) }
    }

    public var isTouchBubbleEnabled: Bool {
        get { bool(canonical: Key.touchBubble, legacy: Key.legacyTouchBubble, defaultValue: true) }
        set { set(newValue, canonical: Key.touchBubble, legacy: Key.legacyTouchBubble) }
    }

    public var isMaskEnabled: Bool {
        get { bool(canonical: Key.mask, legacy: Key.legacyMask, defaultValue: true) }
        set { set(newValue, canonical: Key.mask, legacy: Key.legacyMask) }
    }

    public var isTouchOverlayEnabled: Bool {
        get { bool(canonical: Key.touchOverlay, legacy: Key.legacyTouchOverlay, defaultValue: true) }
        set { set(newValue, canonical: Key.touchOverlay, legacy: Key.legacyTouchOverlay) }
    }

    public var isHitTestingEnabled: Bool {
        get { bool(canonical: Key.hitTesting, legacy: Key.legacyHitTesting, defaultValue: true) }
        set { set(newValue, canonical: Key.hitTesting, legacy: Key.legacyHitTesting) }
    }

    public var consoleFontSize: CGFloat {
        get {
            let value = number(canonical: Key.fontSize, legacy: Key.legacyFontSize, defaultValue: 7.5)
            return CGFloat(PTDebugConfigurationValidation.bounded(Double(value), fallback: 7.5,
                                                                  range: limits.minimumFontSize...limits.maximumFontSize))
        }
        set {
            let value = PTDebugConfigurationValidation.bounded(Double(newValue), fallback: 7.5,
                                                               range: limits.minimumFontSize...limits.maximumFontSize)
            set(CGFloat(value), canonical: Key.fontSize, legacy: Key.legacyFontSize)
        }
    }

    public var consoleFontColorHex: String {
        get { string(canonical: Key.fontColor, legacy: Key.legacyFontColor, defaultValue: "#FFFFFF") }
        set { set(newValue, canonical: Key.fontColor, legacy: Key.legacyFontColor) }
    }

    public var consoleWidth: CGFloat? {
        get {
            optionalNumber(canonical: Key.width, legacy: Key.legacyWidth).flatMap {
                PTDebugConfigurationValidation.optionalBounded(Double($0), range: 1...limits.maximumDimension).map { CGFloat($0) }
            }
        }
        set {
            let value = newValue.flatMap { PTDebugConfigurationValidation.optionalBounded(Double($0), range: 1...limits.maximumDimension) }
            set(value.map { CGFloat($0) }, canonical: Key.width, legacy: Key.legacyWidth)
        }
    }

    public var consoleHeight: CGFloat? {
        get {
            optionalNumber(canonical: Key.height, legacy: Key.legacyHeight).flatMap {
                PTDebugConfigurationValidation.optionalBounded(Double($0), range: 1...limits.maximumDimension).map { CGFloat($0) }
            }
        }
        set {
            let value = newValue.flatMap { PTDebugConfigurationValidation.optionalBounded(Double($0), range: 1...limits.maximumDimension) }
            set(value.map { CGFloat($0) }, canonical: Key.height, legacy: Key.legacyHeight)
        }
    }

    public var consoleX: CGFloat? {
        get {
            optionalNumber(canonical: Key.x, legacy: Key.legacyX).flatMap {
                PTDebugConfigurationValidation.optionalBounded(Double($0), range: -limits.maximumCoordinate...limits.maximumCoordinate).map { CGFloat($0) }
            }
        }
        set {
            let value = newValue.flatMap { PTDebugConfigurationValidation.optionalBounded(Double($0), range: -limits.maximumCoordinate...limits.maximumCoordinate) }
            set(value.map { CGFloat($0) }, canonical: Key.x, legacy: Key.legacyX)
        }
    }

    public var consoleY: CGFloat? {
        get {
            optionalNumber(canonical: Key.y, legacy: Key.legacyY).flatMap {
                PTDebugConfigurationValidation.optionalBounded(Double($0), range: -limits.maximumCoordinate...limits.maximumCoordinate).map { CGFloat($0) }
            }
        }
        set {
            let value = newValue.flatMap { PTDebugConfigurationValidation.optionalBounded(Double($0), range: -limits.maximumCoordinate...limits.maximumCoordinate) }
            set(value.map { CGFloat($0) }, canonical: Key.y, legacy: Key.legacyY)
        }
    }

    public var mockLocationLatitude: CGFloat {
        get {
            let value = number(canonical: Key.latitude, legacy: Key.legacyLatitude, defaultValue: 0)
            return CGFloat(PTDebugConfigurationValidation.bounded(Double(value), fallback: 0,
                                                                  range: limits.latitudeRange))
        }
        set {
            let value = PTDebugConfigurationValidation.bounded(Double(newValue), fallback: 0,
                                                               range: limits.latitudeRange)
            set(CGFloat(value), canonical: Key.latitude, legacy: Key.legacyLatitude)
        }
    }

    public var mockLocationLongitude: CGFloat {
        get {
            let value = number(canonical: Key.longitude, legacy: Key.legacyLongitude, defaultValue: 0)
            return CGFloat(PTDebugConfigurationValidation.bounded(Double(value), fallback: 0,
                                                                  range: limits.longitudeRange))
        }
        set {
            let value = PTDebugConfigurationValidation.bounded(Double(newValue), fallback: 0,
                                                               range: limits.longitudeRange)
            set(CGFloat(value), canonical: Key.longitude, legacy: Key.legacyLongitude)
        }
    }

    /// Coordinates are optional state, not a pair of sentinel doubles.  This
    /// deliberately allows the valid equator/prime-meridian point (0, 0).
    public var hasMockLocationCoordinate: Bool {
        guard let latitude = optionalNumber(canonical: Key.latitude, legacy: Key.legacyLatitude),
              let longitude = optionalNumber(canonical: Key.longitude, legacy: Key.legacyLongitude) else {
            return false
        }
        return PTDebugConfigurationValidation.bounded(Double(latitude), fallback: .nan,
                                                       range: limits.latitudeRange).isFinite
            && PTDebugConfigurationValidation.bounded(Double(longitude), fallback: .nan,
                                                       range: limits.longitudeRange).isFinite
    }

    public var isMockLocationEnabled: Bool {
        get { bool(canonical: Key.mockLocation, legacy: Key.legacyMockLocation, defaultValue: false) }
        set { set(newValue, canonical: Key.mockLocation, legacy: Key.legacyMockLocation) }
    }

    public var writesLogToFile: Bool {
        get {
            #if DEBUG
            return bool(canonical: Key.writesLog, legacy: Key.legacyWritesLog, defaultValue: false)
            #else
            return bool(canonical: Key.writesLog, legacy: Key.legacyWritesLog, defaultValue: false)
            #endif
        }
        set {
            set(newValue, canonical: Key.writesLog, legacy: Key.legacyWritesLog)
            PTLogRuntimeConfiguration.defaultWritesToFile = newValue
        }
    }

    private func migrateLegacyValuesIfNeeded() {
        guard !defaults.bool(forKey: Key.migrationMarker) else { return }
        let pairs = [
            (Key.console, Key.legacyConsole),
            (Key.touchBubble, Key.legacyTouchBubble),
            (Key.mask, Key.legacyMask),
            (Key.touchOverlay, Key.legacyTouchOverlay),
            (Key.hitTesting, Key.legacyHitTesting),
            (Key.fontSize, Key.legacyFontSize),
            (Key.fontColor, Key.legacyFontColor),
            (Key.width, Key.legacyWidth),
            (Key.height, Key.legacyHeight),
            (Key.x, Key.legacyX),
            (Key.y, Key.legacyY),
            (Key.latitude, Key.legacyLatitude),
            (Key.longitude, Key.legacyLongitude),
            (Key.mockLocation, Key.legacyMockLocation),
            (Key.writesLog, Key.legacyWritesLog)
        ]
        pairs.forEach { canonical, legacy in
            guard defaults.object(forKey: canonical) == nil,
                  let value = defaults.object(forKey: legacy) else { return }
            defaults.set(value, forKey: canonical)
        }
        defaults.set(true, forKey: Key.migrationMarker)
    }

    private func bool(canonical: String, legacy: String, defaultValue: Bool) -> Bool {
        (defaults.object(forKey: canonical) as? NSNumber)?.boolValue
            ?? (defaults.object(forKey: legacy) as? NSNumber)?.boolValue
            ?? defaultValue
    }

    private func number(canonical: String, legacy: String, defaultValue: CGFloat) -> CGFloat {
        optionalNumber(canonical: canonical, legacy: legacy) ?? defaultValue
    }

    private func optionalNumber(canonical: String, legacy: String) -> CGFloat? {
        let value = defaults.object(forKey: canonical) ?? defaults.object(forKey: legacy)
        if let number = value as? NSNumber { return CGFloat(truncating: number) }
        if let value = value as? CGFloat { return value }
        return nil
    }

    private func string(canonical: String, legacy: String, defaultValue: String) -> String {
        (defaults.object(forKey: canonical) as? String)
            ?? (defaults.object(forKey: legacy) as? String)
            ?? defaultValue
    }

    private func set<T>(_ value: T?, canonical: String, legacy _: String) {
        defaults.set(value, forKey: canonical)
    }
}

// English: Plugins keep their original menu contract while gaining idempotent lifecycle hooks with safe defaults.
// Español: Los plugins conservan su contrato de menú original y obtienen hooks de ciclo de vida idempotentes con valores seguros.
// 中文：插件保留原有菜单契约，同时通过安全默认实现获得幂等生命周期钩子。
public protocol PTDebugPlugin: AnyObject {
    var title: String { get }
    var image: UIImage? { get }
    var group: String { get }
    var priority: Int { get }
    var isEnabled: Bool { get }
    var action: UIAction { get }
    var identifier: String { get }
    var isRunning: Bool { get }
    func start()
    func stop()
}

public extension PTDebugPlugin {
    var identifier: String { String(reflecting: type(of: self)) }
    var isRunning: Bool { isEnabled }
    func start() {}
    func stop() {}
}

// English: Collectors are lifecycle-owned by PTDebugManager and never expose mutable implementation state to UI.
// Español: PTDebugManager posee el ciclo de vida de los collectors y la UI nunca recibe su estado mutable interno.
// 中文：PTDebugManager 统一管理 Collector 生命周期，UI 不直接接触其可变实现状态。
@MainActor
public protocol PTDebugCollector: AnyObject {
    var identifier: String { get }
    var isRunning: Bool { get }
    func start()
    func stop()
}

public enum PTDebugCollectorError: Error, Equatable, Sendable {
    case failedToStart(String)
}

// English: PTDebugManager owns registration and lifecycle only; individual tools keep their own behavior.
// Español: PTDebugManager solo posee el registro y el ciclo de vida; cada herramienta conserva su comportamiento.
// 中文：PTDebugManager 只负责注册与生命周期，各工具保留自己的业务行为。
@MainActor
public final class PTDebugManager {
    public static let shared = PTDebugManager()

    private var plugins: [String: PTDebugPlugin] = [:]
    private var collectors: [String: PTDebugCollector] = [:]
    private var collectorOrder: [String] = []
    private var capabilityLeases = PTDebugCapabilityLeaseLedger()
    private var leasesByKey: [PTDebugCapabilityLeaseKey: PTDebugCapabilityLease] = [:]
    private var sessionIDs: [String: UUID] = [:]
    private var legacyLeases: [String: PTDebugCapabilityLease] = [:]
    private var generation: UInt64 = 0
    private var lifecycle = PTDebugLifecycleSnapshot()
    private var environmentStore = PTDebugEnvironmentSettingsStore()
    public private(set) var capabilityPolicy = PTDebugCapabilityPolicy.safeDefault
    public private(set) var lastCapabilityError: PTDebugCapabilityLeaseError?

    /// The single privacy decision point exposed to Debug UI and Studio.
    /// Callers must use this projection instead of duplicating policy checks.
    public var privacyMatrix: PTDebugPrivacyMatrix {
        PTDebugPrivacyMatrix(policy: capabilityPolicy)
    }

    /// The only access check used by Debug UI and integrations. Keeping this
    /// on the manager prevents a caller from silently treating a capability
    /// grant as permission to view, write, share or expose it remotely.
    public func isAllowed(_ level: PTDebugAccessLevel,
                          capability: PTDebugCapability,
                          automatic: Bool = false) -> Bool {
        privacyMatrix.isAllowed(level, capability: capability, automatic: automatic)
    }

    private init() {
        register(collector: PTConsoleCollector())
        register(collector: PTNetworkCollector())
        register(collector: PTLifecycleCollector())
        register(collector: PTInspectorCollector())
        register(collector: PTCrashCollector())
        register(collector: PTLeakCollector())
        register(collector: PTMockLocationCollector())
    }

    /// A stable presentation projection, independent of collector insertion
    /// order and unaffected by Swift Dictionary iteration order across builds.
    /// Hook ownership still lives exclusively in PTDebugHookRegistry.
    public var menuPlugins: [PTDebugPlugin] {
        plugins.keys.sorted().compactMap { plugins[$0] }
    }

    @discardableResult
    public func register(plugin: PTDebugPlugin) -> Bool {
        guard plugins[plugin.identifier] == nil else { return false }
        plugins[plugin.identifier] = plugin
        return true
    }

    @discardableResult
    public func replace(plugin: PTDebugPlugin) -> Bool {
        plugins.removeValue(forKey: plugin.identifier)?.stop()
        plugins[plugin.identifier] = plugin
        return true
    }

    public func unregister(pluginIdentifier: String) {
        plugins.removeValue(forKey: pluginIdentifier)?.stop()
    }

    public func clearPlugins() {
        plugins.values.forEach { $0.stop() }
        plugins.removeAll()
    }

    @discardableResult
    public func register(collector: PTDebugCollector) -> Bool {
        if let existing = collectors[collector.identifier], existing === collector {
            return PTDebugHookRegistry.shared.contains(Self.hookIdentifier(for: collector.identifier))
        }
        if let previous = collectors[collector.identifier], previous !== collector {
            let wasInstalled = PTDebugHookRegistry.shared.isInstalled(Self.hookIdentifier(for: previous.identifier))
            PTDebugHookRegistry.shared.unregister(identifier: Self.hookIdentifier(for: previous.identifier))
            previous.stop()
            collectors[collector.identifier] = collector
            let registered = registerCollectorHook(collector)
            guard registered else {
                collectors[collector.identifier] = previous
                _ = registerCollectorHook(previous)
                if wasInstalled {
                    _ = PTDebugHookRegistry.shared.install(identifier: Self.hookIdentifier(for: previous.identifier))
                }
                return false
            }
            if wasInstalled,
               !PTDebugHookRegistry.shared.install(identifier: Self.hookIdentifier(for: collector.identifier)) {
                PTDebugHookRegistry.shared.unregister(identifier: Self.hookIdentifier(for: collector.identifier))
                collectors[collector.identifier] = previous
                _ = registerCollectorHook(previous)
                _ = PTDebugHookRegistry.shared.install(identifier: Self.hookIdentifier(for: previous.identifier))
                return false
            }
            return true
        }
        if collectors[collector.identifier] == nil {
            collectorOrder.append(collector.identifier)
        }
        collectors[collector.identifier] = collector
        return registerCollectorHook(collector)
    }

    public func start(identifier: String) -> Bool {
        guard let capability = Self.capability(forCollectorIdentifier: identifier) else {
            // A plugin identifier is not a capability grant. Unknown entries
            // must not bypass the Debug privacy policy at this lifecycle boundary.
            lastCapabilityError = .deniedByPolicy
            return false
        }
        guard isAllowed(.localView, capability: capability) else {
            lastCapabilityError = .deniedByPolicy
            return false
        }
        let owner = "legacy.collector.\(identifier)"
        guard let lease = acquireLease(capability: capability, owner: owner, automatic: false) else {
            return false
        }
        legacyLeases[identifier] = lease
        return true
    }

    public func stop(identifier: String) -> Bool {
        if let lease = legacyLeases.removeValue(forKey: identifier) {
            return release(lease)
        }
        if Self.capability(forCollectorIdentifier: identifier) != nil {
            lastCapabilityError = .leaseNotFound
            return false
        }
        PTDebugHookRegistry.shared.uninstall(identifier: Self.hookIdentifier(for: identifier))
        plugins[identifier]?.stop()
        return true
    }

    /// Legacy explicit entry point.  It is no longer used by opening the
    /// console; callers must consciously request every capability.
    public func startAll() {
        let capabilities: Set<PTDebugCapability> = [
            .console, .lifecycle, .network, .crash, .leak, .mockLocation, .inspector
        ]
        _ = acquireLeases(capabilities: capabilities,
                          owner: "legacy-all",
                          sceneID: nil,
                          sessionID: nil,
                          access: .localView,
                          automatic: false)
    }

    /// Opens a local Debug session with only the requested capabilities.  The
    /// default is deliberately console-only; network/crash/leak/location and
    /// Inspector collectors are never started as a side effect of showing UI.
    @discardableResult
    public func startSession(owner: String,
                             capabilities: Set<PTDebugCapability> = [.console],
                             sceneID: String? = nil,
                             automatic: Bool = false,
                             access: PTDebugAccessLevel = .localView) -> [PTDebugCapabilityLease] {
        let sessionID = sessionID(for: owner, sceneID: sceneID)
        return acquireLeases(capabilities: capabilities,
                             owner: owner,
                             sceneID: sceneID,
                             sessionID: sessionID,
                             access: access,
                             automatic: automatic)
    }

    public func stopSession(owner: String) {
        sessionIDs = sessionIDs.filter { !$0.key.hasPrefix(owner + "|") }
        capabilityLeases.keys(for: owner).forEach { key in
            if let lease = leasesByKey[key] {
                _ = release(lease)
            } else {
                _ = releaseKey(key)
            }
        }
    }

    public func stopAll() {
        capabilityLeases.reset()
        leasesByKey.removeAll()
        legacyLeases.removeAll()
        sessionIDs.removeAll()
        plugins.values.forEach { $0.stop() }
        collectorOrder.reversed().forEach { identifier in
            PTDebugHookRegistry.shared.uninstall(identifier: Self.hookIdentifier(for: identifier))
        }
        generation &+= 1
        lifecycle = PTDebugLifecycleSnapshot(state: .stopped, generation: generation)
        publishLifecycleEvent()
    }

    public func collector(identifier: String) -> PTDebugCollector? {
        collectors[identifier]
    }

    public func isCollectorRunning(for capability: PTDebugCapability) -> Bool {
        Self.collectorIdentifiers(for: capability).allSatisfy { identifier in
            collectors[identifier]?.isRunning == true
        }
    }

    public func setLeakHandler(_ handler: (@MainActor @Sendable (PTPerformanceLeak) -> Void)?) {
        (collectors["leak"] as? PTLeakCollector)?.handler = handler
    }

    public var lifecycleSnapshot: PTDebugLifecycleSnapshot { lifecycle }

    public var environmentSettings: PTDebugEnvironmentSettings {
        environmentStore.current
    }

    /// Applies typed Debug budgets and capability enablement only while no
    /// collector lease is active. The returned token is the only valid handle
    /// for a conditional rollback.
    @discardableResult
    public func applyEnvironmentSettings(_ settings: PTDebugEnvironmentSettings) -> PTDebugEnvironmentChange? {
        guard capabilityLeases.count == 0,
              settings.enabledCapabilities.isSubset(of: capabilityPolicy.manuallyAllowed) else {
            lastCapabilityError = .failedToStart
            return nil
        }
        let beforePolicy = capabilityPolicy
        let afterPolicy = PTDebugCapabilityPolicy(
            manuallyAllowed: settings.enabledCapabilities,
            automaticallyAllowed: capabilityPolicy.automaticallyAllowed.intersection(settings.enabledCapabilities),
            access: capabilityPolicy.access)
        let change = environmentStore.apply(settings,
                                             beforePolicy: beforePolicy,
                                             afterPolicy: afterPolicy)
        capabilityPolicy = afterPolicy
        applyEnvironmentBudgets(settings)
        return change
    }

    @discardableResult
    public func rollbackEnvironmentSettings(_ change: PTDebugEnvironmentChange) -> Bool {
        guard capabilityLeases.count == 0,
              let beforePolicy = change.beforePolicy,
              let afterPolicy = change.afterPolicy,
              capabilityPolicy == afterPolicy else {
            lastCapabilityError = .failedToStart
            return false
        }
        guard environmentStore.rollback(change) else { return false }
        let settings = environmentStore.current
        guard settings == change.before else { return false }
        capabilityPolicy = beforePolicy
        applyEnvironmentBudgets(settings)
        return true
    }

    private func applyEnvironmentBudgets(_ settings: PTDebugEnvironmentSettings) {
        let revision = environmentStore.revision
        PTDebugEventCenter.shared.updateMaximumHistoryCount(settings.maximumTimelineEvents)
        PTDebugLogFileWriter.shared.updateBudget(maximumBytes: settings.maximumLogBytes,
                                                 revision: revision)
        Task {
            await PTNetworkCaptureCenter.shared.setMaximumRecords(settings.maximumNetworkRecords,
                                                                  revision: revision)
        }
    }

    @discardableResult
    public func acquire(capability: PTDebugCapability,
                        owner: String,
                        sceneID: String? = nil,
                        sessionID: UUID? = nil,
                        automatic: Bool = false,
                        access: PTDebugAccessLevel = .localView) -> Bool {
        !acquireLeases(capabilities: [capability],
                       owner: owner,
                       sceneID: sceneID,
                       sessionID: sessionID,
                       access: access,
                       automatic: automatic).isEmpty
    }

    @discardableResult
    public func acquire(capabilities: Set<PTDebugCapability>,
                        owner: String,
                        sceneID: String? = nil,
                        sessionID: UUID? = nil,
                        automatic: Bool = false,
                        access: PTDebugAccessLevel = .localView) -> Bool {
        !acquireLeases(capabilities: capabilities,
                       owner: owner,
                       sceneID: sceneID,
                       sessionID: sessionID,
                       access: access,
                       automatic: automatic).isEmpty
    }

    @discardableResult
    public func acquireLease(capability: PTDebugCapability,
                             owner: String,
                             sceneID: String? = nil,
                             sessionID: UUID? = nil,
                             automatic: Bool = false,
                             access: PTDebugAccessLevel = .localView) -> PTDebugCapabilityLease? {
        acquireLeases(capabilities: [capability],
                      owner: owner,
                      sceneID: sceneID,
                      sessionID: sessionID,
                      access: access,
                      automatic: automatic).first
    }

    /// Updates policy without implicitly stopping active collectors. Existing
    /// leases remain valid and must be explicitly released by their owner.
    @discardableResult
    public func updateCapabilityPolicy(_ policy: PTDebugCapabilityPolicy) -> Bool {
        guard capabilityLeases.count == 0 else { return false }
        capabilityPolicy = policy
        let current = environmentStore.current
        let synchronized = PTDebugEnvironmentSettings(
            maximumLogBytes: current.maximumLogBytes,
            maximumTimelineEvents: current.maximumTimelineEvents,
            maximumNetworkRecords: current.maximumNetworkRecords,
            enabledCapabilities: current.enabledCapabilities.intersection(policy.manuallyAllowed))
        environmentStore.synchronize(synchronized)
        return true
    }

    @discardableResult
    private func acquireLeases(capabilities: Set<PTDebugCapability>,
                               owner: String,
                               sceneID: String?,
                               sessionID: UUID?,
                               access: PTDebugAccessLevel,
                               automatic: Bool) -> [PTDebugCapabilityLease] {
        guard !owner.isEmpty else {
            lastCapabilityError = .invalidOwner
            return []
        }
        let requested = capabilities.sorted { $0.rawValue < $1.rawValue }
        guard !requested.isEmpty,
              requested.allSatisfy({ isAllowed(access, capability: $0, automatic: automatic) }) else {
            lastCapabilityError = .deniedByPolicy
            return []
        }

        let resolvedSessionID = sessionID ?? self.sessionID(for: owner, sceneID: sceneID)
        let existingKeys = requested.compactMap { capability -> PTDebugCapabilityLeaseKey? in
            let key = PTDebugCapabilityLeaseKey(owner: owner,
                                                sceneID: sceneID,
                                                sessionID: resolvedSessionID,
                                                capability: capability)
            return leasesByKey[key] == nil ? nil : key
        }
        if existingKeys.count == requested.count {
            lastCapabilityError = nil
            return existingKeys.compactMap { leasesByKey[$0] }
        }
        let transactionGeneration = generation &+ 1
        var acquiredKeys: [PTDebugCapabilityLeaseKey] = []
        var result: [PTDebugCapabilityLease] = []

        lifecycle = PTDebugLifecycleSnapshot(state: .starting,
                                             generation: lifecycle.generation,
                                             activeCapabilities: capabilityLeases.activeCapabilities,
                                             ownerCount: capabilityLeases.ownerCount)
        for capability in requested {
            let key = PTDebugCapabilityLeaseKey(owner: owner,
                                                sceneID: sceneID,
                                                sessionID: resolvedSessionID,
                                                capability: capability)
            if let existing = leasesByKey[key] {
                result.append(existing)
                continue
            }
            let transition = capabilityLeases.acquire(key)
            if transition == .activate, !startCollectors(for: capability) {
                _ = capabilityLeases.release(key)
                rollback(acquiredKeys)
                lifecycle = PTDebugLifecycleSnapshot(state: .failed,
                                                     generation: lifecycle.generation,
                                                     activeCapabilities: capabilityLeases.activeCapabilities,
                                                     ownerCount: capabilityLeases.ownerCount,
                                                     lastError: PTDebugHookRegistry.shared.lastError)
                lastCapabilityError = .failedToStart
                publishLifecycleEvent()
                return []
            }
            acquiredKeys.append(key)
            let lease = PTDebugCapabilityLease(key: key, issuedGeneration: transactionGeneration)
            leasesByKey[key] = lease
            result.append(lease)
        }
        generation = transactionGeneration
        lifecycle = PTDebugLifecycleSnapshot(state: .running,
                                             generation: generation,
                                             activeCapabilities: capabilityLeases.activeCapabilities,
                                             ownerCount: capabilityLeases.ownerCount)
        lastCapabilityError = nil
        publishLifecycleEvent()
        return result
    }

    @discardableResult
    public func release(_ lease: PTDebugCapabilityLease) -> Bool {
        guard let issued = leasesByKey[lease.key] else {
            lastCapabilityError = .leaseNotFound
            return false
        }
        guard issued.id == lease.id else {
            lastCapabilityError = .staleLease
            return false
        }
        return releaseKey(lease.key)
    }

    @discardableResult
    private func releaseKey(_ key: PTDebugCapabilityLeaseKey) -> Bool {
        guard capabilityLeases.contains(key) else { return false }
        if capabilityLeases.release(key) == .deactivate {
            stopCollectors(for: key.capability)
        }
        leasesByKey.removeValue(forKey: key)
        generation &+= 1
        lifecycle = PTDebugLifecycleSnapshot(state: capabilityLeases.count == 0 ? .stopped : .running,
                                             generation: generation,
                                             activeCapabilities: capabilityLeases.activeCapabilities,
                                             ownerCount: capabilityLeases.ownerCount)
        publishLifecycleEvent()
        return true
    }

    private func rollback(_ keys: [PTDebugCapabilityLeaseKey]) {
        for key in keys.reversed() {
            if capabilityLeases.release(key) == .deactivate {
                stopCollectors(for: key.capability)
            }
            leasesByKey.removeValue(forKey: key)
        }
    }

    private func startCollectors(for capability: PTDebugCapability) -> Bool {
        let identifiers = Self.collectorIdentifiers(for: capability).map(Self.hookIdentifier)
        guard !identifiers.isEmpty else { return !capability.isCollectorBacked }
        return PTDebugHookRegistry.shared.installTransaction(identifiers)
    }

    private func stopCollectors(for capability: PTDebugCapability) {
        Self.collectorIdentifiers(for: capability).reversed().map(Self.hookIdentifier).forEach {
            PTDebugHookRegistry.shared.uninstall(identifier: $0)
        }
    }

    private func publishLifecycleEvent() {
        PTDebugEventCenter.shared.publish(
            PTDebugEvent(name: "debug.lifecycle",
                         source: "PTDebugManager",
                         payload: [
                            "state": lifecycle.state.rawValue,
                            "generation": String(lifecycle.generation),
                            "owners": String(lifecycle.ownerCount),
                            "capabilities": lifecycle.activeCapabilities.map(\.rawValue).sorted().joined(separator: ",")
                         ])
        )
    }

    private static func collectorIdentifiers(for capability: PTDebugCapability) -> [String] {
        switch capability {
        case .console: return ["console"]
        case .lifecycle: return ["lifecycle"]
        case .network: return ["network"]
        case .crash: return ["crash"]
        case .leak: return ["leak"]
        case .mockLocation: return ["mock-location"]
        case .inspector: return ["inspector"]
        case .performance, .fileInventory, .defaultsInventory, .trackingEyes, .studio:
            return []
        }
    }

    private static func hookIdentifier(for collectorIdentifier: String) -> String {
        "collector.\(collectorIdentifier)"
    }

    private func registerCollectorHook(_ collector: PTDebugCollector) -> Bool {
        let hookIdentifier = Self.hookIdentifier(for: collector.identifier)
        return PTDebugHookRegistry.shared.registerTransactional(
            identifier: hookIdentifier,
            owner: "collector.\(collector.identifier)",
            install: { [weak collector] in
                guard let collector else {
                    throw PTDebugCollectorError.failedToStart("collector deallocated")
                }
                collector.start()
                guard collector.isRunning else {
                    throw PTDebugCollectorError.failedToStart(collector.identifier)
                }
            },
            uninstall: { [weak collector] in
                collector?.stop()
            }
        )
    }

    private func sessionID(for owner: String, sceneID: String?) -> UUID {
        let key = "\(owner)|\(sceneID ?? "")"
        if let existing = sessionIDs[key] { return existing }
        let created = UUID()
        sessionIDs[key] = created
        return created
    }

    private static func capability(forCollectorIdentifier identifier: String) -> PTDebugCapability? {
        switch identifier {
        case "console": return .console
        case "lifecycle": return .lifecycle
        case "network": return .network
        case "crash": return .crash
        case "leak": return .leak
        case "mock-location": return .mockLocation
        case "inspector": return .inspector
        default: return nil
        }
    }
}

// English: Keep the old plugin manager as a source-compatible facade over the new foundation manager.
// Español: Mantén el antiguo administrador de plugins como fachada compatible sobre el nuevo administrador de foundation.
// 中文：保留旧插件管理器作为新 Foundation Manager 的源码兼容门面。
@MainActor
final class PTDebugPluginManager {
    static let shared = PTDebugPluginManager()

    private init() {}

    var plugins: [PTDebugPlugin] {
        PTDebugManager.shared.menuPlugins
    }

    func clearAll() {
        PTDebugManager.shared.clearPlugins()
    }

    func register(_ plugin: PTDebugPlugin) {
        PTDebugManager.shared.register(plugin: plugin)
    }

    func groupedPlugins() -> [String: [PTDebugPlugin]] {
        Dictionary(grouping: plugins.filter(\.isEnabled), by: \.group)
    }
}

// English: The window coordinator keeps diagnostic windows scene-scoped and avoids stealing the business key window.
// Español: El coordinador mantiene las ventanas de diagnóstico por escena y evita robar la ventana clave de negocio.
// 中文：窗口协调器按场景管理诊断窗口，避免抢占业务窗口的 key window 状态。
@MainActor
public final class PTDebugWindowCoordinator {
    public static let shared = PTDebugWindowCoordinator()

    private init() {}

    public func hideAuxiliaryWindows(in scene: UIWindowScene? = nil) {
        let targetScene = scene ?? PTSceneContext.activeWindow()?.windowScene
        guard let targetScene else { return }
        PTSceneContext.windows(in: targetScene)
            .compactMap { $0 as? PTConsoleWindow }
            .forEach { $0.isHidden = true }
    }

    public func restoreAuxiliaryWindows(in scene: UIWindowScene? = nil) {
        let targetScene = scene ?? PTSceneContext.activeWindow()?.windowScene
        guard let targetScene else { return }
        PTSceneContext.windows(in: targetScene)
            .compactMap { $0 as? PTConsoleWindow }
            .forEach { window in
                guard window.rootViewController != nil else { return }
                window.windowLevel = PTOverlayZOrder.windowLevel(for: .debug)
                window.isHidden = false
            }
    }

    public func bringConsoleContentToFront(in scene: UIWindowScene? = nil) {
        let targetScene = scene ?? PTSceneContext.activeWindow()?.windowScene
        guard let targetScene else { return }
        LocalConsole.knownConsoles
            .filter { console in
                return console.consoleOverlayWindow?.windowScene === targetScene
            }
            .forEach { console in
            guard console.isVisiable,
                  let window = console.consoleOverlayWindow else { return }
            if let maskView = console.maskView {
                window.bringSubviewToFront(maskView)
            }
            if let terminal = console.terminal {
                window.bringSubviewToFront(terminal)
            }
        }
    }
}

// English: This adapter is the only Debug-to-Core bridge; Core remains usable when the Debug product is absent.
// Español: Este adaptador es el único puente de Debug hacia Core; Core sigue funcionando sin el producto Debug.
// 中文：该适配器是 Debug 到 Core 的唯一桥接点；未安装 Debug 产品时 Core 仍可独立使用。
@MainActor
public enum PTDebugRuntimeAdapter {
    private static var isInstalled = false
    private static var lifecycleGeneration: UInt64 = 0
    private static let hookIdentifier = "runtime-adapter"

    public static func install() {
        if !PTDebugHookRegistry.shared.contains(hookIdentifier) {
            PTDebugHookRegistry.shared.register(identifier: hookIdentifier,
                                                owner: "PTDebugRuntimeAdapter",
                                                install: { installNow() },
                                                uninstall: { uninstallNow() })
        }
        PTDebugHookRegistry.shared.install(identifier: hookIdentifier)
    }

    public static func uninstall() {
        PTDebugHookRegistry.shared.uninstall(identifier: hookIdentifier)
    }

    private static func installNow() {
        guard !isInstalled else { return }
        isInstalled = true
        lifecycleGeneration &+= 1
        let installedGeneration = lifecycleGeneration

        PTUIKitRuntimeHooks.makeApplicationWindow = { scene in
            switch UIApplication.shared.inferredEnvironment_PT {
            case .appStore, .testFlight:
                return nil
            default:
                let window = TouchInspectorWindow(windowScene: scene)
                window.showTouches = PTDebugPreferences.shared.isTouchOverlayEnabled
                window.showHitTesting = PTDebugPreferences.shared.isHitTestingEnabled
                return window
            }
        }
        PTUIKitRuntimeHooks.consoleVisibilityHandler = { visible in
            LocalConsole.shared.isVisiable = visible
        }
        PTUIKitRuntimeHooks.restoreConsoleState = {
            LocalConsole.shared.isVisiable = PTDebugPreferences.shared.isConsoleEnabled
        }
        PTUIKitRuntimeHooks.settingsBundleHandler = {
            PTDebugFunction.registerDefaultsFromSettingsBundle()
        }
        PTUIKitRuntimeHooks.webImageOptionsProvider = { _, _ in
            PTDevFunction.webImageLoadOptions()
        }
        PTUIKitRuntimeHooks.interceptPush = { viewController, completion in
            let console = LocalConsole.shared
            guard console.isVisiable,
                  let presenter = PTUtils.getCurrentVC(),
                  presenter.presentedViewController == nil else {
                return false
            }
            let navigationController = PTBaseNavControl(rootViewController: viewController)
            navigationController.modalPresentationStyle = .formSheet
            presenter.present(navigationController, animated: true) {
                completion?()
                PTDebugWindowCoordinator.shared.bringConsoleContentToFront()
            }
            return true
        }
        PTUIKitRuntimeHooks.shouldTrackViewBorders = {
            LocalConsole.shared.debugBordersEnabled
        }
        PTUIKitRuntimeHooks.shouldPreserveContextMenuOrder = { menu in
            menu.title == .debug || menu.title == .userDefaults
        }
        PTUIKitRuntimeHooks.presentationWillBegin = {
            PTDebugWindowCoordinator.shared.hideAuxiliaryWindows()
        }
        PTUIKitRuntimeHooks.presentationDidComplete = {
            PTMainActorBridge.after(0.35) {
                guard isInstalled, lifecycleGeneration == installedGeneration else { return }
                PTDebugWindowCoordinator.shared.restoreAuxiliaryWindows()
                PTDebugWindowCoordinator.shared.bringConsoleContentToFront()
            }
        }
        PTUIKitRuntimeHooks.controllerTransitionDidComplete = {
            PTDebugWindowCoordinator.shared.bringConsoleContentToFront()
        }
        // English: Forward the existing lifecycle swizzle as immutable text snapshots for optional consumers.
        // Español: Reenvía el swizzle de ciclo de vida existente como snapshots de texto inmutables para consumidores opcionales.
        // 中文：把现有生命周期 swizzle 转发为不可变文本快照，供可选消费者使用。
        PTUIKitRuntimeHooks.controllerLifecycleHandler = { phase, controller in
            PTDebugEventCenter.shared.publish(
                PTDebugEvent(name: "lifecycle.\(phase)",
                             source: "uiviewcontroller",
                             payload: ["controller": controller])
            )
        }
    }

    private static func uninstallNow() {
        lifecycleGeneration &+= 1
        PTUIKitRuntimeHooks.makeApplicationWindow = nil
        PTUIKitRuntimeHooks.consoleVisibilityHandler = nil
        PTUIKitRuntimeHooks.restoreConsoleState = nil
        PTUIKitRuntimeHooks.settingsBundleHandler = nil
        PTUIKitRuntimeHooks.webImageOptionsProvider = nil
        PTUIKitRuntimeHooks.interceptPush = nil
        PTUIKitRuntimeHooks.shouldTrackViewBorders = nil
        PTUIKitRuntimeHooks.shouldPreserveContextMenuOrder = nil
        PTUIKitRuntimeHooks.presentationWillBegin = nil
        PTUIKitRuntimeHooks.presentationDidComplete = nil
        PTUIKitRuntimeHooks.controllerTransitionDidComplete = nil
        PTUIKitRuntimeHooks.controllerLifecycleHandler = nil
        isInstalled = false
    }
}

// English: The console collector owns stdout and stderr capture only; it does not know about the console UI.
// Español: El collector de consola solo posee la captura de stdout y stderr; no conoce la UI de la consola.
// 中文：控制台 Collector 只负责 stdout 和 stderr 捕获，不依赖控制台 UI。
@MainActor
final class PTConsoleCollector: PTDebugCollector {
    let identifier = "console"
    private(set) var isRunning = false

    func start() {
        guard !isRunning else { return }
        isRunning = true
        StdoutCapture.startCapturing()
        StderrCapture.startCapturing()
        StderrCapture.syncData()
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        StdoutCapture.stopCapturing()
        StderrCapture.stopCapturing()
    }
}

// English: The network collector owns protocol interception and publishes immutable status snapshots.
// Español: El collector de red posee la interceptación de protocolos y publica instantáneas de estado inmutables.
// 中文：网络 Collector 负责协议拦截，并发布不可变的网络状态快照。
@MainActor
final class PTNetworkCollector: PTDebugCollector {
    let identifier = "network"
    private(set) var isRunning = false
    private var statusTask: Task<Void, Never>?
    private var lifecycleGeneration: UInt64 = 0

    func start() {
        guard !isRunning else { return }
        isRunning = true
        lifecycleGeneration &+= 1
        let startedGeneration = lifecycleGeneration
        PTNetworkHelper.shared.enable()
        statusTask = Task { @MainActor [weak self] in
            for await status in PTNetWorkStatus.shared.statusStream {
                guard !Task.isCancelled,
                      let self,
                      self.isRunning,
                      self.lifecycleGeneration == startedGeneration else { return }
                let value = NetworkStatus.valueName(type: status)
                PTDebugEventCenter.shared.publish(
                    PTDebugEvent(name: "network.status",
                                 source: self.identifier,
                                 payload: ["value": value])
                )
            }
        }
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        lifecycleGeneration &+= 1
        statusTask?.cancel()
        statusTask = nil
        PTNetworkHelper.shared.disable()
    }
}

// English: Lifecycle and interaction hooks are installed once through the shared swizzle registry.
// Español: Los hooks de ciclo de vida e interacción se instalan una vez mediante el registro de swizzles compartido.
// 中文：生命周期和交互钩子通过共享 swizzle 注册表只安装一次。
@MainActor
final class PTLifecycleCollector: PTDebugCollector {
    let identifier = "lifecycle"
    private(set) var isRunning = false

    func start() {
        guard !isRunning else { return }
        isRunning = true
        PTLaunchTimeTracker.measureAppStartUpTime()
        UIViewController.lvcdSwizzleLifecycleMethods()
        UIView.swizzleMethods()
        UIWindow.db_swizzleMethods()
    }

    func stop() {
        isRunning = false
    }
}

// English: Inspector startup is isolated so LocalConsole stays responsible only for displaying console content.
// Español: El inicio de Inspector está aislado para que LocalConsole solo gestione el contenido de consola.
// 中文：Inspector 启动被独立隔离，让 LocalConsole 只负责展示控制台内容。
@MainActor
final class PTInspectorCollector: PTDebugCollector {
    let identifier = "inspector"
    private(set) var isRunning = false

    func start() {
        guard !isRunning else { return }
        isRunning = true
        Inspector.start()
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        Inspector.stop()
    }
}

// English: Crash handlers are intentionally registered once because the underlying signal hooks cannot be undone safely.
// Español: Los handlers de crash se registran una sola vez porque los hooks de señales subyacentes no se pueden deshacer con seguridad.
// 中文：崩溃处理器只注册一次，因为底层信号钩子无法安全撤销。
@MainActor
final class PTCrashCollector: PTDebugCollector {
    let identifier = "crash"
    private(set) var isRunning = false
    private var didRegister = false

    func start() {
        guard !isRunning else { return }
        if !didRegister {
            PTCrashManager.register()
            didRegister = true
        }
        isRunning = true
    }

    func stop() {
        isRunning = false
    }
}

// English: Leak detection is connected through a weak handler and publishes only text snapshots to the event center.
// Español: La detección de fugas usa un handler débil y solo publica instantáneas de texto al centro de eventos.
// 中文：泄漏检测通过弱引用回调连接，并只向事件中心发布文本快照。
@MainActor
final class PTLeakCollector: PTDebugCollector {
    let identifier = "leak"
    private(set) var isRunning = false
    var handler: (@MainActor @Sendable (PTPerformanceLeak) -> Void)?

    func start() {
        guard !isRunning else { return }
        isRunning = true
        PTPerformanceLeakDetector.setup()
        PTPerformanceLeakDetector.delay = 1
        PTPerformanceLeakDetector.callback = { [weak self] leak in
            self?.handler?(leak)
            PTDebugEventCenter.shared.publish(
                PTDebugEvent(name: "leak.detected",
                             source: self?.identifier ?? "leak",
                             payload: ["message": leak.message])
            )
        }
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        PTPerformanceLeakDetector.callback = nil
        PTPerformanceLeakDetector.teardown()
    }
}

// English: Mock-location swizzling is an irreversible compatibility hook and is enabled only when the preference is on.
// Español: El swizzle de ubicación simulada es irreversible y solo se habilita cuando la preferencia está activa.
// 中文：模拟定位 swizzle 属于不可逆兼容钩子，仅在偏好开关开启时启用。
@MainActor
final class PTMockLocationCollector: PTDebugCollector {
    let identifier = "mock-location"
    private(set) var isRunning = false

    func start() {
        guard PTDebugPreferences.shared.isMockLocationEnabled, !isRunning else { return }
        isRunning = true
        CLLocationManager.swizzleMethods()
    }

    func stop() {
        isRunning = false
    }
}
