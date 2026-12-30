//
//  LocalConsole.swift
//  Diou
//
//  Created by jax on 2021/8/8.
//  Copyright © 2021 DO. All rights reserved.
//

import UIKit
#if SWIFT_PACKAGE
import PToolsDebugInspectorUI
import PToolsDebugConsoleUI
import PToolsDebugCore
import ptools
import PooToolsShare
import PToolsDebugRuntime
#endif
#if SWIFT_PACKAGE
import PToolsDevice
#endif
import CoreFoundation
#if canImport(PToolsUIFoundation)
import PToolsUIFoundation
#endif
#if SWIFT_PACKAGE
import PToolsSymbols
#endif
import SnapKit
import CoreLocation
#if canImport(PToolsLogging)
import PToolsLogging
#endif
#if canImport(PToolsOverlay)
import PToolsOverlay
#endif
#if canImport(InAppViewDebugger)
import InAppViewDebugger
#endif
#if canImport(FLEX)
import FLEX
#endif

public let LocalConsoleFontMin:CGFloat = 4
public let LocalConsoleFontMax:CGFloat = 20
public let SystemLogViewTag = 999999
public let systemLog_base_width:CGFloat = 240
public let systemLog_base_height:CGFloat = 148
public let borderLine:CGFloat = 5
public let diameter:CGFloat = 28

extension String {
    static let shareText = "Share Text..."
    static let copyText = "Copy Text"
    static let resizeConsole = "Resize Console"
    static let clearConsole = "Clear Console"
    static let userDefaults = "UserDefaults"
    static let Performance = "Performance"
    static let instruments = "Instruments"
    static let hideColorCheck = "Hide Color check"
    static let showColorCheck = "Show Color check"
    static let hideRulerCheck = "Hide Ruler check"
    static let showRulerCheck = "Show Ruler check"
    static let appDocument = "App Document"
    static let flex = "Flex"
    static let inApp = "InApp"
    static let devMaskClose = "Dev Mask close"
    static let devMaskOpen = "Dev Mask open"
    static let devMaskBubbleClose = "Dev Mask Bubble close"
    static let devMaskBubbleOpen = "Dev Mask Bubble open"
    static let hideViewFrames = "Hide View Frames"
    static let showViewFrames = "Show View Frames"
    static let systemReport = "System Report"
    static let displayReport = "Display Report"
    static let terminateApp = "Terminate App"
    static let respring = "Respring"
    static let debug = "Debug"
    static let debugController = "Debug Input Controller"
    static let crashLog = "Crash log"
    static let network = "Network"
    static let mockLocation = "MockLocation"
    static let log = "Log"
}

@MainActor
extension UIImage {
    static func resizeImage()-> UIImage {
        return UIImage(.arrow.upBackwardAndArrowDownForward).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    }
    static let shareImage = UIImage(.square.andArrowUp).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    static let copyImage = UIImage(.doc.onDocFill).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    static func clearImage()-> UIImage {
        return UIImage(.delete.backward).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    }
    static func userDefaultsImage()-> UIImage {
        return UIImage(.doc.badgeGearshape).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    }
    static func colorImage()-> UIImage {
        return UIImage(.paintpalette).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    }
    static func rulerImage()-> UIImage {
        return UIImage(.ruler).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    }
    static let docImage = UIImage(.doc).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    static let dev3thPartyImage = UIImage(.plus.magnifyingglass).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    static func maskImage()-> UIImage {
        return UIImage(.theatermasks).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    }
    static let maskBubbleImage = (UIImage.pt_symbol(.bubbleRight) ?? UIImage()).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    static func viewFrameImage()-> UIImage {
        return UIImage(.square.insetFilled).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    }
    static func cpuImage()-> UIImage {
        return UIImage(.cpu).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    }
    static func displayImage()-> UIImage {
        let result: String

        let hasHomeButton = !UIScreen.hasRoundedCorners

        if UIDevice.current.userInterfaceIdiom == .pad {
            if hasHomeButton {
                result = "ipad.homebutton"
            } else {
                result = "ipad"
            }
        } else if UIDevice.current.userInterfaceIdiom == .phone {
            if hasHomeButton {
                result = "iphone.homebutton"
            } else {
                result = "iphone"
            }
        } else {
            result = "rectangle"
        }
        let deviceSymbol: String = result

        return (UIImage(systemName: deviceSymbol) ?? UIImage()).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    }
    static let debugControllerImage = UIImage(.pencil).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    static let terminateAppImage = UIImage(.xmark).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    static func respringImage()-> UIImage {
        return UIImage(.arrowtriangleBackward).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    }
    static let debugImage = UIImage(.ant).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    static let performanceImage = UIImage(.eyeglasses).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    static let crashLogImage = UIImage(.exclamationmark.triangleFill).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    static let networkImage = UIImage(.globe).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    static let mockLocationImage = UIImage(.location.circleFill).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    static let logFile = UIImage(.textformat.abc).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    static let InspectorImage = UIImage(.stethoscope).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    
    static func LoadedLibImage()-> UIImage {
        return UIImage(.cross.vial).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    }
}


// English: Reuse the shared logging level when the logging target is available.
// Español: Reutiliza el nivel de logging compartido cuando el target de logging está disponible.
// 中文：日志 target 可用时复用统一日志等级。
#if canImport(PToolsLogging) || POOTOOLS_LOGGING
private extension PTLogLevel {
    var color: UIColor {
        switch self {
        case .trace, .debug, .info, .notice:
            return .white
        case .warning:
            return .systemYellow
        case .error, .fault:
            return .systemRed
        }
    }
}
#else
// English: Keep a tiny display-only level for the direct Example target, which does not compile PToolsLogging sources.
// Español: Conserva un nivel mínimo solo para mostrar logs en el target Example directo, que no compila las fuentes de PToolsLogging.
// 中文：为未编译 PToolsLogging 源码的 Example 直接 target 保留仅用于展示的最小日志等级。
public enum PTLogLevel: CaseIterable, Hashable {
    case info
    case warning
    case error

    var color: UIColor {
        switch self {
        case .info:
            return .white
        case .warning:
            return .systemYellow
        case .error:
            return .systemRed
        }
    }
}
#endif

public final class PTLogBuffer {
    public struct LogItem {
        let text: String
        let level: PTLogLevel
        let category: String
    }

    private var logs: [LogItem] = []
    private let maxCount: Int
    private let maxBytes: Int
    private var byteCount = 0
    private var nextSequence: UInt64 = 0

    struct Entry {
        let sequence: UInt64
        let item: LogItem
    }

    struct PendingEntries {
        let entries: [Entry]
        let latestSequence: UInt64
    }
    
    init(maxCount: Int = 1000, maxBytes: Int = 4 * 1024 * 1024) {
        self.maxCount = max(1, maxCount)
        self.maxBytes = max(1, maxBytes)
    }
    
    func append(_ text: String, level: PTLogLevel = .info, category: String = "") {
        let safeText: String
        if text.utf8.count > maxBytes {
            let suffix = text.suffix(maxBytes)
            safeText = "[truncated] " + String(suffix)
        } else {
            safeText = text
        }
        let item = LogItem(text: safeText, level: level, category: category)
        logs.append(item)
        byteCount += safeText.utf8.count
        nextSequence &+= 1
        while logs.count > maxCount || byteCount > maxBytes {
            guard let removed = logs.first else { break }
            logs.removeFirst()
            byteCount = max(0, byteCount - removed.text.utf8.count)
        }
    }

#if canImport(PToolsLogging) || POOTOOLS_LOGGING
    func append(_ record: PTLogRecord) {
        append("[\(record.category.rawValue)] \(record.message)",
               level: record.level,
               category: record.category.rawValue)
    }
#endif
    
    func clear() {
        logs.removeAll()
        byteCount = 0
    }
    
    var latestSequence: UInt64 {
        nextSequence
    }

    func pending(after sequence: UInt64) -> PendingEntries {
        guard !logs.isEmpty else {
            return PendingEntries(entries: [], latestSequence: nextSequence)
        }

        let count = logs.count
        let countAsUInt64 = UInt64(count)
        let firstSequence = nextSequence >= countAsUInt64
            ? nextSequence - countAsUInt64 + 1
            : 1

        // English: Clamp the cursor before converting to Int so stale or wrapped values cannot trap.
        // Español: Limita el cursor antes de convertirlo a Int para que los valores obsoletos o desbordados no provoquen un trap.
        // 中文：在转换为 Int 前限制游标，避免过期或溢出的序号触发崩溃。
        let startIndex: Int
        if sequence < firstSequence {
            startIndex = 0
        } else {
            let consumedCount = sequence - firstSequence
            startIndex = consumedCount >= countAsUInt64
                ? count
                : Int(consumedCount + 1)
        }

        let entries = logs.dropFirst(startIndex).enumerated().map { offset, item in
            Entry(sequence: firstSequence &+ UInt64(startIndex + offset), item: item)
        }
        return PendingEntries(entries: entries, latestSequence: nextSequence)
    }

    func matches(_ item: LogItem,
                 categories: Set<String>,
                 levels: Set<PTLogLevel>,
                 keyword: String) -> Bool {
        guard levels.contains(item.level) else { return false }
        if !categories.isEmpty, !categories.contains(item.category) { return false }
        let normalizedKeyword = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedKeyword.isEmpty else { return true }
        return item.text.localizedCaseInsensitiveContains(normalizedKeyword)
    }
}

