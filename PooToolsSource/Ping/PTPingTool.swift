//
//  PTPingTool.swift
//  ZolaFly
//
//  Created by 邓杰豪 on 21/9/23.
//  Copyright © 2023 LYH. All rights reserved.
//

import Foundation
import UIKit

// English: Import the umbrella Core target explicitly for standalone SwiftPM builds.
// Español: Importa explícitamente el target Core para las compilaciones SwiftPM independientes.
// 中文：独立 SwiftPM 编译时，显式导入 Core 聚合 target。
#if SWIFT_PACKAGE
import ptools
#endif

public enum PTPingTimeInterval: Sendable {
    case second(_ interval: TimeInterval)       //秒
    case millisecond(_ interval: TimeInterval)  //毫秒
    case microsecond(_ interval: TimeInterval)  //微秒

    public var second: TimeInterval {
        switch self {
            case .second(let interval):
                return interval
            case .millisecond(let interval):
                return interval / 1000.0
            case .microsecond(let interval):
                return interval / 1000000.0
        }
    }
}

public struct PTPingResponse: Sendable {
    public var pingAddressIP = ""
    public var responseTime: PTPingTimeInterval = .second(0)
    public var responseBytes: Int = 0
}

// 1. 优化：将回调标记为 @Sendable，确保跨隔离域传递时的线程安全
public typealias PingComplete = @Sendable (PTPingResponse?, (any Error)?) -> Void

public enum NetworkActivityIndicatorStatus: Sendable {
    case auto       //自动显示
    case always     //一直显示
    case none       //不显示
}

public enum PTPingError: Error, Equatable, Sendable {
    case requestError   //发起失败
    case receiveError   //响应失败
    case timeout        //超时
    case notReady
    case resolvingFailed
    case unsupportedAddressFamily
    case sendFailed
    case stopped
}

// English: The state makes ping lifecycle and cancellation observable without exposing SimplePing internals.
// Español: El estado hace observable el ciclo de vida y la cancelación sin exponer los detalles de SimplePing.
// 中文：状态机让调用方可以观察 Ping 的生命周期和取消过程，同时隐藏 SimplePing 细节。
public enum PTPingState: Sendable, Equatable {
    case idle
    case resolving
    case ready
    case sending(sequence: UInt16)
    case waiting(sequence: UInt16)
    case success
    case failed
    case stopped
}

struct PTPingItem: Sendable {
    var sendUptime = ProcessInfo.processInfo.systemUptime
    var sequence: UInt16 = 0
}

// 2. 核心优化：使用 @MainActor 隔离整个工具类
// 这不仅符合该类重度依赖 RunLoop.main 和更新 UI Indicator 的现状，也彻底解决了状态竞争警告
@MainActor
open class PTPingTool: NSObject {
    open var timeout: PTPingTimeInterval = .millisecond(1000)  //自定义超时时间，默认1000毫秒，设置为0则一直等待
    open var debugLog = true                                   //是否开启日志输出
    open var stopWhenError = false                             //遇到错误停止ping
    open private(set) var isPing = false
    open var isRunning: Bool = false
    open private(set) var state: PTPingState = .idle
    open var showNetworkActivityIndicator: NetworkActivityIndicatorStatus = .none              //是否在状态栏显示
    
    open var hostName: String? {
        get {
            pinger.hostName
        }
        set {
            let oldPinger = pinger
            var host = newValue ?? "www.apple.com"
            if host.isEmpty {
                host = "www.apple.com"
            }
            pinger = SimplePing(hostName: host)
            pinger.delegate = self
            if isPing {
                start(pingType: oldPinger.addressStyle, interval: pingInterval, complete: complete)
            }
        }
    }

    private var pinger: SimplePing
    private var pingInterval: PTPingTimeInterval = .second(0)
    private var complete: PingComplete?
    private var lastSendItem: PTPingItem?
    private var lastReciveItem: PTPingItem?
    private var sendTimer: Timer?
    private var checkTimer: Timer?
    private var pingAddressIP = ""
    private var lifecycleGeneration: UInt64 = 0

    deinit {
        NotificationCenter.default.removeObserver(self)
//        pinger.stop()
    }

    public init(hostName: String? = nil) {
        var host = hostName ?? "www.apple.com"
        if host.isEmpty {
            host = "www.apple.com"
        }
        pinger = SimplePing(hostName: host)
        super.init()
        pinger.delegate = self
    }

    public convenience init(url: URL?) {
        self.init(hostName: url?.host)
    }

