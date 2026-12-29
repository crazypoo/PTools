// English: Small native audio infrastructure for session, recording, playback, and metering.
// Español: Infraestructura de audio nativa y pequeña para sesión, grabación, reproducción y medición.
// 中文：提供音频会话、录音、播放和电平采集的轻量原生基础设施。

import Foundation
import AVFoundation

#if SWIFT_PACKAGE
// English: Reuse the canonical microphone permission service instead of opening a second authorization path.
// Español: Reutiliza el servicio canónico de permiso del micrófono en lugar de abrir una segunda ruta de autorización.
// 中文：复用统一的麦克风权限服务，避免音频模块再维护一套授权路径。
import PTMicPermission
import PToolsLogging
#endif

public enum PTAudioSessionCategory: String, Codable, Hashable, Sendable {
    case playback
    case record
    case playAndRecord
    case voiceChat
    case measurement
}

public struct PTAudioSessionConfiguration: Codable, Hashable, Sendable {
    public let category: PTAudioSessionCategory
    public let mode: String
    public let options: UInt

    public init(category: PTAudioSessionCategory = .playback,
                mode: String = "default",
                options: UInt = 0) {
        self.category = category
        self.mode = mode
        self.options = options
    }
}

public enum PTAudioSessionError: Error, LocalizedError, Sendable, Equatable {
    case ownerConflict
    case invalidConfiguration

    public var errorDescription: String? {
        switch self {
        case .ownerConflict: return "Another audio owner has an incompatible active session."
        case .invalidConfiguration: return "The audio configuration contains an invalid value."
        }
    }
}

public enum PTAudioEvent: Codable, Hashable, Sendable {
    case interruptionBegan
    case interruptionEnded(shouldResume: Bool)
    case routeChanged(reason: UInt, output: String)
    case mediaServicesReset
}

public struct PTAudioMeteringSnapshot: Codable, Hashable, Sendable {
    public let averagePower: Float
    public let peakPower: Float
    public let normalizedLevel: Float

    public init(averagePower: Float, peakPower: Float, normalizedLevel: Float) {
        self.averagePower = averagePower.isFinite ? averagePower : -160
        self.peakPower = peakPower.isFinite ? peakPower : -160
        self.normalizedLevel = normalizedLevel.isFinite ? min(max(normalizedLevel, 0), 1) : 0
    }
}

public struct PTAudioWaveform: Codable, Hashable, Sendable {
    public let samples: [Float]

    public init(samples: [Float]) {
        self.samples = Array(samples.prefix(4_096)).map { $0.isFinite ? min(max($0, 0), 1) : 0 }
    }

    public static func from(amplitudes: [Float], sampleCount: Int = 64) -> PTAudioWaveform {
        let boundedSampleCount = min(max(sampleCount, 1), 4_096)
        guard !amplitudes.isEmpty else { return .init(samples: []) }
        let bucketSize = max(1, Int(ceil(Double(amplitudes.count) / Double(boundedSampleCount))))
        var values: [Float] = []
        values.reserveCapacity(min(boundedSampleCount, amplitudes.count))
        var index = 0
        while index < amplitudes.count {
            let end = min(index + bucketSize, amplitudes.count)
            let peak = amplitudes[index..<end]
                .filter(\.isFinite)
                .map { abs($0) }
                .max() ?? 0
            values.append(peak.isFinite ? min(max(peak, 0), 1) : 0)
            index = end
        }
        return .init(samples: values)
    }
}

#if !os(macOS)

@MainActor
public final class PTAudioSessionCoordinator: NSObject {
    public static let shared = PTAudioSessionCoordinator()

    public private(set) var configuration = PTAudioSessionConfiguration()
    private let session = AVAudioSession.sharedInstance()
    private var continuations: [UUID: AsyncStream<PTAudioEvent>.Continuation] = [:]
    private var activeOwners: Set<UUID> = []
    private var activeConfiguration: PTAudioSessionConfiguration?