@objc public enum LocalConsoleActionType : Int {
    case CopyLog
    case ShareLog
    case RestoreUserDefult
    case AppUpdate
    case Debug
    case DebugSetting
    case NoActionCallBack
}

public typealias PTLocalConsoleBlock = (_ actionType:LocalConsoleActionType,_ debug:Bool,_ logUrl:URL) -> Void

@MainActor
@objcMembers
public class LocalConsole: NSObject {
    public static let shared = LocalConsole()

    private final class SceneConsoleBox {
        weak var console: LocalConsole?

        init(console: LocalConsole) {
            self.console = console
        }
    }

    private static var consolesBySceneID: [String: SceneConsoleBox] = [:]
    private weak var preferredWindowScene: UIWindowScene?

    // English: Expose live console instances to the Debug coordinator without leaking the scene registry.
    // Español: Expone las instancias de consola activas al coordinador de Debug sin filtrar el registro de escenas.
    // 中文：向 Debug 协调器提供当前控制台实例，同时不暴露场景注册表的实现细节。
    static var knownConsoles: [LocalConsole] {
        var consoles: [LocalConsole] = [shared]
        for console in consolesBySceneID.values.compactMap(\.console) {
            if !consoles.contains(where: { $0 === console }) {
                consoles.append(console)
            }
        }
        return consoles
    }

    // English: Create an isolated console instance for a scene while keeping LocalConsole.shared as the compatibility facade.
    // Español: Crea una consola aislada para una escena y conserva LocalConsole.shared como fachada compatible.
    // 中文：为指定场景创建独立控制台，同时保留 LocalConsole.shared 作为兼容入口。
    public static func console(for scene: UIWindowScene) -> LocalConsole {
        let sceneID = scene.session.persistentIdentifier
        if let console = consolesBySceneID[sceneID]?.console {
            return console
        }

        let console = LocalConsole(preferredWindowScene: scene)
        consolesBySceneID[sceneID] = SceneConsoleBox(console: console)
        return console
    }

    // English: Tear down the console owned by a disconnected scene and remove its subscriptions.
    // Español: Desmonta la consola de una escena desconectada y elimina sus suscripciones.
    // 中文：场景断开时拆除该场景控制台，并移除它注册的订阅。
    static func removeConsole(for scene: UIWindowScene) {
        let console = consolesBySceneID.removeValue(forKey: scene.session.persistentIdentifier)?.console
        console?.cleanSystemLogView()
    }

    /// 注册一个调试插件。插件会按分组和优先级显示在控制台菜单中。
    public func registerDebugPlugin(_ plugin: PTDebugPlugin) {
        PTDebugPluginManager.shared.register(plugin)
    }

    /// 清理所有外部调试插件。
    public func clearDebugPlugins() {
        PTDebugPluginManager.shared.clearAll()
    }
            
    // English: Keep a monotonic sequence so trimming old logs does not invalidate the UI cursor.
    // Español: Mantén una secuencia monótona para que recortar logs antiguos no invalide el cursor de la UI.
    // 中文：使用单调序号，避免缓冲区裁剪旧日志后 UI 游标失效。
    private var lastFlushedSequence: UInt64 = 0
    
    private let logBuffer = PTLogBuffer(maxCount: 50000)
    private let lifecycleBag = PTLifecycleBag()
    private var pendingUpdate = false
    private let throttleInterval: UInt64 = 50_000_000
    private var pendingUpdateTask: Task<Void, Never>?
    private var isMonitoring = false
    private var didInstallBorderHook = false
    private let monitoringOwnerIdentifier = "LocalConsole." + UUID().uuidString
    private var debugEventObserverToken: UUID?
    private var keyboardObserverTokens: [NSObjectProtocol] = []
    private var dynamicLogs: [String: String] = [:]
    private var dynamicRange: NSRange?

    // English: Resolve display diagnostics from the console's scene instead of the process-wide main screen.
    // Español: Resuelve los diagnósticos de pantalla desde la escena de la consola y no desde la pantalla principal global.
    // 中文：从控制台所属场景解析显示器诊断信息，避免依赖进程级主屏幕。
    private var diagnosticScreen: UIScreen? {
        preferredWindowScene?.screen ?? AppWindows?.windowScene?.screen
    }
#if canImport(PToolsLogging) || POOTOOLS_LOGGING
    private var memoryLogDestination: PTMemoryLogDestination?
    private var memoryLogTask: Task<Void, Never>?
    private var memoryLogGeneration = UUID()
    private var memoryLogCursor: UInt64 = 0
#endif

    // English: These filters are applied to the bounded buffer before any text reaches the console view.
    // Español: Estos filtros se aplican al buffer acotado antes de que el texto llegue a la vista de consola.
    // 中文：日志文本进入控制台视图前，先在有界缓冲区内应用这些过滤条件。
    public var logCategoryFilter: Set<String> = [] {
        didSet { reloadLogFilters() }
    }
    public var logLevelFilter: Set<PTLogLevel> = Set(PTLogLevel.allCases) {
        didSet { reloadLogFilters() }
    }
    public var logKeywordFilter: String = "" {
        didSet { reloadLogFilters() }
    }

    public var closeAllOutsideFunction:PTActionTask?
    public var leakCallback: (@MainActor @Sendable (PTPerformanceLeak) -> Void)? {
        didSet {
            PTDebugManager.shared.setLeakHandler(leakCallback)
        }
    }
    public var networkStatus = ""

    public var menu: UIMenuElement? = nil {
        didSet {
            Task { @MainActor in
                terminal?.menuButton.menu = makeMenu()
            }
        }
    }

    @MainActor public var isVisiable:Bool = false {
        didSet {
            guard oldValue != isVisiable else { return }
            if UIApplication.shared.inferredEnvironment_PT == .appStore {
                isVisiable = false
                return
            }
            PTDebugPreferences.shared.isConsoleEnabled = isVisiable
            if isVisiable {
                installLogSink()
                createSystemLogView()
#if canImport(PToolsLogging) || POOTOOLS_LOGGING
                refreshMemoryLogSnapshot()
#endif
                guard let terminal else { return }
                terminal.transform = .init(scaleX: 0.9, y: 0.9)
                UIViewPropertyAnimator(duration: 0.5, dampingRatio: 0.6) {
                    terminal.transform = .init(scaleX: 1, y: 1)
                }.startAnimation()
                UIViewPropertyAnimator(duration: 0.4, dampingRatio: 1) {
                    terminal.alpha = 1
                }.startAnimation()
                
                let animation = CABasicAnimation(keyPath: "shadowOpacity")
                animation.fromValue = 0
                animation.toValue = 0.5
                animation.duration = 0.6
                terminal.layer.add(animation, forKey: animation.keyPath)
                terminal.layer.shadowOpacity = 0.5
                if PTDebugPreferences.shared.isMaskEnabled {
                    maskOpenFunction()
                }
                
                commitTextChanges(requestMenuUpdate: true)
                watcherInit()
            } else {
                guard let terminal else {
                    cleanSystemLogView()
                    return
                }
                stopMonitoringIfNeeded()
                let animator = UIViewPropertyAnimator(duration: 0.3, dampingRatio: 1) {
                    terminal.transform = .init(scaleX: 0.9, y: 0.9)
                    terminal.alpha = 0
                }
                animator.addCompletion { [weak self] _ in
                    self?.cleanSystemLogView()
                }
                animator.startAnimation()
            }
        }
    }
    
    public func setAttFontSize(@PTClampedPropertyWrapper(range:LocalConsoleFontMin...LocalConsoleFontMax) fontSizes:CGFloat) {
        PTDebugPreferences.shared.consoleFontSize = fontSizes
        terminal?.fontSize = fontSizes
    }
    
    public func setAttFontColor(color:UIColor) {
        terminal?.fontColor = color
    }
    
    public var terminal:PTTerminal?
    public var maskView:PTDevMaskView?

    // English: Keep the active console window with this console instance so helpers do not cross scene boundaries.
    // Español: Mantén la ventana de consola activa en esta instancia para que los helpers no crucen límites de escena.
    // 中文：由当前控制台实例持有活动窗口，避免辅助功能跨越场景边界。
    var consoleOverlayWindow: PTConsoleWindow?

    @MainActor fileprivate let userdefaultShares = PTUserDefaultKeysAndValues.shares
    public var showAllUserDefaultsKeys = false {
        didSet {
            Task { @MainActor in
                userdefaultShares.showAllUserDefaultsKeys = showAllUserDefaultsKeys
            }
        }
    }
    
    func commitTextChanges(requestMenuUpdate menuUpdateRequested: Bool) {
        if menuUpdateRequested {
            // Update the context menu to show the clipboard/clear actions.
            Task { @MainActor in
                terminal?.menuButton.menu = makeMenu()
            }
        }
    }
    
    var debugBordersEnabled = false {
        didSet {
            PTDebugRuntimeAdapter.install()
            if !didInstallBorderHook {
                Swizzle(UIView.self, owner: "debug.console-border") {
                    #selector(UIView.layoutSubviews) <-> #selector(UIView.swizzled_layoutSubviews)
                }
                didInstallBorderHook = true
            }
            
            guard debugBordersEnabled else {
                GLOBAL_BORDER_TRACKERS.forEach {
                    $0.deactivate()
                }
                GLOBAL_BORDER_TRACKERS = []
                return
            }
            
            func subviewsRecursive(in _view: UIView) -> [UIView] {
                _view.subviews + _view.subviews.flatMap {
                    subviewsRecursive(in: $0)
                }
            }
            
            var allViews: [UIView] = []
            
            for window in UIApplication.shared.currentWindows ?? [] {
                allViews.append(contentsOf: subviewsRecursive(in: window))
            }
            allViews.forEach {
                let tracker = BorderManager(view: $0)
                GLOBAL_BORDER_TRACKERS.append(tracker)
                tracker.activate()
            }
        }
    }

