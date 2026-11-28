import Foundation
import UIKit
@preconcurrency import CoreMotion

/// Phone-only motion sampling. All sensor ownership and calibration are MainActor isolated.
/// Values sent to consumers are independent of CoreMotion objects.
public struct PTDeviceMotionVector: Codable, Hashable, Sendable {
    public let x: Double
    public let y: Double
    public let z: Double
    public init(x: Double, y: Double, z: Double) { self.x = x; self.y = y; self.z = z }
}

public struct PTDeviceMotionQuaternion: Codable, Hashable, Sendable {
    public let x: Double
    public let y: Double
    public let z: Double
    public let w: Double
    public init(x: Double, y: Double, z: Double, w: Double) { self.x = x; self.y = y; self.z = z; self.w = w }
    public static let identity = Self(x: 0, y: 0, z: 0, w: 1)

    public var normalized: Self {
        let magnitude = hypot(hypot(x, y), hypot(z, w))
        guard magnitude.isFinite, magnitude > 0 else { return .identity }
        return .init(x: x / magnitude, y: y / magnitude, z: z / magnitude, w: w / magnitude)
    }
    public var inverse: Self {
        let q = normalized
        return .init(x: -q.x, y: -q.y, z: -q.z, w: q.w)
    }
    public func multiplied(by other: Self) -> Self {
        let a = normalized, b = other.normalized
        return Self(x: a.w*b.x + a.x*b.w + a.y*b.z - a.z*b.y,
                    y: a.w*b.y - a.x*b.z + a.y*b.w + a.z*b.x,
                    z: a.w*b.z + a.x*b.y - a.y*b.x + a.z*b.w,
                    w: a.w*b.w - a.x*b.x - a.y*b.y - a.z*b.z).normalized
    }
    /// Reference-relative rotation; avoids Euler subtraction and wrap discontinuities.
    public func relative(to reference: Self) -> Self { reference.inverse.multiplied(by: self) }
    /// x=roll, y=pitch, z=yaw in degrees. Prefer the quaternion near Euler singularities.
    public var eulerDegrees: PTDeviceMotionVector {
        let q = normalized
        let factor = 180 / Double.pi
        return .init(x: atan2(2 * (q.w*q.x + q.y*q.z), 1 - 2 * (q.x*q.x + q.y*q.y)) * factor,
                     y: asin(max(-1, min(1, 2 * (q.w*q.y - q.z*q.x)))) * factor,
                     z: atan2(2 * (q.w*q.z + q.x*q.y), 1 - 2 * (q.y*q.y + q.z*q.z)) * factor)
    }
}

public struct PTDeviceMotionConfiguration: Codable, Hashable, Sendable {
    /// Desired sample rate; actual cadence depends on hardware and scheduling.
    public let sampleRate: Double
    public let calibrateOnFirstSample: Bool
    public let stopInBackground: Bool
    public init(sampleRate: Double = 60, calibrateOnFirstSample: Bool = true, stopInBackground: Bool = true) {
        self.sampleRate = sampleRate
        self.calibrateOnFirstSample = calibrateOnFirstSample
        self.stopInBackground = stopInBackground
    }
    public var isValid: Bool { sampleRate.isFinite && (1...120).contains(sampleRate) }
}

public struct PTDeviceMotionSample: Codable, Hashable, Sendable {
    /// CoreMotion monotonic timestamp in seconds since boot.
    public let timestamp: TimeInterval
    /// Gravity and user acceleration in g; rotationRate in radians/second.
    public let gravity: PTDeviceMotionVector
    public let userAcceleration: PTDeviceMotionVector
    public let rotationRate: PTDeviceMotionVector
    public let attitude: PTDeviceMotionQuaternion
    public let relativeAttitude: PTDeviceMotionQuaternion
    public var relativeEulerDegrees: PTDeviceMotionVector { relativeAttitude.eulerDegrees }

    public init(timestamp: TimeInterval, gravity: PTDeviceMotionVector, userAcceleration: PTDeviceMotionVector,
                rotationRate: PTDeviceMotionVector, attitude: PTDeviceMotionQuaternion,
                relativeAttitude: PTDeviceMotionQuaternion) {
        self.timestamp = timestamp
        self.gravity = gravity
        self.userAcceleration = userAcceleration
        self.rotationRate = rotationRate
        self.attitude = attitude
        self.relativeAttitude = relativeAttitude
    }
}

public enum PTDeviceMotionSessionError: Error, LocalizedError, Sendable, Equatable {
    case unavailable, invalidConfiguration, alreadyRunning, noSamples
    public var errorDescription: String? {
        switch self {
        case .unavailable: "Device motion is unavailable"
        case .invalidConfiguration: "Motion sample rate must be between 1 and 120 Hz"
        case .alreadyRunning: "Motion session is already running"
        case .noSamples: "Device motion stopped producing samples"
        }
    }
}

/// Sole owner of its manager. Normal shutdown occurs on MainActor; deallocation also stops the sensor.
private final class PTDeviceMotionSensor {
    let manager = CMMotionManager()
    var backgroundObserver: NSObjectProtocol?
    func removeObserver() {
        if let backgroundObserver { NotificationCenter.default.removeObserver(backgroundObserver) }
        backgroundObserver = nil
    }
    deinit {
        removeObserver()
        manager.stopDeviceMotionUpdates()
    }
}