    public override init() {
        super.init()
        installObservers()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    public func configure(_ configuration: PTAudioSessionConfiguration) throws {
        guard !configuration.mode.isEmpty else { throw PTAudioSessionError.invalidConfiguration }
        if let activeConfiguration,
           !activeOwners.isEmpty,
           activeConfiguration != configuration {
            throw PTAudioSessionError.ownerConflict
        }
        let category = Self.category(for: configuration.category)
        let mode = Self.mode(for: configuration)
        try session.setCategory(category, mode: mode, options: AVAudioSession.CategoryOptions(rawValue: configuration.options))
        self.configuration = configuration
    }

    public func activate() throws {
        try session.setActive(true, options: [])
    }

    public func deactivate() throws {
        guard activeOwners.isEmpty else { return }
        try session.setActive(false, options: [.notifyOthersOnDeactivation])
    }

    public func beginUse(_ configuration: PTAudioSessionConfiguration) throws -> UUID {
        try configure(configuration)
        if activeOwners.isEmpty { try session.setActive(true, options: []) }
        let owner = UUID()
        activeOwners.insert(owner)
        activeConfiguration = configuration
        return owner
    }

    public func endUse(_ owner: UUID) {
        guard activeOwners.remove(owner) != nil else { return }
        guard activeOwners.isEmpty else { return }
        activeConfiguration = nil
        try? session.setActive(false, options: [.notifyOthersOnDeactivation])
    }

    public func events() -> AsyncStream<PTAudioEvent> {
        let id = UUID()
        return AsyncStream(bufferingPolicy: .bufferingNewest(64)) { continuation in
            continuations[id] = continuation
            continuation.onTermination = { @Sendable [weak self] _ in
                Task { @MainActor in self?.continuations[id] = nil }
            }
        }
    }

    public func currentOutputName() -> String? {
        session.currentRoute.outputs.first?.portName
    }

    private func installObservers() {
        let center = NotificationCenter.default
        center.addObserver(self,
                           selector: #selector(handleInterruption(_:)),
                           name: AVAudioSession.interruptionNotification,
                           object: session)
        center.addObserver(self,
                           selector: #selector(handleRouteChange(_:)),
                           name: AVAudioSession.routeChangeNotification,
                           object: session)
        center.addObserver(self,
                           selector: #selector(handleMediaServicesReset(_:)),
                           name: AVAudioSession.mediaServicesWereResetNotification,
                           object: session)
    }

    // English: Snapshot notification values before crossing back to the MainActor.
    // Español: Captura los valores de la notificación antes de volver al MainActor.
    // 中文：在回到 MainActor 前先快照通知值，避免把 Notification 跨并发边界传递。
    @objc private func handleInterruption(_ notification: Notification) {
        let type = (notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) ?? 0
        let options = (notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt) ?? 0
        Task { @MainActor [weak self] in
            if type == AVAudioSession.InterruptionType.began.rawValue {
                self?.emit(.interruptionBegan)
            } else {
                self?.emit(.interruptionEnded(shouldResume: options & AVAudioSession.InterruptionOptions.shouldResume.rawValue != 0))
            }
        }
    }

    @objc private func handleRouteChange(_ notification: Notification) {
        let reason = (notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt) ?? 0
        let output = session.currentRoute.outputs.first?.portName ?? "unknown"
        Task { @MainActor [weak self] in
            self?.emit(.routeChanged(reason: reason, output: output))
        }
    }

    @objc private func handleMediaServicesReset(_ notification: Notification) {
        _ = notification
        Task { @MainActor [weak self] in
            self?.emit(.mediaServicesReset)
        }
    }

    private func emit(_ event: PTAudioEvent) {
        var terminated: [UUID] = []
        for (id, continuation) in continuations {
            if case .dropped = continuation.yield(event) {
                // Audio notifications are lifecycle events, not a replayable
                // value stream. A slow subscriber must resubscribe instead of
                // assuming it observed the interruption/reset sequence.
                continuation.finish()
                terminated.append(id)
            }
        }
        terminated.forEach { continuations[$0] = nil }
    }

    private static func category(for value: PTAudioSessionCategory) -> AVAudioSession.Category {
        switch value {
        case .playback: return .playback
        case .record, .measurement: return .record
        case .playAndRecord, .voiceChat: return .playAndRecord
        }
    }

    private static func mode(for configuration: PTAudioSessionConfiguration) -> AVAudioSession.Mode {
        switch configuration.category {
        case .voiceChat: return .voiceChat
        case .measurement: return .measurement
        default:
            return AVAudioSession.Mode(rawValue: configuration.mode)
        }
    }
}

#else

@MainActor
public final class PTAudioSessionCoordinator {
    public static let shared = PTAudioSessionCoordinator()
    public private(set) var configuration = PTAudioSessionConfiguration()

    public init() {}

    public func configure(_ configuration: PTAudioSessionConfiguration) throws {
        self.configuration = configuration
    }