    // English: Create a console owned by an optional scene; shared remains the 5.x compatibility facade.
    // Español: Crea una consola propiedad de una escena opcional; shared conserva la fachada compatible de 5.x.
    // 中文：创建由指定场景持有的控制台，shared 继续作为 5.x 兼容门面。
    public init(preferredWindowScene: UIWindowScene? = nil) {
        self.preferredWindowScene = preferredWindowScene
        super.init()
        // Keep UIWindow ownership in the leaf while this Debug controller
        // continues owning its scene-specific log sinks and subscriptions.
        PTConsoleWindow.onSceneDisconnect = { scene in
            LocalConsole.removeConsole(for: scene)
        }
        PTDebugRuntimeAdapter.install()
        installLogSink()

        let shouldRestoreVisibility = UIApplication.shared.inferredEnvironment_PT != .appStore
            && PTDebugPreferences.shared.isConsoleEnabled
        if shouldRestoreVisibility {
            // English: Restore persisted visibility only after singleton initialization has returned.
            // Español: Restaura la visibilidad guardada solo después de que termine la inicialización del singleton.
            // 中文：只有在单例初始化完成返回后，才恢复持久化的可见状态。
            PTMainActorBridge.perform { [weak self] in
                guard let self, !self.isVisiable else { return }
                self.isVisiable = true
            }
        }
    }

    // English: Deliver Core log events to this console only while its UI is visible.
    // Español: Entrega eventos de log de Core a esta consola solo mientras su UI está visible.
    // 中文：仅在当前控制台可见时，把 Core 日志事件投递到该控制台。
    private func installLogSink() {
        removeLogSink()
#if canImport(PToolsLogging) || POOTOOLS_LOGGING
        let destination = PTLogger.memoryDestination() ?? PTLogger.installMemoryDestination()
        memoryLogDestination = destination
        let generation = memoryLogGeneration
        memoryLogTask = Task { @MainActor [weak self, destination, generation] in
            let stream = await destination.subscribe()
            for await record in stream {
                guard !Task.isCancelled else { return }
                guard let self,
                      self.memoryLogGeneration == generation,
                      self.isVisiable else { continue }
                if self.memoryLogCursor > 0,
                   record.sequence > self.memoryLogCursor,
                   record.sequence > (self.memoryLogCursor &+ 1) {
                    let snapshot = await destination.snapshot()
                    guard self.memoryLogGeneration == generation, self.isVisiable else { return }
                    self.appendMemoryLogSnapshot(snapshot)
                }
                guard record.sequence > self.memoryLogCursor else { continue }
                self.memoryLogCursor = record.sequence
                self.print(record)
            }
        }
        if let memoryLogTask {
            lifecycleBag.store(memoryLogTask)
        }
#endif
        debugEventObserverToken = PTDebugEventCenter.shared.addObserver { [weak self] event in
            guard event.name == "network.status",
                  let value = event.payload["value"] else { return }
            self?.networkStatus = value
        }
    }

    // English: Remove console subscriptions before tearing down its scene-owned view hierarchy.
    // Español: Elimina las suscripciones de la consola antes de desmontar su jerarquía de vistas de escena.
    // 中文：在拆除控制台场景视图层级前，先移除控制台自己的订阅。
    private func removeLogSink() {
#if canImport(PToolsLogging) || POOTOOLS_LOGGING
        memoryLogGeneration = UUID()
        memoryLogTask?.cancel()
        memoryLogTask = nil
#endif
        if let debugEventObserverToken {
            PTDebugEventCenter.shared.removeObserver(debugEventObserverToken)
            self.debugEventObserverToken = nil
        }
    }
    
    @MainActor private func watcherInit() {
        guard !isMonitoring else { return }
        isMonitoring = true
        PTDebugRuntimeAdapter.install()
        PTNetworkHelper.shared.setPreferredHostWindow(consoleOverlayWindow)
        PTDebugManager.shared.setLeakHandler(leakCallback)
        PTDebugManager.shared.startSession(
            owner: monitoringOwnerIdentifier,
            capabilities: [.console],
            sceneID: consoleOverlayWindow?.windowScene?.session.persistentIdentifier,
            automatic: false
        )
    }

    @MainActor private func stopMonitoringIfNeeded() {
        guard isMonitoring else { return }
        isMonitoring = false
        pendingUpdateTask?.cancel()
        pendingUpdateTask = nil
        pendingUpdate = false
        PTDebugManager.shared.stopSession(owner: monitoringOwnerIdentifier)
    }

    @MainActor private func removeKeyboardObservers() {
        keyboardObserverTokens.forEach(NotificationCenter.default.removeObserver)
        keyboardObserverTokens.removeAll()
    }
    
    @MainActor public func cleanSystemLogView() {
        let hadConsoleUI = terminal != nil || consoleOverlayWindow != nil || maskView != nil
        lifecycleBag.invalidate()
        removeLogSink()
        stopMonitoringIfNeeded()
        removeKeyboardObservers()
        dynamicReportTimer = nil
        if terminal != nil {
            ResizeController.shared.detachFromConsole()
        }
        terminal?.removeFromSuperview()
        terminal = nil
        consoleOverlayWindow?.isHidden = true
        consoleOverlayWindow?.rootViewController = nil
        consoleOverlayWindow = nil
        if hadConsoleUI {
            closeAllFunction()
        }
    }
            
    var temporaryKeyboardHeightValueTracker: CGFloat?
    // MARK: Handle keyboard show/hide.
    private var keyboardHeight: CGFloat? = nil {
        didSet {
            Task { @MainActor in
                temporaryKeyboardHeightValueTracker = oldValue
                
                if possibleEndpoints.count > 2, terminal?.center != possibleEndpoints[0] && terminal?.center != possibleEndpoints[1] {
                    let nearestTargetPosition = nearestTargetTo(terminal?.center ?? .zero, possibleTargets: possibleEndpoints.suffix(2))
                    
                    UIViewPropertyAnimator(duration: 0.55, dampingRatio: 1) {
                        self.terminal?.center = nearestTargetPosition
                    }.startAnimation()
                }
                
                temporaryKeyboardHeightValueTracker = keyboardHeight
            }
        }
    }
    