@MainActor
public final class PTDeviceMotionSession {
    private let sensor = PTDeviceMotionSensor()
    private var samplingTask: Task<Void, Never>?
    private var continuation: AsyncThrowingStream<PTDeviceMotionSample, Error>.Continuation?
    private var generation: UUID?
    private var reference: PTDeviceMotionQuaternion?
    private var lastTimestamp: TimeInterval?
    public private(set) var latestSample: PTDeviceMotionSample?
    public var isRunning: Bool { generation != nil }
    public var isAvailable: Bool { sensor.manager.isDeviceMotionAvailable }

    public init() {}
    deinit {
        samplingTask?.cancel()
        continuation?.finish()
    }

    /// One active stream per session. New sessions can start after stop/termination.
    /// No pedometer, activity, altimeter, or headphone-motion manager is created.
    public func start(configuration: PTDeviceMotionConfiguration = .init()) throws -> AsyncThrowingStream<PTDeviceMotionSample, Error> {
        guard configuration.isValid else { throw PTDeviceMotionSessionError.invalidConfiguration }
        guard !isRunning else { throw PTDeviceMotionSessionError.alreadyRunning }
        guard isAvailable, CMMotionManager.availableAttitudeReferenceFrames().contains(.xArbitraryZVertical) else {
            throw PTDeviceMotionSessionError.unavailable
        }
        let token = UUID()
        let (stream, continuation) = AsyncThrowingStream<PTDeviceMotionSample, Error>.makeStream(bufferingPolicy: .bufferingNewest(1))
        self.continuation = continuation
        generation = token
        latestSample = nil
        lastTimestamp = nil
        reference = configuration.calibrateOnFirstSample ? nil : .identity
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in self?.finish(token: token) }
        }
        if configuration.stopInBackground {
            sensor.backgroundObserver = NotificationCenter.default.addObserver(
                forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.finish(token: token) }
            }
        }
        sensor.manager.deviceMotionUpdateInterval = 1 / configuration.sampleRate
        sensor.manager.startDeviceMotionUpdates(using: .xArbitraryZVertical)
        samplingTask = Task { @MainActor [weak self] in
            let clock = ContinuousClock()
            var lastNewSample = clock.now
            while !Task.isCancelled {
                guard let running = self?.tick(token: token, stopInBackground: configuration.stopInBackground) else { return }
                if running == .stopped { return }
                if running == .sample { lastNewSample = clock.now }
                else if lastNewSample.duration(to: clock.now) >= .seconds(3) {
                    self?.finish(token: token, error: PTDeviceMotionSessionError.noSamples)
                    return
                }
                do { try await Task.sleep(for: .seconds(1 / configuration.sampleRate)) } catch { return }
            }
        }
        return stream
    }

    private enum TickResult { case stopped, sample, waiting }

    private func tick(token: UUID, stopInBackground: Bool) -> TickResult {
        guard generation == token else { return .stopped }
        if stopInBackground && UIApplication.shared.applicationState == .background {
            finish(token: token)
            return .stopped
        }
        guard let motion = sensor.manager.deviceMotion, motion.timestamp.isFinite,
              lastTimestamp.map({ motion.timestamp > $0 }) ?? true else { return .waiting }
        lastTimestamp = motion.timestamp
        let q = motion.attitude.quaternion
        let attitude = PTDeviceMotionQuaternion(x: q.x, y: q.y, z: q.z, w: q.w).normalized
        if reference == nil { reference = attitude }
        let sample = PTDeviceMotionSample(timestamp: motion.timestamp,
            gravity: .init(x: motion.gravity.x, y: motion.gravity.y, z: motion.gravity.z),
            userAcceleration: .init(x: motion.userAcceleration.x, y: motion.userAcceleration.y, z: motion.userAcceleration.z),
            rotationRate: .init(x: motion.rotationRate.x, y: motion.rotationRate.y, z: motion.rotationRate.z),
            attitude: attitude, relativeAttitude: attitude.relative(to: reference ?? .identity))
        latestSample = sample
        if case .terminated = continuation?.yield(sample) { finish(token: token); return .stopped }
        return .sample
    }

    /// Calibrate to the most recent phone attitude (or the first sample if not yet available).
    public func calibrateZeroPoint() {
        guard isRunning else { return }
        reference = latestSample?.attitude
    }

    /// Reset to the sensor's arbitrary vertical reference frame.
    public func resetCalibration() { if isRunning { reference = .identity } }

    public func stop() { if let generation { finish(token: generation) } }

    private func finish(token: UUID, error: Error? = nil) {
        guard generation == token else { return }
        generation = nil
        samplingTask?.cancel()
        samplingTask = nil
        sensor.removeObserver()
        sensor.manager.stopDeviceMotionUpdates()
        let stream = continuation
        continuation = nil
        reference = nil
        lastTimestamp = nil
        if let error { stream?.finish(throwing: error) } else { stream?.finish() }
    }
}