    /// 开始ping请求
    /// - Parameters:
    ///   - pingType: ping的类型
    ///   - interval: 是否重复定时ping
    ///   - complete: 请求的回调
    public func start(pingType: AddressStyle = .any, interval: PTPingTimeInterval = .second(0), complete: PingComplete? = nil) {
        lifecycleGeneration &+= 1
        let generation = lifecycleGeneration
        //移除消息订阅
        NotificationCenter.default.removeObserver(self)
        //切到后台
        NotificationCenter.default.addObserver(self, selector: #selector(_didEnterBackground), name: UIApplication.didEnterBackgroundNotification, object: nil)
        //切到前台
        NotificationCenter.default.addObserver(self, selector: #selector(_didBecomeActive), name: UIApplication.didBecomeActiveNotification, object: nil)
        //开始请求
        pingStart(pingType: pingType, interval: interval, complete: complete, generation: generation)
    }

    //结束ping
    public func stop() {
        lifecycleGeneration &+= 1
        //移除消息订阅
        NotificationCenter.default.removeObserver(self)
        //移除顶部状态栏显示
        if showNetworkActivityIndicator == .auto || showNetworkActivityIndicator == .none {
            PTPingActivityIndicator.shared.isHidden = true
        } else {
            PTPingActivityIndicator.shared.isHidden = false
        }
        //结束状态
        pingStop()
    }
}

private extension PTPingTool {
    /// 开始ping请求
    func pingStart(pingType: AddressStyle = .any,
                  interval: PTPingTimeInterval = .second(0),
                  complete: PingComplete? = nil,
                  generation: UInt64) {
        pingStop()
        if showNetworkActivityIndicator == .auto || showNetworkActivityIndicator == .always {
            PTPingActivityIndicator.shared.isHidden = false
        } else {
            PTPingActivityIndicator.shared.isHidden = true
        }

        pingInterval = interval
        self.complete = complete
        state = .resolving
        pinger.addressStyle = pingType
        pinger.start()
        isRunning = true

        if interval.second > 0 {
            // 3. 修复闭包并发捕获：在 Timer 闭包内部声明 @MainActor，确保对 self 的访问安全
            let timer = Timer(timeInterval: interval.second, repeats: true, block: { [weak self, pingType, interval, complete, generation] (_) in
                            
                // 内层的 Task 同样需要声明捕获这些变量
                Task { @MainActor [weak self, pingType, interval, complete, generation] in
                    guard let self = self else { return }
                    guard self.lifecycleGeneration == generation else { return }
                    self.pingStart(pingType: pingType, interval: interval, complete: complete, generation: generation)
                }
            })
            sendTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    func pingStop() {
        pingComplete()
        //停止发送ping
        sendTimer?.invalidate()
        sendTimer = nil
        isRunning = false
        state = .stopped
    }

    //ping完成一次之后的清理，ping成功或失败均会调用
    func pingComplete() {
        pinger.stop()
        isPing = false
        if !isRunning {
            state = .stopped
        } else {
            state = .idle
        }
        lastSendItem = nil
        lastReciveItem = nil
        pingAddressIP = ""
        //检测超时的timer停止
        checkTimer?.invalidate()
        checkTimer = nil
    }

    @objc func _didEnterBackground() {
        if debugLog {
            PTNSLogConsole("didEnterBackground: stop ping", levelType: PTLogMode, loggerType: .network)
        }
        lifecycleGeneration &+= 1
        pingStop()
    }

    @objc func _didBecomeActive() {
        if debugLog {
            PTNSLogConsole("didBecomeActive: ping resume", levelType: PTLogMode, loggerType: .network)
        }
        start(pingType: pinger.addressStyle, interval: pingInterval, complete: complete)
    }

    func sendPingData() {
        guard !isPing else { return }
        pinger.sendPing(data: nil)
    }

    func displayAddressForAddress(address: NSData) -> String {
        var hostStr = [Int8](repeating: 0, count: Int(NI_MAXHOST))

        // 调用底层 C API 解析地址
        let success = getnameinfo(
            address.bytes.assumingMemoryBound(to: sockaddr.self),
            socklen_t(address.length),
            &hostStr,
            socklen_t(hostStr.count),
            nil,
            0,
            NI_NUMERICHOST
        ) == 0
        
        let result: String
        if success {
            // 👉 修改点：手动截断空终止符，安全映射并解码为 UTF-8 字符串
            let validBytes = hostStr.prefix(while: { $0 != 0 }).map { UInt8(bitPattern: $0) }
            result = String(decoding: validBytes, as: UTF8.self)
        } else {
            result = "?"
        }
        
        return result
    }

    func shortErrorFromError(error: NSError) -> String {
        if error.domain == kCFErrorDomainCFNetwork as String && error.code == Int(CFNetworkErrors.cfHostErrorUnknown.rawValue) {
            if let failureObj = error.userInfo[kCFGetAddrInfoFailureKey as String] {
                if let failureNum = failureObj as? NSNumber {
                    if failureNum.intValue != 0 {
                        if let failureString = gai_strerror(Int32(failureNum.intValue)) {
                            return String(cString: failureString)
                        }
                    }
                }
            }
        }
        if let result = error.localizedFailureReason {
            return result
        }
        return error.localizedDescription
    }
}

extension PTPingTool: SimplePingDelegate {
    
    // 代理方法将由 SimplePing 在其调度的 RunLoop (此处为 Main) 上触发，受 @MainActor 保护
    nonisolated public func simplePing(_ pinger: SimplePing, didStart address: Data) {
        let pingerID = ObjectIdentifier(pinger)
        Task { @MainActor in
            guard ObjectIdentifier(self.pinger) == pingerID else { return }
            self.state = .ready
            self.pingAddressIP = self.displayAddressForAddress(address: NSData(data: address))
            if self.debugLog {
                PTNSLogConsole("ping: ", self.pingAddressIP, levelType: PTLogMode, loggerType: .network)
            }
            //发送一次ping
            self.sendPingData()
        }
    }

    nonisolated public func simplePing(_ pinger: SimplePing, didFail error: Error) {
        let pingerID = ObjectIdentifier(pinger)
        Task { @MainActor in
            guard ObjectIdentifier(self.pinger) == pingerID else { return }
            self.state = .failed
            if self.debugLog {
                PTNSLogConsole("ping failed: ", self.shortErrorFromError(error: error as NSError), levelType: .error, loggerType: .network)
            }
            PTPingActivityIndicator.shared.update(time: 460)
            if let complete = self.complete {
                complete(nil, PTPingError.requestError)
            }
            //标记完成
            self.pingComplete()
            //停止ping
            if self.stopWhenError {
                self.pingStop()
            }
        }
    }

    nonisolated public func simplePing(_ pinger: SimplePing, didSendPacket packet: Data, sequenceNumber: UInt16) {
        let pingerID = ObjectIdentifier(pinger)
        Task { @MainActor in
            guard ObjectIdentifier(self.pinger) == pingerID else { return }
            self.state = .sending(sequence: sequenceNumber)
            if self.debugLog {
                PTNSLogConsole("ping sent \(packet.count) data bytes, icmp_seq=\(sequenceNumber)", levelType: PTLogMode, loggerType: .network)
            }
            self.isPing = true
            self.lastSendItem = PTPingItem(sendUptime: ProcessInfo.processInfo.systemUptime,
                                           sequence: sequenceNumber)
            self.state = .waiting(sequence: sequenceNumber)
            
            //发送数据之后监测是否超时
            if self.timeout.second > 0 {
                self.checkTimer?.invalidate()
                self.checkTimer = nil
                
                // 确保在主线程上下文安全解包 self 和处理超时逻辑
                self.checkTimer = Timer(timeInterval: self.timeout.second, repeats: false, block: { [weak self = self] (_) in
                    Task { @MainActor [weak self] in
                        guard let self = self else { return }
                        guard ObjectIdentifier(self.pinger) == pingerID,
                              self.lastSendItem?.sequence == sequenceNumber,
                              self.lastReciveItem?.sequence != sequenceNumber else { return }
                        if self.lastSendItem?.sequence == sequenceNumber {
                            PTPingActivityIndicator.shared.update(time: 460)
                            //超时
                            if let complete = self.complete {
                                complete(nil, PTPingError.timeout)
                            }
                            //标记完成
                            self.pingComplete()
                            //停止ping
                            if self.stopWhenError {
                                self.pingStop()
                            }
                        }
                    }
                })
                if let timer = self.checkTimer {
                    RunLoop.main.add(timer, forMode: .common)
                }
            }
        }
    }

    nonisolated public func simplePing(_ pinger: SimplePing, didFailToSendPacket packet: Data, sequenceNumber: UInt16, error: Error) {
        let pingerID = ObjectIdentifier(pinger)
        Task { @MainActor in
            guard ObjectIdentifier(self.pinger) == pingerID else { return }
            self.state = .failed
            if self.debugLog {
                PTNSLogConsole("ping send error: ", sequenceNumber, self.shortErrorFromError(error: error as NSError), levelType: .error, loggerType: .network)
            }
            PTPingActivityIndicator.shared.update(time: 460)
            if let complete = self.complete {
                complete(nil, PTPingError.receiveError)
            }
            self.pingComplete()
            if self.stopWhenError {
                self.pingStop()
            }
        }
    }

    nonisolated public func simplePing(_ pinger: SimplePing, didReceivePingResponsePacket packet: Data, sequenceNumber: UInt16) {
        let pingerID = ObjectIdentifier(pinger)
        Task { @MainActor in
            guard ObjectIdentifier(self.pinger) == pingerID else { return }
            self.state = .success
            if let sendPingItem = self.lastSendItem,
               sendPingItem.sequence == sequenceNumber {
                let elapsed = ProcessInfo.processInfo.systemUptime - sendPingItem.sendUptime
                let time = max(0, elapsed.isFinite ? elapsed * 1000 : 0)
                if self.debugLog {
                    PTNSLogConsole("\(packet.count) bytes from \(self.pingAddressIP): icmp_seq=\(sequenceNumber) time=\(time)ms", levelType: PTLogMode, loggerType: .network)
                }
                let displayMilliseconds = Int(exactly: time.rounded()) ?? Int.max
                PTPingActivityIndicator.shared.update(time: displayMilliseconds)
                if let complete = self.complete {
                    let response = PTPingResponse(pingAddressIP: self.pingAddressIP, responseTime: .millisecond(time), responseBytes: packet.count)
                    complete(response, nil)
                }
                self.lastReciveItem = PTPingItem(sendUptime: ProcessInfo.processInfo.systemUptime,
                                                sequence: sequenceNumber)
                self.pingComplete()
            }
        }
    }

    nonisolated public func simplePing(_ pinger: SimplePing, didReceiveUnexpectedPacket packet: Data) {
        let pingerID = ObjectIdentifier(pinger)
        Task { @MainActor in
            guard ObjectIdentifier(self.pinger) == pingerID else { return }
            self.state = .failed
            if self.debugLog {
                PTNSLogConsole("unexpected receive packet, size=\(packet.count)", levelType: PTLogMode, loggerType: .network)
            }
            self.pingComplete()
            if self.stopWhenError {
                self.pingStop()
            }
        }
    }
}

// English: Keep the legacy main-actor tool as the transport driver for a structured actor API.
// Español: Mantiene la herramienta heredada en MainActor como controlador de transporte para la API de actor estructurada.
// 中文：复用旧的 MainActor 工具作为底层传输驱动，对外提供结构化 actor API。
@MainActor
private final class PTPingDriver {
    private let tool: PTPingTool

    init(host: String) {
        tool = PTPingTool(hostName: host)
    }

    func start(handler: @escaping PingComplete) {
        tool.start(interval: .second(0), complete: handler)
    }

    func stop() {
        tool.stop()
    }
}

public actor PTPingSession {
    private var continuation: AsyncThrowingStream<PTPingResponse, Error>.Continuation?
    private var loopTask: Task<Void, Never>?
    private var sessionGeneration: UInt64 = 0
    public private(set) var state: PTPingState = .idle

    public init() {}

    public func start(host: String,
                      interval: Duration = .seconds(1)) -> AsyncThrowingStream<PTPingResponse, Error> {
        sessionGeneration &+= 1
        let generation = sessionGeneration
        stopCurrent()
        state = .resolving

        let stream = AsyncThrowingStream<PTPingResponse, Error> { [weak self] continuation in
            guard let self else { return }
            Task { await self.install(continuation: continuation, host: host, interval: interval, generation: generation) }
            continuation.onTermination = { @Sendable [weak self] _ in
                Task { await self?.stop() }
            }
        }
        return stream
    }

    public func stop() {
        sessionGeneration &+= 1
        stopCurrent()
    }

    private func install(continuation: AsyncThrowingStream<PTPingResponse, Error>.Continuation,
                         host: String,
                         interval: Duration,
                         generation: UInt64) {
        self.continuation = continuation
        let boundedInterval = max(Self.seconds(from: interval), 0.05)
        let task = Task { @MainActor [weak self] in
            let driver = PTPingDriver(host: host)
            driver.start { [weak self] response, error in
                    Task { await self?.receive(response: response, error: error, generation: generation) }
            }
            do {
                while !Task.isCancelled {
                    try await Task.sleep(for: .milliseconds(Int64(boundedInterval * 1000)))
                    guard !Task.isCancelled else { break }
                    driver.start { [weak self] response, error in
                        Task { await self?.receive(response: response, error: error, generation: generation) }
                    }
                }
            } catch {
                // English: Cancellation is the normal exit path for a session loop.
                // Español: La cancelación es la salida normal del bucle de sesión.
                // 中文：取消是会话循环的正常退出路径。
            }
            driver.stop()
        }
        loopTask = task
    }

    private func receive(response: PTPingResponse?, error: Error?, generation: UInt64) {
        guard generation == sessionGeneration else { return }
        if let response {
            state = .success
            continuation?.yield(response)
            state = .ready
            return
        }
        if let error {
            state = .failed
            continuation?.yield(with: .failure(error))
            continuation?.finish()
            loopTask?.cancel()
            loopTask = nil
        }
    }

    private func stopCurrent() {
        loopTask?.cancel()
        loopTask = nil
        continuation?.finish()
        continuation = nil
        state = .stopped
    }

    private static func seconds(from duration: Duration) -> TimeInterval {
        let components = duration.components
        return TimeInterval(components.seconds) + TimeInterval(components.attoseconds) / 1_000_000_000_000_000_000
    }
}