    @objc func keyboardWillShow(_ notification: Notification) {
        let keyboardFrame = (notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue
        keyboardWillShow(frame: keyboardFrame)
    }

    private func keyboardWillShow(frame: CGRect?) {
        guard let frame else { return }
        keyboardHeight = frame.height
    }
    
    @objc func keyboardWillHide() {
        keyboardHeight = nil
    }

    @MainActor var possibleEndpoints: [CGPoint] {
        // English: Resolve geometry from this console's scene so split-screen windows do not use another scene's bounds.
        // Español: Resuelve la geometría desde la escena de esta consola para que Split View no use los límites de otra escena.
        // 中文：从当前控制台所属场景读取几何信息，避免分屏时误用其他场景的尺寸。
        guard let scene = preferredWindowScene
                ?? consoleOverlayWindow?.windowScene
                ?? PTSceneContext.activeWindow()?.windowScene,
              let appWindow = scene.windows.first(where: { $0.isKeyWindow }) ?? scene.windows.first else {
            return []
        }

        let screenSize = scene.coordinateSpace.bounds.size
        let isPhone = UIDevice.current.userInterfaceIdiom == .phone
        let safeInsets = consoleOverlayWindow?.safeAreaInsets ?? appWindow.safeAreaInsets
        let hasNotch = safeInsets.top > 20 || safeInsets.bottom > 0
        let orientation = scene.interfaceOrientation
        let isPortrait = orientation.isPortrait

        let isLandscape = isPhone && orientation.isLandscape
        let isLeftNotch = isLandscape && hasNotch && orientation == .landscapeLeft
        let isRightNotch = isLandscape && hasNotch && orientation == .landscapeRight

        let topOffset: CGFloat = 12 + (hasNotch && isPortrait ? -10 : 0)
        let bottomOffset: CGFloat = (keyboardHeight ?? safeInsets.bottom) + 12 + (isLandscape ? 10 : 0)
        let leftOffset: CGFloat = (isLandscape ? 4 : 12) + (isRightNotch ? -16 : 0)
        let rightOffset: CGFloat = (isLandscape ? 4 : 12) + (isLeftNotch ? 16 : 0)

        let leftX = consoleSize.width / 2 + safeInsets.left + leftOffset
        let rightX = screenSize.width - consoleSize.width / 2 - safeInsets.right - rightOffset
        let topY = consoleSize.height / 2 + safeInsets.top + topOffset
        let bottomY = screenSize.height - consoleSize.height / 2 - bottomOffset

        let isLeftEdge = terminal?.frame.minX ?? 0 <= 0
        let isRightEdge = terminal?.frame.maxX ?? 0 >= screenSize.width
        let terminalCenterY = terminal?.center.y ?? 0
        let keyboardAwareScreenHeight = screenSize.height - (temporaryKeyboardHeightValueTracker ?? 0)
        let isTopHalf = terminalCenterY < keyboardAwareScreenHeight / 2
        let yOffset = isTopHalf ? topY : bottomY

        var endpoints: [CGPoint] = []

        if consoleSize.width < screenSize.width - 112 {
            // 四角點
            let topLeft = CGPoint(x: leftX, y: topY)
            let topRight = CGPoint(x: rightX, y: topY)
            let bottomLeft = CGPoint(x: leftX, y: bottomY)
            let bottomRight = CGPoint(x: rightX, y: bottomY)
            
            if isLeftEdge {
                endpoints = [topLeft, bottomLeft]
                if !isLeftNotch {
                    endpoints.append(CGPoint(x: -consoleSize.width / 2 + 28, y: yOffset))
                }
            } else if isRightEdge {
                endpoints = [topRight, bottomRight]
                if !isRightNotch {
                    endpoints.append(CGPoint(x: screenSize.width + consoleSize.width / 2 - 28, y: yOffset))
                }
            } else {
                endpoints = [topLeft, topRight, bottomLeft, bottomRight]
            }
        } else {
            // 垂直中線
            let centerTop = CGPoint(x: screenSize.width / 2, y: topY)
            let centerBottom = CGPoint(x: screenSize.width / 2, y: bottomY)
            endpoints = [centerTop, centerBottom]

            if isLeftEdge {
                endpoints.append(CGPoint(x: -consoleSize.width / 2 + 28, y: yOffset))
            } else if isRightEdge {
                endpoints.append(CGPoint(x: screenSize.width + consoleSize.width / 2 - 28, y: yOffset))
            }
        }

        return endpoints
    }
    
    let defaultConsoleSize = CGSize(width: systemLog_base_width, height: systemLog_base_height)

    /// The fixed size of the console view.
    lazy var consoleSize = defaultConsoleSize {
        didSet {
            terminal?.frame.size = consoleSize
                                    
            PTDebugPreferences.shared.consoleWidth = consoleSize.width
            PTDebugPreferences.shared.consoleHeight = consoleSize.height
        }
    }

    func snapToCachedEndpoint() {
        Task { @MainActor in
            guard let terminal, let firstEndpoint = possibleEndpoints.first else { return }
            let cachedConsolePosition = CGPoint(
                x: PTDebugPreferences.shared.consoleX ?? firstEndpoint.x,
                y: PTDebugPreferences.shared.consoleY ?? firstEndpoint.y
            )

            terminal.center = cachedConsolePosition // 先更新位置，再根据当前窗口计算吸附点。
            terminal.center = nearestTargetTo(cachedConsolePosition, possibleTargets: possibleEndpoints)
        }
    }
    
    lazy var consoleWindow:PTBaseViewController = {
        let control = PTBaseViewController(hideBaseNavBar: true)
        control.view.backgroundColor = .clear
        control.view.isUserInteractionEnabled = true
        return control
    }()

    lazy var scenesDebug:PTAlertDebugView = {
        let view = PTAlertDebugView(frame: CGRect(x: 40, y: 100, width: 280, height: 250))
        return view
    }()
    
    @MainActor public func createSystemLogView() {

        guard terminal == nil else { return }

        guard let scene = preferredWindowScene
            ?? PTSceneContext.windowScene(for: consoleWindow)
            ?? PTSceneContext.activeWindow()?.windowScene else {
            PTNSLogConsole("❌ 没有找到可用的控制台窗口场景")
            return
        }
        let window = PTConsoleWindow.window(for: scene)
        window.rootViewController = consoleWindow
        window.isHidden = false
        consoleOverlayWindow = window
        window.layoutIfNeeded()
        let localTopInset = max(0, consoleWindow.view.safeAreaInsets.top)
        let terminal = PTTerminal(inView: consoleWindow.view ,
                                  frame: CGRect(x: 0,
                                                y: localTopInset,
                                                width: PTDebugPreferences.shared.consoleWidth ?? consoleSize.width,
                                                height: PTDebugPreferences.shared.consoleHeight ?? consoleSize.height)
        )
        terminal.tag = SystemLogViewTag

        consoleWindow.view.addSubviews([terminal,scenesDebug])

        SwizzleTool.swizzleContextMenuReverseOrder()

        self.terminal = terminal

        snapToCachedEndpoint()

        setupTerminalActions()
        
        removeKeyboardObservers()
        keyboardObserverTokens = [
            NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { [weak self] _ in
                PTGCDManager.shared.runOnMain {
                    self?.keyboardWillHide()
                }
            },
            NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillShowNotification, object: nil, queue: .main) { [weak self] notification in
                let keyboardFrame = (notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue
                PTMainActorBridge.perform { [weak self] in
                    self?.keyboardWillShow(frame: keyboardFrame)
                }
            }
        ]
        keyboardObserverTokens.forEach { lifecycleBag.store(observer: $0) }
        flushUI()
    }
    
    private func setupTerminalActions() {

        terminal?.dragEnd = { [weak self] in
            guard let console = self else { return }
            Task { @MainActor [weak console] in
                guard let console, let terminal = console.terminal else { return }
                let endpoints = console.possibleEndpoints
                guard !endpoints.isEmpty else { return }
                // After the PiP is thrown, determine the best corner and re-target it there.
                let decelerationRate = UIScrollView.DecelerationRate.normal.rawValue
                // English: This callback does not expose drag velocity, so use zero initial velocity.
                // Español: Este callback no expone la velocidad de arrastre, por lo que usa velocidad inicial cero.
                // 中文：该回调没有提供拖拽速度，因此使用零初速度进行吸附。
                let initialVelocity = CGPoint.zero
                let projectedPosition = CGPoint(
                    x: terminal.center.x + project(initialVelocity: initialVelocity.x, decelerationRate: decelerationRate),
                    y: terminal.center.y + project(initialVelocity: initialVelocity.y, decelerationRate: decelerationRate)
                )
                let nearestTargetPosition = nearestTargetTo(projectedPosition, possibleTargets: Array(endpoints))
                let relativeInitialVelocity = CGVector(
                    dx: relativeVelocity(forVelocity: initialVelocity.x, from: terminal.center.x, to: nearestTargetPosition.x),
                    dy: relativeVelocity(forVelocity: initialVelocity.y, from: terminal.center.y, to: nearestTargetPosition.y)
                )
                
                let timingParameters = UISpringTimingParameters(damping: 0.85, response: 0.45, initialVelocity: relativeInitialVelocity)
                let positionAnimator = UIViewPropertyAnimator(duration: 0, timingParameters: timingParameters)
                positionAnimator.addAnimations {
                    terminal.center = nearestTargetPosition
                }
                positionAnimator.startAnimation()
                PTDebugPreferences.shared.consoleX = nearestTargetPosition.x
                PTDebugPreferences.shared.consoleY = nearestTargetPosition.y
            }
        }

        Task { @MainActor in
            terminal?.menuButton.showsMenuAsPrimaryAction = true
            terminal?.menuButton.menu = makeMenu()
        }
    }
    
    var hasShortened = false
    
    public var isCharacterLimitDisabled = false
    public var isCharacterLimitWarningDisabled = false

    public func print(_ items: Any, level: PTLogLevel = .info) {
        logBuffer.append("\(items)", level: level)
        scheduleUIUpdate()
    }

#if canImport(PToolsLogging) || POOTOOLS_LOGGING
    private func print(_ record: PTLogRecord) {
        logBuffer.append(record)
        scheduleUIUpdate()
    }

    // English: Reload the retained memory snapshot when the console becomes visible again.
    // Español: Recarga el snapshot retenido en memoria cuando la consola vuelve a ser visible.
    // 中文：控制台重新显示时，重新加载内存日志目标中保留的快照。
    private func refreshMemoryLogSnapshot() {
        guard let destination = memoryLogDestination else { return }
        let generation = memoryLogGeneration
        Task { @MainActor [weak self, destination, generation] in
            let records = await destination.snapshot()
            guard let self,
                  self.memoryLogGeneration == generation,
                  self.isVisiable else { return }
            self.appendMemoryLogSnapshot(records)
            self.scheduleUIUpdate()
        }
    }

    private func appendMemoryLogSnapshot(_ records: [PTLogRecord]) {
        for record in records where record.sequence > memoryLogCursor {
            memoryLogCursor = record.sequence
            logBuffer.append(record)
        }
        scheduleUIUpdate()
    }
#endif

    // English: Rebuild only the rendered text; the shared memory destination and business log records remain untouched.
    // Español: Reconstruye solo el texto renderizado; el destino compartido y los registros de negocio permanecen intactos.
    // 中文：只重建当前显示文本，不修改共享内存日志目标和业务日志记录。
    private func reloadLogFilters() {
        guard terminal != nil else { return }
        pendingUpdateTask?.cancel()
        pendingUpdateTask = nil
        pendingUpdate = false
        terminal?.systemText?.text = ""
        lastFlushedSequence = 0
        scheduleUIUpdate()
    }
    
    func scheduleUIUpdate() {
        guard !pendingUpdate else { return }
        pendingUpdate = true

        pendingUpdateTask = Task { @MainActor [weak self] in
            guard let self else { return }
            try? await Task.sleep(nanoseconds: self.throttleInterval)
            guard !Task.isCancelled else { return }
            self.pendingUpdate = false
            self.pendingUpdateTask = nil
            self.flushUI()
        }
    }
    
    @MainActor
    private func flushUI() {
        guard let terminal else { return }
        
        let pending = logBuffer.pending(after: lastFlushedSequence)
        guard !pending.entries.isEmpty else { return }

        let sourceBatch = Array(pending.entries.prefix(200))
        let batch = sourceBatch.filter {
            logBuffer.matches($0.item,
                              categories: logCategoryFilter,
                              levels: logLevelFilter,
                              keyword: logKeywordFilter)
        }
        terminal.appendLogs(batch.map(\.item))
        lastFlushedSequence = sourceBatch.last?.sequence ?? lastFlushedSequence

        if sourceBatch.count < pending.entries.count {
            scheduleUIUpdate()
        }
    }
    
    var dynamicReportTimer: Timer? {
        willSet {
            timerInvalidationCounter = 0
            dynamicReportTimer?.invalidate()
        }
    }
    
    var timerInvalidationCounter = 0
}

extension LocalConsole : UIContextMenuInteractionDelegate {
    public func contextMenuInteraction(_ interaction: UIContextMenuInteraction, configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
        UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [self] _ in
            makeMenu() // 返回你之前创建的菜单
        }
    }
}