    public func activate() throws {}
    public func deactivate() throws {}
    public func beginUse(_ configuration: PTAudioSessionConfiguration) throws -> UUID { _ = configuration; return UUID() }
    public func endUse(_ owner: UUID) { _ = owner }
    public func events() -> AsyncStream<PTAudioEvent> { AsyncStream { $0.finish() } }
    public func currentOutputName() -> String? { nil }
}

#endif

public struct PTAudioRecordingConfiguration: Codable, Hashable, Sendable {
    public let sampleRate: Double
    public let channels: Int
    public let quality: Int
    public let format: PTAudioRecordingFormat
    public let meteringEnabled: Bool

    public init(sampleRate: Double = 44_100,
                channels: Int = 1,
                quality: Int = 0x60,
                format: PTAudioRecordingFormat = .m4a,
                meteringEnabled: Bool = true) {
        self.sampleRate = sampleRate.isFinite ? min(max(sampleRate, 8_000), 192_000) : 44_100
        self.channels = min(max(channels, 1), 8)
        self.quality = min(max(quality, 0), 127)
        self.format = format
        self.meteringEnabled = meteringEnabled
    }
}

public enum PTAudioRecordingFormat: String, Codable, Hashable, Sendable {
    case m4a
    case caf
    case wav
}

@MainActor
public final class PTAudioRecorder: NSObject {
    public private(set) var isRecording = false
    private var recorder: AVAudioRecorder?
    private var amplitudes: [Float] = []
    private var sessionEventsTask: Task<Void, Never>?
    private var wasRecordingBeforeInterruption = false
    private var sessionOwner: UUID?

    public override init() {
        super.init()
        sessionEventsTask = Task { @MainActor [weak self] in
            let stream = PTAudioSessionCoordinator.shared.events()
            for await event in stream {
                guard !Task.isCancelled else { return }
                self?.handleSessionEvent(event)
            }
        }
    }

    deinit {
        sessionEventsTask?.cancel()
        recorder?.delegate = nil
#if !os(macOS)
        if let sessionOwner {
            Task { @MainActor in
                PTAudioSessionCoordinator.shared.endUse(sessionOwner)
            }
        }
#endif
    }

    @discardableResult
    public func record(to url: URL,
                       configuration: PTAudioRecordingConfiguration = .init()) throws -> Bool {
        stop()
#if !os(macOS)
        let owner = try PTAudioSessionCoordinator.shared.beginUse(.init(category: .record,
                                                                          mode: AVAudioSession.Mode.measurement.rawValue,
                                                                          options: AVAudioSession.CategoryOptions.defaultToSpeaker.rawValue))
        do {
            let recorder = try AVAudioRecorder(url: url, settings: configuration.settings)
            recorder.isMeteringEnabled = configuration.meteringEnabled
            recorder.delegate = self
            guard recorder.prepareToRecord(), recorder.record() else {
                PTAudioSessionCoordinator.shared.endUse(owner)
                return false
            }
            self.recorder = recorder
            self.sessionOwner = owner
            amplitudes.removeAll(keepingCapacity: true)
            isRecording = true
            return true
        } catch {
            PTAudioSessionCoordinator.shared.endUse(owner)
            throw error
        }
#else
        let recorder = try AVAudioRecorder(url: url, settings: configuration.settings)
        recorder.isMeteringEnabled = configuration.meteringEnabled
        recorder.delegate = self
        guard recorder.prepareToRecord(), recorder.record() else { return false }
        self.recorder = recorder
        amplitudes.removeAll(keepingCapacity: true)
        isRecording = true
        return true
#endif
    }

    public func pause() {
        recorder?.pause()
        isRecording = false
    }

    @discardableResult
    public func stop() -> URL? {
        let url = recorder?.url
        recorder?.delegate = nil
        recorder?.stop()
        recorder = nil
        isRecording = false
#if !os(macOS)
        if let sessionOwner {
            PTAudioSessionCoordinator.shared.endUse(sessionOwner)
            self.sessionOwner = nil
        }
#endif
        return url
    }

    public func meteringSnapshot() -> PTAudioMeteringSnapshot? {
        guard let recorder else { return nil }
        recorder.updateMeters()
        let average = recorder.averagePower(forChannel: 0)
        let peak = recorder.peakPower(forChannel: 0)
        let normalized = Self.normalize(decibels: peak)
        amplitudes.append(normalized)
        return PTAudioMeteringSnapshot(averagePower: average,
                                       peakPower: peak,
                                       normalizedLevel: normalized)
    }

