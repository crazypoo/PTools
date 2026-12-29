// English: Opt-in simulation runtime with deterministic replay and provider substitution.
// Español: Runtime de simulación opt-in con reproducción determinista y sustitución de providers.
// 中文：提供显式启用、确定性回放和 Provider 替换的模拟运行时。

import Foundation
#if SWIFT_PACKAGE
import PToolsSimulationCore
import PToolsConnectivity
import PToolsBluetooth
import PToolsCore
import PToolsDevice
#endif

public enum PTSimulationError: Error, LocalizedError, Sendable, Equatable {
    case disabled
    case missingScenario
    public var errorDescription: String? {
        switch self { case .disabled: "Simulation is disabled"; case .missingScenario: "Simulation scenario is missing" }
    }
}

public actor PTSimulationRuntime {
    public static let shared = PTSimulationRuntime(environment: .init())
    public let environment: PTSimulationEnvironment
    public let clock: PTSimulationClock
    private var timeline = PTSimulationTimeline()
    private var activeScenario: PTSimulationScenario?
    private var replayTask: Task<Void, Never>?
    private var replayContinuation: AsyncStream<PTSimulationEvent>.Continuation?
    private var replayID: UUID?

    public init(environment: PTSimulationEnvironment = .init(), clock: PTSimulationClock = .init()) {
        self.environment = environment; self.clock = clock
    }

    public func install(_ timeline: PTSimulationTimeline) { self.timeline = timeline }

    public func replay(identifier: String) throws -> AsyncStream<PTSimulationEvent> {
        guard environment.isEnabled else { throw PTSimulationError.disabled }
        guard let scenario = timeline.scenario(identifier: identifier) else { throw PTSimulationError.missingScenario }
        stop()
        activeScenario = scenario
        let id = UUID()
        let pair = AsyncStream<PTSimulationEvent>.makeStream(bufferingPolicy: .bufferingOldest(256))
        replayID = id
        replayContinuation = pair.continuation
        pair.continuation.onTermination = { @Sendable [weak self] _ in
            Task { await self?.cancelReplay(id: id) }
        }
        replayTask = Task { [weak self, clock, scenario, continuation = pair.continuation] in
            do {
                var previous = Duration.zero
                for event in scenario.events {
                    try Task.checkCancellation()
                    try await clock.sleep(for: max(.zero, event.time - previous))
                    previous = event.time
                    continuation.yield(event)
                }
                continuation.finish()
                await self?.finishScenario(scenario, id: id)
            } catch {
                continuation.finish()
            }
            await self?.clearReplay(id: id)
        }
        return pair.stream
    }

    public func advance(by duration: Duration) async { await clock.advance(by: duration) }
    public func currentScenario() -> PTSimulationScenario? { activeScenario }
    public func stop() {
        replayTask?.cancel()
        replayTask = nil
        replayContinuation?.finish()
        replayContinuation = nil
        replayID = nil
        activeScenario = nil
    }

    private func cancelReplay(id: UUID) {
        guard replayID == id else { return }
        stop()
    }

    private func finishScenario(_ scenario: PTSimulationScenario, id: UUID) {
        guard replayID == id, activeScenario?.identifier == scenario.identifier else { return }
        activeScenario = nil
    }

    private func clearReplay(id: UUID) {
        guard replayID == id else { return }
        replayTask = nil
        replayContinuation = nil
        replayID = nil
    }
}

public actor PTMockConnectivityProvider: PTSimulationConnectivityProviding, PTConnectivityProviding {
    private var online: Bool
    private var snapshot: PTConnectivitySnapshot
    private var transitionCount: UInt64 = 0
    private var lastOfflineDate: Date?
    private var lastRecoveryDate: Date?
    private var streamContinuations: [UUID: AsyncStream<PTConnectivitySnapshot>.Continuation] = [:]
    public init(online: Bool = true) {
        self.online = online
        snapshot = PTConnectivitySnapshot(status: online ? .satisfied : .unsatisfied)
    }
    public func isOnline() async -> Bool { online }
    public func setOnline(_ value: Bool) {
        guard value != online else { return }
        let wasOnline = online
        online = value
        snapshot = PTConnectivitySnapshot(status: value ? .satisfied : .unsatisfied)
        if transitionCount < UInt64.max {
            transitionCount += 1
        }
        if value, !wasOnline { lastRecoveryDate = .now }
        if !value, wasOnline { lastOfflineDate = .now }
        streamContinuations.values.forEach { $0.yield(snapshot) }
    }
    public func current() async -> PTConnectivitySnapshot { snapshot }
    public func diagnostics() async -> PTConnectivityDiagnosticsSnapshot {
        .init(current: snapshot,
              transitionCount: transitionCount,
              lastOfflineDate: lastOfflineDate,
              lastRecoveryDate: lastRecoveryDate)
    }

    public func snapshots() async -> AsyncStream<PTConnectivitySnapshot> {
        let id = UUID()
        let pair = AsyncStream<PTConnectivitySnapshot>.makeStream(bufferingPolicy: .bufferingNewest(1))
        pair.continuation.yield(snapshot)
        streamContinuations[id] = pair.continuation
        pair.continuation.onTermination = { @Sendable [weak self] _ in
            Task { await self?.removeSnapshotStream(id: id) }
        }
        return pair.stream
    }

    private func removeSnapshotStream(id: UUID) {
        streamContinuations[id] = nil
    }
}

public actor PTMockLocationProvider: PTSimulationLocationProviding, PTLocationProviding {
    private var value: (latitude: Double, longitude: Double)?
    public init(location: (latitude: Double, longitude: Double)? = nil) { self.value = location }
    public func location() async -> (latitude: Double, longitude: Double)? { value }
    public func currentLocation() async -> PTLocationSnapshot? { value.map { .init(latitude: $0.latitude, longitude: $0.longitude) } }
    public func setLocation(latitude: Double, longitude: Double) { value = (latitude, longitude) }
}

public actor PTMockBluetoothProvider: PTSimulationBluetoothProviding, PTBluetoothProviding {
    private var discoveredIdentifiers: [String] = []
    private var connected: Set<String> = []
    public init() {}
    public func discovered() async -> [String] { discoveredIdentifiers }
    public func isConnected(identifier: String) async -> Bool { connected.contains(identifier) }
    public func discoveredPeripherals() async -> [PTDiscoveredPeripheral] {
        discoveredIdentifiers.map { PTDiscoveredPeripheral(identifier: $0, rssi: 0) }
    }
    public func setDiscovered(_ identifiers: [String]) { discoveredIdentifiers = identifiers }
    public func setConnected(_ value: Bool, identifier: String) {
        if value { connected.insert(identifier) } else { connected.remove(identifier) }
    }
}

public actor PTMockDeviceProvider: PTSimulationDeviceProviding, PTDeviceCapabilityProviding {
    private var values: [String: String] = [:]
    private var capabilities: [PTDeviceCapability: PTDeviceCapabilityStatus] = [:]

    public init() {}
    public func value(for key: String) async -> String? { values[key] }
    public func setValue(_ value: String?, for key: String) { values[key] = value }
    public func status(for capability: PTDeviceCapability) async -> PTDeviceCapabilityStatus {
        capabilities[capability] ?? .unknown
    }
    public func setStatus(_ status: PTDeviceCapabilityStatus, for capability: PTDeviceCapability) {
        capabilities[capability] = status
    }
}