extension LocalConsole:UITextFieldDelegate {}

//MARK: Menu
extension LocalConsole {
    @MainActor
    func makeMenu() -> UIMenu {
        var menuContent: [UIMenuElement] = []
        
        // 性能优化：直接读取 isEmpty 属性，避免全量文本加载到内存
        let isTerminalEmpty = terminal?.systemText?.pt_isEmpty ?? true

        // 1. 构建顶部基础操作区 (分享、调整大小)
        menuContent.append(contentsOf: buildTopMenuElements(isTerminalEmpty: isTerminalEmpty))

        // 2. 构建核心的 Debug 开发者菜单
        menuContent.append(buildDebugMenu())

        // 3. 注入外部可能传入的自定义菜单
        if let customMenu = menu {
            menuContent.append(customMenu)
        }

        // 4. 构建底部的清理操作 (仅在控制台有文本时显示)
        if !isTerminalEmpty {
            menuContent.append(UIMenu(title: "", options: .displayInline, children: [buildClearAction()]))
        }

        return UIMenu(title: "", children: menuContent)
    }
    
    private var debugSceneIdentifier: String? {
        consoleOverlayWindow?.windowScene?.session.persistentIdentifier
            ?? preferredWindowScene?.session.persistentIdentifier
    }

    @discardableResult
    private func acquireLocalDebugCapability(_ capability: PTDebugCapability,
                                             access: PTDebugAccessLevel = .localView) -> Bool {
        guard PTDebugManager.shared.isAllowed(access, capability: capability) else { return false }
        return PTDebugManager.shared.acquire(capability: capability,
                                             owner: monitoringOwnerIdentifier,
                                             sceneID: debugSceneIdentifier,
                                             access: access)
    }

    private func debugActionAttributes(_ capability: PTDebugCapability,
                                       access: PTDebugAccessLevel = .localView) -> UIMenuElement.Attributes {
        PTDebugManager.shared.isAllowed(access, capability: capability) ? [] : .disabled
    }

    func rulerAction() {
        guard acquireLocalDebugCapability(.console, access: .localWrite) else { return }
        Task { @MainActor in
            if PTViewRulerPlugin.share.showed {
                PTViewRulerPlugin.share.hide()
            } else if let scene = consoleOverlayWindow?.windowScene
                        ?? PTSceneContext.activeWindow()?.windowScene {
                PTViewRulerPlugin.share.show(in: scene)
            }
        }
    }
    
    func colorAction() {
        guard acquireLocalDebugCapability(.console, access: .localWrite) else { return }
        Task { @MainActor in
            if PTColorPickPlugin.share.showed {
                PTColorPickPlugin.share.close()
            } else if let scene = consoleOverlayWindow?.windowScene
                        ?? PTSceneContext.activeWindow()?.windowScene {
                PTColorPickPlugin.share.show(in: scene)
            }
        }
    }
        
    func resizeAction() {
        guard acquireLocalDebugCapability(.console, access: .localWrite) else { return }
        PTGCDManager.shared.delayOnMain(time: 0.1) {
            ResizeController.shared.isActive.toggle()
            ResizeController.shared.platterView.reveal()
        }
    }
    
    func shareAction() {
        guard acquireLocalDebugCapability(.console, access: .share) else { return }
        Task { @MainActor in
            guard let text = terminal?.systemText?.pt_fullText, !text.isEmpty else { return }
            PTDebugShareManager.generateFileAndShare(text: PTDebugShareManager.redactedText(text),
                                                     fileName: "debug-console")
        }
    }
    
    /// Clear text in the console view.
    public func clear() {
        guard acquireLocalDebugCapability(.console, access: .localWrite) else { return }
        terminal?.systemText?.text = ""
        logBuffer.clear()
        lastFlushedSequence = logBuffer.latestSequence
        pendingUpdateTask?.cancel()
        pendingUpdateTask = nil
        pendingUpdate = false
    }

#if canImport(PToolsLogging) || POOTOOLS_LOGGING
    /// Explicitly clears the process-wide shared destination.  The regular
    /// console clear action intentionally clears only this Scene projection.
    public func clearSharedMemoryLogs() {
        guard acquireLocalDebugCapability(.console, access: .localWrite) else { return }
        guard let memoryLogDestination else { return }
        Task { await memoryLogDestination.clear() }
        memoryLogCursor = PTLogger.latestSequence
    }
#endif
    
    func loadedLibs() {
        guard acquireLocalDebugCapability(.fileInventory) else { return }
        let vc = PTLoadedLibsViewController()
        consoleSheetPresent(vc: vc)
    }
    
    func logFileOpen() {
        guard acquireLocalDebugCapability(.console) else { return }
        let vc = PTLogConsoleViewController()
        consoleSheetPresent(vc: vc)
    }
    
    func mockLocationOpen() {
        guard acquireLocalDebugCapability(.mockLocation) else { return }
        let vc = PTDebugLocationViewController()
        consoleSheetPresent(vc: vc)
    }
    
    func networkWatcherOpen() {
        guard acquireLocalDebugCapability(.network) else { return }
        let vc = PTNetworkWatcherViewController()
        consoleSheetPresent(vc: vc)
    }
    
    func performanceControlOpen() {
        guard acquireLocalDebugCapability(.performance) else { return }
        let vc = PTDebugPerformanceViewController()
        consoleSheetPresent(vc: vc)
    }

    // English: Open the dashboard only for an explicitly started recorder session.
    // Español: Abre el dashboard solo para una sesión del recorder iniciada explícitamente.
    // 中文：仅为已通过显式 API 启动的录制会话打开仪表盘，避免控制台隐式开启采样。
    @MainActor
    func instrumentDashboardOpen() {
        guard acquireLocalDebugCapability(.performance) else { return }
        guard let session = PTInstrumentRecorder.shared.session else { return }
        let vc = PTInstrumentDashboardViewController(session: session)
        consoleSheetPresent(vc: vc)
    }
    
    func crashLogControlOpen() {
        guard acquireLocalDebugCapability(.crash) else { return }
        let vc = PTCrashLogViewController()
        consoleSheetPresent(vc: vc)
    }
    
    func consoleSheetPresent(vc: PTBaseViewController) {
        let nav = PTBaseNavControl(rootViewController: vc)
        nav.modalPresentationStyle = .fullScreen
        let options = PTSheetOptions()
        UIViewController.currentPresentToSheet(vc: nav,sizes: [.fullscreen],options: options)
    }
    
    func maskOpenFunction() {
        guard acquireLocalDebugCapability(.console, access: .localWrite) else { return }
        if maskView != nil {
            PTDebugPreferences.shared.isMaskEnabled = false
            maskView?.removeFromSuperview()
            maskView = nil
        } else {
            Task { @MainActor in
                PTDebugPreferences.shared.isMaskEnabled = true
                
                let maskConfig = PTDevMaskConfig()
                maskView = PTDevMaskView(config: maskConfig)
                guard let window = AppWindows, let maskView else { return }
                maskView.frame = window.bounds
                window.addSubview(maskView)
            }
        }
    }
    
    func maskOpenBubbleFunction() {
        guard acquireLocalDebugCapability(.console, access: .localWrite) else { return }
        PTDebugPreferences.shared.isTouchBubbleEnabled.toggle()
        maskView?.showTouch = PTDebugPreferences.shared.isTouchBubbleEnabled
    }

    @MainActor func closeAllFunction() {
        guard acquireLocalDebugCapability(.console, access: .localWrite) else { return }
        debugBordersEnabled = false
        PTViewRulerPlugin.share.hide()
        PTColorPickPlugin.share.close()
        PTDebugPerformanceToolKit.shared.floatingShow = false
        PTDebugPerformanceToolKit.shared.performanceClose()
        if terminal != nil {
            ResizeController.shared.isActive = false
        }
        PTDebugPreferences.shared.isMaskEnabled = false
        maskView?.removeFromSuperview()
        maskView = nil
//        PTAlertDebugWindow.shared.dismiss()
        closeAllOutsideFunction?()
    }

    func debugControllerAction() {
        guard acquireLocalDebugCapability(.console) else { return }
        let vc = PTDebugViewController()
        self.consoleSheetPresent(vc: vc)
    }
    