    public func waveform(sampleCount: Int = 64) -> PTAudioWaveform {
        PTAudioWaveform.from(amplitudes: amplitudes, sampleCount: sampleCount)
    }

    private static func normalize(decibels: Float) -> Float {
        guard decibels.isFinite else { return 0 }
        return min(max(pow(10, decibels / 20), 0), 1)
    }

    private func handleSessionEvent(_ event: PTAudioEvent) {
        switch event {
        case .interruptionBegan:
            wasRecordingBeforeInterruption = isRecording
            if isRecording {
                recorder?.pause()
                isRecording = false
            }
        case .interruptionEnded(let shouldResume):
            guard shouldResume, wasRecordingBeforeInterruption,
                  let recorder, recorder.record() else {
                wasRecordingBeforeInterruption = false
                return
            }
            isRecording = true
            wasRecordingBeforeInterruption = false
        case .mediaServicesReset:
            _ = stop()
        case .routeChanged:
            break
        }
    }
}

extension PTAudioRecorder: AVAudioRecorderDelegate {
    public func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        guard self.recorder === recorder else { return }
        recorder.delegate = nil
        self.recorder = nil
        isRecording = false
#if !os(macOS)
        if let sessionOwner {
            PTAudioSessionCoordinator.shared.endUse(sessionOwner)
            self.sessionOwner = nil
        }
#endif
    }

    public func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        guard self.recorder === recorder else { return }
        let errorDescription = error?.localizedDescription ?? "unknown"
        PTLogger.error("Audio recording failed: \(errorDescription)",
                       category: .media,
                       privacy: .privateData)
        _ = stop()
    }
}

private extension PTAudioRecordingConfiguration {
    var settings: [String: Any] {
        let formatID: AudioFormatID
        switch format {
        case .m4a: formatID = kAudioFormatMPEG4AAC
        case .caf: formatID = kAudioFormatAppleIMA4
        case .wav: formatID = kAudioFormatLinearPCM
        }
        return [
            AVFormatIDKey: formatID,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: channels,
            AVEncoderAudioQualityKey: quality
        ]
    }
}

public enum PTAudioPlaybackState: String, Codable, Sendable {
    case idle
    case playing
    case paused
    case finished
}

public struct PTAudioPlaybackSnapshot: Codable, Hashable, Sendable {
    public let state: PTAudioPlaybackState
    public let currentTime: TimeInterval
    public let duration: TimeInterval

    public init(state: PTAudioPlaybackState,
                currentTime: TimeInterval,
                duration: TimeInterval) {
        self.state = state
        self.currentTime = currentTime
        self.duration = duration
    }
}

@MainActor
public final class PTAudioPlayer: NSObject {
    public private(set) var state: PTAudioPlaybackState = .idle
    private var player: AVAudioPlayer?
    private var sessionEventsTask: Task<Void, Never>?
    private var wasPlayingBeforeInterruption = false
    private var sessionOwner: UUID?

    public override init() {
        super.init()
        sessionEventsTask = Task { @MainActor [weak self] in
            let stream = PTAudioSessionCoordinator.shared.events()
            for await event in stream {
                guard !Task.isCancelled else { return }
                self?.handleSessionEvent(event)
            }
        }
    }

    deinit {
        sessionEventsTask?.cancel()
        player?.delegate = nil
#if !os(macOS)
        if let sessionOwner {
            Task { @MainActor in
                PTAudioSessionCoordinator.shared.endUse(sessionOwner)
            }
        }
#endif
    }

    public func load(fileURL: URL) throws {
        stop()
#if !os(macOS)
        let owner = try PTAudioSessionCoordinator.shared.beginUse(.init(category: .playback))
        do {
            player = try AVAudioPlayer(contentsOf: fileURL)
            player?.delegate = self
            sessionOwner = owner
            state = .paused
        } catch {
            PTAudioSessionCoordinator.shared.endUse(owner)
            throw error
        }
#else
        player = try AVAudioPlayer(contentsOf: fileURL)
        player?.delegate = self
        state = .paused
#endif
    }