    func copyTextAction() {
        guard acquireLocalDebugCapability(.console, access: .share) else { return }
        let text = (terminal?.systemText?.pt_fullText).map(PTDebugShareManager.redactedText)
        Task { @MainActor in
            text?.copyToPasteboard()
        }
    }
    
    func viewFramesAction() {
        guard acquireLocalDebugCapability(.inspector) else { return }
        debugBordersEnabled.toggle()
    }
    
    @MainActor func watchViewsAction() {
#if canImport(InAppViewDebugger)
        InAppViewDebugger.present()
#endif
    }
        
    @MainActor func flexAction() {
#if canImport(FLEX)
        if FLEXManager.shared.isHidden {
            FLEXManager.shared.showExplorer()
        } else {
            FLEXManager.shared.hideExplorer()
        }
#endif
    }
    
    func documentAction() {
        guard acquireLocalDebugCapability(.fileInventory, access: .localWrite) else { return }
        let vc = PTFileBrowserViewController()
        consoleSheetPresent(vc: vc)
    }    
}

///Menu Subs
extension LocalConsole {
    
    /// 1. 构建顶部的基础操作区
    @MainActor
    private func buildTopMenuElements(isTerminalEmpty: Bool) -> [UIMenuElement] {
        var elements: [UIMenuElement] = []
        
        // English: Use the console host's local bounds, not the process main display.
        // Español: Usa los límites locales del host de consola, no la pantalla principal del proceso.
        // 中文：根据控制台宿主的局部 bounds 判断方向，不读取进程主屏幕。
        let hostView = consoleWindow.viewIfLoaded
        let hostBounds = hostView?.bounds ?? consoleOverlayWindow?.bounds ?? .zero
        let isPhone = hostView?.traitCollection.userInterfaceIdiom == .phone
        let isLandscapePhone = isPhone && hostBounds.width > hostBounds.height
        
        let resize = UIAction(title: .resizeConsole, image: UIImage.resizeImage()) { [weak self] _ in self?.resizeAction() }
        if isLandscapePhone {
            resize.attributes = .disabled
            if #available(iOS 16, *) {
                resize.subtitle = "Portrait Orientation Only"
            }
        }
        
        if !isTerminalEmpty {
            let share: UIAction
            if #available(iOS 16, *) {
                share = UIAction(title: .shareText,
                                 image: UIImage.shareImage,
                                 attributes: debugActionAttributes(.console, access: .share)) { [weak self] _ in self?.shareAction() }
            } else {
                share = UIAction(title: .copyText,
                                 image: UIImage.copyImage,
                                 attributes: debugActionAttributes(.console, access: .share)) { [weak self] _ in self?.copyTextAction() }
            }
            // 合并显示分享和调整大小
            elements.append(UIMenu(title: "", options: .displayInline, children: [share, resize]))
        } else {
            // 为空时只显示调整大小
            elements.append(UIMenu(title: "", options: .displayInline, children: [resize]))
        }
        
        return elements
    }
    
    /// 2. 构建核心的开发者调试菜单 (包含所有子模块)
    @MainActor
    private func buildDebugMenu() -> UIMenu {
        var debugActions: [UIMenuElement] = []
        
        // 2.1 动态加载的特殊菜单
        debugActions.append(buildUserDefaultsMenu())
        debugActions.append(buildMaskMenu())
        
        // 2.2 常规工具操作集合
        var normalActions: [UIAction] = [
            UIAction(title: "Inspectors",
                     image: UIImage.InspectorImage,
                     attributes: debugActionAttributes(.inspector)) { [weak self] _ in
                guard let self else { return }
                guard PTDebugManager.shared.isAllowed(.localView, capability: .inspector),
                      PTDebugManager.shared.acquire(capability: .inspector,
                                                    owner: self.monitoringOwnerIdentifier,
                                                    sceneID: self.consoleOverlayWindow?.windowScene?.session.persistentIdentifier) else { return }
                Task { @MainActor in Inspector.present(animated: true) }
            },
            UIAction(title: .log,
                     image: UIImage.logFile,
                     attributes: debugActionAttributes(.console)) { [weak self] _ in self?.logFileOpen() },
            UIAction(title: .mockLocation,
                     image: UIImage.mockLocationImage,
                     attributes: debugActionAttributes(.mockLocation)) { [weak self] _ in self?.mockLocationOpen() },
            UIAction(title: .network,
                     image: UIImage.networkImage,
                     attributes: debugActionAttributes(.network)) { [weak self] _ in self?.networkWatcherOpen() },
            UIAction(title: .crashLog,
                     image: UIImage.crashLogImage,
                     attributes: debugActionAttributes(.crash)) { [weak self] _ in self?.crashLogControlOpen() },
            UIAction(title: .Performance,
                     image: UIImage.performanceImage,
                     attributes: debugActionAttributes(.performance)) { [weak self] _ in self?.performanceControlOpen() },
            // English: Keep the entry visible but disabled until an explicit recording session exists.
            // Español: Mantiene visible la entrada, pero desactivada hasta que exista una sesión explícita.
            // 中文：保留入口显示，但在没有显式录制会话时禁用。
            UIAction(title: .instruments,
                     image: UIImage.performanceImage,
                     attributes: PTInstrumentRecorder.shared.session == nil || !PTDebugManager.shared.isAllowed(.localView, capability: .performance) ? .disabled : []) { [weak self] _ in
                self?.instrumentDashboardOpen()
            },
            // English: Keep platform service diagnostics in one opt-in console entry.
            // Español: Mantiene los diagnósticos de servicios de plataforma en una sola entrada opcional.
            // 中文：将平台服务诊断统一放在一个可选的控制台入口中。
            UIAction(title: "Platform Diagnostics",
                     image: UIImage.performanceImage,
                     attributes: debugActionAttributes(.performance)) { [weak self] _ in
                guard let self, self.acquireLocalDebugCapability(.performance) else { return }
                let controller = PTPlatformDiagnosticsViewController()
                PTUtils.getCurrentVC()?.present(UINavigationController(rootViewController: controller), animated: true)
            },
            UIAction(title: "Debug Dashboard",
                     image: UIImage.performanceImage,
                     attributes: debugActionAttributes(.console)) { [weak self] _ in
                guard let self, self.acquireLocalDebugCapability(.console) else { return }
                let controller = PTDebugDashboardViewController()
                PTUtils.getCurrentVC()?.present(UINavigationController(rootViewController: controller), animated: true)
            },
            UIAction(title: PTColorPickPlugin.share.showed ? .hideColorCheck : .showColorCheck, image: UIImage.colorImage()) { [weak self] _ in self?.colorAction() },
            UIAction(title: PTViewRulerPlugin.share.showed ? .hideRulerCheck : .showRulerCheck, image: UIImage.rulerImage()) { [weak self] _ in self?.rulerAction() },
            UIAction(title: .appDocument,
                     image: UIImage.docImage,
                     attributes: debugActionAttributes(.fileInventory, access: .localWrite)) { [weak self] _ in self?.documentAction() },
            UIAction(title: debugBordersEnabled ? .showViewFrames : .hideViewFrames,
                     image: UIImage.viewFrameImage(),
                     attributes: debugActionAttributes(.inspector)) { [weak self] _ in
                guard let self = self else { return }
                self.viewFramesAction()
                self.terminal?.menuButton.menu = self.makeMenu() // 刷新菜单状态
            },
            UIAction(title: .systemReport,
                     image: UIImage.cpuImage(),
                     attributes: debugActionAttributes(.performance)) { [weak self] _ in self?.systemReport() },
            UIAction(title: .displayReport,
                     image: UIImage.displayImage(),
                     attributes: debugActionAttributes(.performance)) { [weak self] _ in self?.displayReport() },
            UIAction(title: "Loaded libs",
                     image: UIImage.LoadedLibImage(),
                     attributes: debugActionAttributes(.fileInventory)) { [weak self] _ in self?.loadedLibs() }
        ]
        
        #if canImport(FLEX)
        normalActions.append(UIAction(title: .flex, image: UIImage.dev3thPartyImage) { [weak self] _ in Task { @MainActor in self?.flexAction() } })
        #endif
        
        #if canImport(InAppViewDebugger)
        normalActions.append(UIAction(title: .inApp, image: UIImage.dev3thPartyImage) { [weak self] _ in Task { @MainActor in self?.watchViewsAction() } })
        #endif
        
        // 性能优化：使用系统底层的本地化对比，极速排序
        let sortedActions = normalActions.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        debugActions.append(contentsOf: sortedActions)

        if let pluginMenu = buildPluginMenu() {
            debugActions.append(pluginMenu)
        }
        
        // 2.3 需要用户确认的操作
        let destructActions = [
            UIAction(title: .debugController, image: UIImage.debugControllerImage, attributes: .destructive) { [weak self] _ in self?.debugControllerAction() }
        ]
        
        return UIMenu(title: .debug, image: UIImage.debugImage, children: [
            UIMenu(title: "", options: .displayInline, children: debugActions),
            UIMenu(title: "", options: .displayInline, children: destructActions)
        ])
    }

    /// 将外部插件统一转换为菜单，避免插件各自修改控制台菜单结构。
    @MainActor
    private func buildPluginMenu() -> UIMenu? {
        let groupedPlugins = PTDebugPluginManager.shared.groupedPlugins()
        let groupMenus = groupedPlugins.keys.sorted().compactMap { group -> UIMenu? in
            guard let plugins = groupedPlugins[group], !plugins.isEmpty else { return nil }
            let actions = plugins.sorted { lhs, rhs in
                if lhs.priority == rhs.priority {
                    return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
                }
                return lhs.priority < rhs.priority
            }.map(\.action)
            return UIMenu(title: group, options: .displayInline, children: actions)
        }
        guard !groupMenus.isEmpty else { return nil }
        return UIMenu(title: "Plugins", image: UIImage.dev3thPartyImage, children: groupMenus)
    }
    
    /// 3. 构建 UserDefaults 专属动态菜单
    @MainActor
    private func buildUserDefaultsMenu() -> UIMenu {
        let deferredList = UIDeferredMenuElement.uncached { [weak self] completion in
            guard let self = self else {
                completion([])
                return
            }

            guard self.acquireLocalDebugCapability(.defaultsInventory) else {
                completion([UIAction(title: "UserDefaults access denied", attributes: .disabled) { _ in }])
                return
            }
            
            var actions: [UIAction] = []
            let entries = self.userdefaultShares.entries()
            
            if entries.isEmpty {
                actions.append(UIAction(title: "No Entries", attributes: .disabled) { _ in })
            } else {
                entries.forEach { entry in
                    let action = UIAction(title: entry.key, image: nil) { [weak self] _ in
                        guard let self else { return }
                        var buttons = ["Copy Value"]
                        if entry.canDelete { buttons.append("Clear Value") }
                        if entry.canEdit { buttons.append("Edit value") }
                        UIAlertController.base_alertVC(
                            title: "Key\n" + entry.key,
                            msg: "\nValue\n" + entry.displayValue,
                            okBtns: buttons,
                            cancelBtn: "Cancel",
                            moreBtn: { _, title in
                                if title == "Copy Value" {
                                    guard self.acquireLocalDebugCapability(.defaultsInventory, access: .share) else { return }
                                    entry.displayValue.copyToPasteboard()
                                } else if title == "Clear Value" {
                                    guard self.acquireLocalDebugCapability(.defaultsInventory, access: .localWrite) else { return }
                                    _ = self.userdefaultShares.removeValue(for: entry)
                                } else if title == "Edit value",
                                          let editValue = entry.editValue {
                                    guard self.acquireLocalDebugCapability(.defaultsInventory, access: .localWrite) else { return }
                                    UIAlertController.base_textfield_alertVC(
                                        title: "Edit\n" + entry.key,
                                        okBtn: "⭕️",
                                        cancelBtn: "Cancel",
                                        placeHolders: [entry.key],
                                        textFieldTexts: [editValue],
                                        keyboardType: [.default],
                                        textFieldDelegate: self
                                    ) { result in
                                        if let newValue = result.values.first {
                                            _ = self.userdefaultShares.setValue(newValue, for: entry)
                                        }
                                    }
                                }
                            }
                        )
                    }
                    if #available(iOS 16, *) {
                        action.subtitle = entry.displayValue
                    }
                    actions.append(action)
                }
                
                actions.append(
                    UIAction(title: "Clear Defaults", image: UIImage(.trash), attributes: .destructive) { _ in
                        guard self.acquireLocalDebugCapability(.defaultsInventory, access: .localWrite) else { return }
                        entries.forEach { _ = self.userdefaultShares.removeValue(for: $0) }
                    }
                )
            }
            completion(actions)
        }
        
        return UIMenu(title: .userDefaults, image: UIImage.userDefaultsImage(), children: [deferredList])
    }
    
    /// 4. 构建 Mask 遮罩专属动态菜单
    @MainActor
    private func buildMaskMenu() -> UIMenu {
        let deferredMaskList = UIDeferredMenuElement.uncached { [weak self] completion in
            guard let self = self else {
                completion([])
                return
            }
            
            var actions: [UIAction] = []
            
            let maskOpen = UIAction(title: self.maskView != nil ? .devMaskClose : .devMaskOpen, image: UIImage.maskImage()) { [weak self] _ in
                self?.maskOpenFunction()
            }
            actions.append(maskOpen)

            if self.maskView != nil {
                let maskTouchBubble = UIAction(title: PTDebugPreferences.shared.isTouchBubbleEnabled ? .devMaskBubbleClose : .devMaskBubbleOpen, image: UIImage.maskBubbleImage) { [weak self] _ in
                    self?.maskOpenBubbleFunction()
                }
                actions.append(maskTouchBubble)
            }
            completion(actions)
        }
        
        return UIMenu(title: "Dev Mask", image: UIImage.maskImage(), children: [deferredMaskList])
    }
    
    /// 5. 构建底部清理操作
    @MainActor
    private func buildClearAction() -> UIAction {
        return UIAction(title: .clearConsole,
                        image: UIImage.clearImage(),
                        attributes: debugActionAttributes(.console, access: .localWrite).union(.destructive)) { [weak self] _ in
            self?.clear()
        }
    }
}