    public func load(data: Data) throws {
        stop()
#if !os(macOS)
        let owner = try PTAudioSessionCoordinator.shared.beginUse(.init(category: .playback))
        do {
            player = try AVAudioPlayer(data: data)
            player?.delegate = self
            sessionOwner = owner
            state = .paused
        } catch {
            PTAudioSessionCoordinator.shared.endUse(owner)
            throw error
        }
#else
        player = try AVAudioPlayer(data: data)
        player?.delegate = self
        state = .paused
#endif
    }

    public func load(resource name: String,
                     withExtension: String,
                     bundle: Bundle = .main) throws {
        guard let url = bundle.url(forResource: name, withExtension: withExtension) else {
            throw NSError(domain: "PToolsAudio", code: 1)
        }
        try load(fileURL: url)
    }

    @discardableResult
    public func play() -> Bool {
#if !os(macOS)
        if sessionOwner == nil {
            guard let owner = try? PTAudioSessionCoordinator.shared.beginUse(.init(category: .playback)) else {
                return false
            }
            sessionOwner = owner
        }
#endif
        let didPlay = player?.play() ?? false
        if didPlay {
            state = .playing
        } else {
#if !os(macOS)
            if let sessionOwner {
                PTAudioSessionCoordinator.shared.endUse(sessionOwner)
                self.sessionOwner = nil
            }
#endif
        }
        return didPlay
    }

    public func pause() {
        player?.pause()
        state = .paused
    }

    public func stop() {
        player?.delegate = nil
        player?.stop()
        player?.currentTime = 0
        state = .idle
#if !os(macOS)
        if let sessionOwner {
            PTAudioSessionCoordinator.shared.endUse(sessionOwner)
            self.sessionOwner = nil
        }
#endif
    }

    public func seek(to time: TimeInterval) {
        guard let player else { return }
        let safeTime = time.isFinite ? time : 0
        player.currentTime = min(max(safeTime, 0), max(player.duration, 0))
    }

    public func snapshot() -> PTAudioPlaybackSnapshot {
        let currentValue = player?.currentTime ?? 0
        let durationValue = player?.duration ?? 0
        let current = currentValue.isFinite ? max(currentValue, 0) : 0
        let duration = durationValue.isFinite ? max(durationValue, 0) : 0
        if state == .playing, let player, !player.isPlaying, current >= duration, duration > 0 {
            state = .finished
        }
        return PTAudioPlaybackSnapshot(state: state, currentTime: current, duration: duration)
    }

    private func handleSessionEvent(_ event: PTAudioEvent) {
        switch event {
        case .interruptionBegan:
            wasPlayingBeforeInterruption = state == .playing
            if wasPlayingBeforeInterruption { player?.pause(); state = .paused }
        case .interruptionEnded(let shouldResume):
            guard shouldResume, wasPlayingBeforeInterruption, player?.play() == true else {
                wasPlayingBeforeInterruption = false
                return
            }
            state = .playing
            wasPlayingBeforeInterruption = false
        case .mediaServicesReset:
            player = nil
            state = .idle
            if let sessionOwner {
                PTAudioSessionCoordinator.shared.endUse(sessionOwner)
                self.sessionOwner = nil
            }
        case .routeChanged:
            break
        }
    }
}

extension PTAudioPlayer: AVAudioPlayerDelegate {
    public func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        guard self.player === player else { return }
        state = flag ? .finished : .idle
#if !os(macOS)
        if let sessionOwner {
            PTAudioSessionCoordinator.shared.endUse(sessionOwner)
            self.sessionOwner = nil
        }
#endif
    }

    public func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        guard self.player === player else { return }
        let errorDescription = error?.localizedDescription ?? "unknown"
        PTLogger.error("Audio playback failed: \(errorDescription)",
                       category: .media,
                       privacy: .privateData)
        stop()
    }
}

@MainActor
public enum PTAudioPermission {
    public static func requestMicrophoneAccess() async -> Bool {
#if os(iOS) || os(tvOS)
#if SWIFT_PACKAGE
        // English: Keep permission status and the completion bridge on MainActor through the existing permission type.
        // Español: Mantiene el estado del permiso y el puente de completion en MainActor mediante el tipo de permisos existente.
        // 中文：通过现有权限类型让权限状态和 completion 桥接始终在 MainActor 上执行。
        let permission = PTPermissionMic()
        guard permission.status != .authorized else { return true }
        return await withCheckedContinuation { continuation in
            permission.request {
                Task { @MainActor in
                    continuation.resume(returning: PTPermissionMic().status == .authorized)
                }
            }
        }
#else
        return await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
#endif
#else
        return false
#endif
    }
}