//MARK: System report
extension LocalConsole {
    func systemReport() {
        guard acquireLocalDebugCapability(.performance) else { return }
        dynamicReportTimer?.invalidate()
        dynamicReportTimer = nil
        printStaticSystemInfo()

        dynamicReportTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            PTMainActorBridge.perform { [weak self] in
                guard let self,
                      let terminal = self.terminal?.systemText,
                      !terminal.pt_fullText.stringIsEmpty() else {
                    self?.dynamicReportTimer?.invalidate()
                    return
                }
                self.updateDynamicSystemInfo()
            }
        }
        if let dynamicReportTimer {
            lifecycleBag.store(dynamicReportTimer)
        }
    }
    
    @MainActor private func updateDynamicSystemInfo() {
        dynamicLogs["ThermalState"] = "ThermalState: \(SystemReport.shared.thermalState)"
        dynamicLogs["SystemUptime"] = "SystemUptime: \(ProcessInfo.processInfo.systemUptime.formattedString ?? "")"
        dynamicLogs["LowPowerMode"] = "LowPowerMode: \(ProcessInfo.processInfo.isLowPowerModeEnabled)"

        refreshDynamicSection()
    }
    
    @MainActor
    private func refreshDynamicSection() {
        guard let textStorage = terminal?.systemText?.textStorage else { return }

        textStorage.beginEditing()
        
        // 增加安全校验，防止多线程插入导致的 Range 越界 Crash
        if let range = dynamicRange, range.location + range.length <= textStorage.length {
            textStorage.deleteCharacters(in: range)
        }

        let start = textStorage.length
        let combined = "\n--- System Monitor ---\n" + dynamicLogs.values.joined(separator: "\n") + "\n"
        
        let attr = NSAttributedString(string: combined, attributes: [
            .font: UIFont.systemFont(ofSize: PTDebugPreferences.shared.consoleFontSize, weight: .bold, design: .monospaced),
            .foregroundColor: UIColor.systemGreen // 动态数据给个绿色方便区分
        ])
        
        textStorage.append(attr)
        let end = textStorage.length
        
        dynamicRange = NSRange(location: start, length: end - start)
        
        textStorage.endEditing()
        // 动态刷新时不强制 scrollToBottom，以免打断用户翻看历史日志
    }
    
    private func printStaticSystemInfo() {
        let volumeAvailableCapacityForImportantUsageString = String(describing: PTDevice.volumeAvailableCapacityForImportantUsage)
        let volumeAvailableCapacityForOpportunisticUsageString = String(describing: PTDevice.volumeAvailableCapacityForOpportunisticUsage)
        let volumesString = String(describing: PTDevice.volumes)
        let batteryStateString = String(describing: PTDevice.current.batteryState)
        let batteryLevelString = String(describing: PTDevice.current.batteryLevel)
        let volumeTotalCapacityString = String(describing: PTDevice.volumeTotalCapacity)
        let volumeAvailableCapacityString = String(describing: PTDevice.volumeAvailableCapacity)

        let displayScreen = diagnosticScreen
        var hzString = ""
        hzString = "MaxFrameRate: \(displayScreen?.maximumFramesPerSecond ?? 0) Hz"

        let supportApplePencilString = UIDevice.pt.supportApplePencil.description
        let safeAreaInsets = AppWindows?.safeAreaInsets ?? .zero

        let systemText = """
                ModelName: \(SystemReport.shared.gestaltMarketingName)
                ModelIdentifier: \(SystemReport.shared.gestaltModelIdentifier)
                Architecture: \(SystemReport.shared.gestaltArchitecture)
                Firmware: \(SystemReport.shared.gestaltFirmwareVersion)
                KernelVersion: \(SystemReport.shared.kernel) \(SystemReport.shared.kernelVersion)
                SystemVersion: \(SystemReport.shared.versionString)
                OSCompileDate: \(SystemReport.shared.compileDate)
                Memory: \(UIDevice.pt.memoryTotal) GB
                ProcessorCores: \(Int(UIDevice.pt.processorCount))
                ThermalState: \(SystemReport.shared.thermalState)
                SystemUptime: \(UIDevice.pt.systemUptime)
                LowPowerMode: \(UIDevice.pt.lowPowerMode)
                IsSimulator: \(PTDevice.current.isSimulator ? "Yes" : "No")
                IsTouchIDCapable: \(PTDevice.current.isTouchIDCapable ? "Yes" : "No")
                IsFaceIDCapable: \(PTDevice.current.isFaceIDCapable ? "Yes" : "No")
                HasBiometricSensor:\(PTDevice.current.hasBiometricSensor ? "Yes" : "No")
                HasSensorHousing: \(PTDevice.current.hasSensorHousing ? "Yes" : "No")
                HasRoundedDisplayCorners: \(PTDevice.current.hasRoundedDisplayCorners ? "Yes" : "No")
                Has3dTouchSupport: \(PTDevice.current.has3dTouchSupport ? "Yes" : "No")
                SupportsWirelessCharging: \(PTDevice.current.supportsWirelessCharging ? "Yes" : "No")
                HasLidarSensor: \(PTDevice.current.hasLidarSensor ? "Yes" : "No")
                PPI: \(PTDevice.current.ppi ?? 0)
                ScreenSize: \(displayScreen?.bounds.size ?? .zero)
                ScreenSafeAreaInsets: \(safeAreaInsets)
                ScreenScale: \(displayScreen?.scale ?? 0)
                \(hzString)
                Brightness: \(String(format: "%.2f", UIDevice.pt.brightness))
                IsGuidedAccessSessionActive: \(PTDevice.current.isGuidedAccessSessionActive ? "Yes" : "No")
                BatteryState: \(batteryStateString)
                BatteryLevel: \(batteryLevelString)
                VolumeTotalCapacity: \(volumeTotalCapacityString)
                VolumeAvailableCapacity: \(volumeAvailableCapacityString)
                VolumeAvailableCapacityForImportantUsage: \(volumeAvailableCapacityForImportantUsageString)
                VolumeAvailableCapacityForOpportunisticUsage: \(volumeAvailableCapacityForOpportunisticUsageString)
                Volumes: \(volumesString)
                ApplePencilSupport: \(String(format: "%@", supportApplePencilString))
                HasCamera: \(PTDevice.current.hasCamera ? "Yes" : "No")
                HasNormalCamera: \(PTDevice.current.hasWideCamera ? "Yes" : "No")
                HasWideCamera: \(PTDevice.current.hasWideCamera ? "Yes" : "No")
                HasTelephotoCamera: \(PTDevice.current.hasTelephotoCamera ? "Yes" : "No")
                HasUltraWideCamera: \(PTDevice.current.hasUltraWideCamera ? "Yes" : "No")
                IsJailBroken: \(UIDevice.pt.isJailBroken ? "Yes" : "No")
                """

        print(systemText)
    }
    
    func displayReport() {
        guard acquireLocalDebugCapability(.performance) else { return }
        
        Task { @MainActor [self] in

            let safeAreaInsets = PTUtils.getCurrentVC()?.view.safeAreaInsets ?? .zero
            let displayScreen = self.diagnosticScreen
            
            print(
                  """
                  Screen Size:       \(displayScreen?.bounds.size ?? .zero)
                  Rounded Corners:   \(UIScreen.hasRoundedCorners ? "Yes" : "No")
                  Screen Scale:      \(displayScreen?.scale ?? 0)
                  Max Frame Rate:    \(displayScreen?.maximumFramesPerSecond ?? 0) Hz
                  Brightness:        \(String(format: "%.2f", displayScreen?.brightness ?? 0))
                  
                  Safe Area Insets:  top:    \(String(describing: safeAreaInsets.top))
                                     left:   \(String(describing: safeAreaInsets.left))
                                     bottom: \(String(describing: safeAreaInsets.bottom))
                                     right:  \(String(describing: safeAreaInsets.right))
                  """
            )
        }
    }
}

public class PTTerminal:PFloatingButton {
    public var systemText : PTInvertedTextView?
    public lazy var menuButton = ConsoleMenuButton()

    private lazy var textStorage: NSTextStorage? = {
        systemText?.textStorage
    }()
    
    public override init(inView superview: UIView?, frame: CGRect) {
        super.init(inView: superview, frame: frame)
        backgroundColor = .black
        draggable = true
        layer.shadowRadius = 16
        layer.shadowOpacity = 0.5
        layer.shadowOffset = CGSize(width: 0, height: 2)
        layer.cornerRadius = 22
        tag = SystemLogViewTag
        layer.cornerCurve = .continuous

        let borderView = UIView()
        borderView.layer.borderWidth = borderLine
        borderView.layer.borderColor = UIColor.randomColor.cgColor
        borderView.layer.cornerRadius = (layer.cornerRadius) + 1
        borderView.layer.cornerCurve = .continuous
        borderView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(borderView)
        borderView.snp.makeConstraints { (make) in
            make.left.right.top.bottom.equalToSuperview()
        }
        
        let textView = PTInvertedTextView()
        textView.isEditable = false
        textView.textContainerInset = UIEdgeInsets(top: 10, left: 8, bottom: 10, right: 8)
        textView.isSelectable = false
        textView.showsVerticalScrollIndicator = false
        textView.contentInsetAdjustmentBehavior = .never
        textView.backgroundColor = .clear
        systemText = textView
        addSubview(textView)
        textView.snp.makeConstraints { make in
            make.left.right.top.bottom.equalToSuperview().inset(borderLine * 4)
        }
        textView.layer.cornerRadius = layer.cornerRadius - 2
        textView.layer.cornerCurve = .continuous

        
        menuButton = ConsoleMenuButton()
        menuButton.backgroundColor = UIColor(white: 0.2, alpha: 0.95)
        menuButton.setImage(UIImage(.ellipsis).withConfiguration(UIImage.SymbolConfiguration(pointSize: 17)), for: .normal)
        menuButton.imageView?.contentMode = .scaleAspectFit
        menuButton.autoresizingMask = [.flexibleLeftMargin, .flexibleTopMargin]
        addSubview(menuButton)
        menuButton.snp.makeConstraints { make in
            make.width.equalTo(44)
            make.height.equalTo(40)
            make.right.bottom.equalToSuperview().inset(borderLine)
        }
        menuButton.viewCorner(radius: diameter / 2)
        
        menuButton.tintColor = UIColor(white: 1, alpha: 0.75)
    }
        
    public override func layoutIfNeeded() {
        super.layoutIfNeeded()
    }
    
    public override func layoutSubviews() {
        super.layoutSubviews()
        
        // 给系统一个明确的形状，杜绝离屏渲染！
        layer.shadowPath = UIBezierPath(
            roundedRect: bounds,
            cornerRadius: layer.cornerRadius
        ).cgPath
        
    }

    var fontColor: UIColor = UIColor(hexString: PTDebugPreferences.shared.consoleFontColorHex) ?? .white
    var fontSize: CGFloat = PTDebugPreferences.shared.consoleFontSize

    public func setAttributedText(_ string: String) {
        let att:PTRichText =  PTRichText("\(string)",.paragraph(.lineSpacing(5),.headIndent(7)),.font(.systemFont(ofSize: fontSize, weight: .semibold, design: .monospaced)),.foreground(fontColor))

        systemText?.attributedText = att.value
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private var currentAttributes: [NSAttributedString.Key: Any] {
        [
            .font: UIFont.systemFont(ofSize: fontSize, weight: .semibold, design: .monospaced),
            .foregroundColor: fontColor
        ]
    }
    
    public func appendLog(_ item: PTLogBuffer.LogItem) {
        appendLogs([item])
    }

    func appendLogs(_ items: [PTLogBuffer.LogItem]) {
        guard let textStorage = systemText?.textStorage, !items.isEmpty else { return }

        let shouldScroll = isNearBottom
        let combined = NSMutableAttributedString()
        for item in items {
            let text = item.text.hasSuffix("\n") ? item.text : item.text + "\n"
            var attributes = currentAttributes
            attributes[.foregroundColor] = item.level.color
            combined.append(NSAttributedString(string: text, attributes: attributes))
        }

        textStorage.beginEditing()
        textStorage.append(combined)

        let maxCharacterCount = 100_000
        if textStorage.length > maxCharacterCount {
            let overage = textStorage.length - maxCharacterCount
            let prefix = NSRange(location: 0, length: min(overage, textStorage.length))
            let newline = (textStorage.string as NSString).range(of: "\n", options: .backwards, range: prefix)
            let deleteLength = newline.location == NSNotFound ? overage : NSMaxRange(newline)
            textStorage.deleteCharacters(in: NSRange(location: 0, length: deleteLength))
        }

        textStorage.endEditing()
        if shouldScroll {
            scrollToBottom()
        }
    }

    private var isNearBottom: Bool {
        guard let textView = systemText else { return true }
        let visibleBottom = textView.contentOffset.y + textView.bounds.height
        return textView.contentSize.height - visibleBottom <= 32
    }
    
    private func scrollToBottom() {
        guard let textView = systemText else { return }
        
        let offsetY = textView.contentSize.height - textView.bounds.height
        if offsetY > 0 {
            textView.setContentOffset(CGPoint(x: 0, y: offsetY), animated: false)
        }
    }
}

extension String {
    func stringAfterFirstOccurenceOf(delimiter: String) -> String? {
       guard let upperIndex = (self.range(of: delimiter)?.upperBound) else { return nil }
       let trailingString: String = .init(self.suffix(from: upperIndex))
       return trailingString
    }
}

extension UIDevice {
    var hasNotch: Bool {
        return (AppWindows?.safeAreaInsets.bottom ?? 0) > 0
    }
}

extension UITextView {
    
    var pt_isEmpty: Bool {
        return self.textStorage.length == 0
    }
    
    var pt_fullText: String {
        return textStorage.string
    }
    
    var pt_isVisuallyEmpty: Bool {
        textStorage.string
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .isEmpty
    }
}
