// English: Actor-safe CoreBluetooth infrastructure for generic BLE applications.
// Español: Infraestructura CoreBluetooth segura para actores y aplicaciones BLE genéricas.
// 中文：面向通用 BLE 应用的 Actor 安全 CoreBluetooth 基础设施。

import Foundation

#if canImport(CoreBluetooth)
@preconcurrency import CoreBluetooth
#endif

public struct PTBluetoothUUID: RawRepresentable, Codable, Hashable, Sendable, ExpressibleByStringLiteral {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue.uppercased() }
    public init(stringLiteral value: String) { self.init(rawValue: value) }
}

public enum PTBluetoothState: String, Codable, Sendable { case idle, scanning, connecting, discoveringServices, discoveringCharacteristics, ready, disconnecting, disconnected, failed }

public enum PTBluetoothDuplicatePolicy: String, Codable, Sendable { case allow, discard }

public enum PTBluetoothReconnectPolicy: Sendable, Codable, Equatable {
    case none
    case immediate(maxAttempts: Int)
    case exponentialBackoff(maxAttempts: Int, baseDelay: TimeInterval, maxDelay: TimeInterval)
}

public struct PTBluetoothScanPolicy: Sendable, Codable {
    public let serviceUUIDs: [PTBluetoothUUID]
    public let duplicatePolicy: PTBluetoothDuplicatePolicy
    public let minimumRSSI: Int?
    public let timeout: TimeInterval?
    public let nameContains: String?

    public init(serviceUUIDs: [PTBluetoothUUID] = [],
                duplicatePolicy: PTBluetoothDuplicatePolicy = .discard,
                minimumRSSI: Int? = nil,
                timeout: TimeInterval? = nil,
                nameContains: String? = nil) {
        self.serviceUUIDs = serviceUUIDs; self.duplicatePolicy = duplicatePolicy; self.minimumRSSI = minimumRSSI
        self.timeout = timeout; self.nameContains = nameContains
    }
}

public struct PTDiscoveredPeripheral: Sendable, Codable, Hashable {
    public let identifier: String
    public let name: String?
    public let rssi: Int
    public let serviceUUIDs: [PTBluetoothUUID]
    public let manufacturerData: Data?

    public init(identifier: String, name: String? = nil, rssi: Int, serviceUUIDs: [PTBluetoothUUID] = [], manufacturerData: Data? = nil) {
        self.identifier = identifier; self.name = name; self.rssi = rssi; self.serviceUUIDs = serviceUUIDs; self.manufacturerData = manufacturerData
    }
}

public struct PTBluetoothCharacteristic: Sendable, Codable, Hashable {
    public let serviceUUID: PTBluetoothUUID
    public let characteristicUUID: PTBluetoothUUID
    public let properties: UInt32
    public init(serviceUUID: PTBluetoothUUID, characteristicUUID: PTBluetoothUUID, properties: UInt32 = 0) {
        self.serviceUUID = serviceUUID; self.characteristicUUID = characteristicUUID; self.properties = properties
    }
}

public struct PTBluetoothDiagnosticsSnapshot: Sendable, Codable, Hashable {
    public let state: PTBluetoothState
    public let discoveredCount: Int
    public let connectedCount: Int
    public let lastRSSI: Int?
    public let sentBytes: Int64
    public let receivedBytes: Int64
    public let errorCount: Int
    public init(state: PTBluetoothState = .idle, discoveredCount: Int = 0, connectedCount: Int = 0, lastRSSI: Int? = nil, sentBytes: Int64 = 0, receivedBytes: Int64 = 0, errorCount: Int = 0) {
        self.state = state; self.discoveredCount = discoveredCount; self.connectedCount = connectedCount; self.lastRSSI = lastRSSI
        self.sentBytes = sentBytes; self.receivedBytes = receivedBytes; self.errorCount = errorCount
    }
}

// English: Configuration for CoreBluetooth central state restoration.
// Español: Configuración para la restauración del estado central de CoreBluetooth.
// 中文：CoreBluetooth 中央管理器状态恢复配置。
public struct PTBluetoothRestorationConfiguration: Sendable, Codable, Hashable {
    public let restoreIdentifier: String

    public init(restoreIdentifier: String = "PTools.Bluetooth.Central") {
        self.restoreIdentifier = restoreIdentifier
    }
}

// English: A value-only snapshot of peripherals restored by the system.
// Español: Instantánea basada en valores de los periféricos restaurados por el sistema.
// 中文：系统恢复的外设值类型快照。
public struct PTBluetoothRestorationSnapshot: Sendable, Codable, Hashable {
    public let peripheralIdentifiers: [String]

    public init(peripheralIdentifiers: [String] = []) {
        self.peripheralIdentifiers = peripheralIdentifiers
    }
}

public enum PTBluetoothError: Error, LocalizedError, Sendable, Equatable {
    case unavailable
    case poweredOff
    case timeout
    case cancelled
    case peripheralNotFound
    case characteristicUnavailable
    case operationFailed(String)
    public var errorDescription: String? {
        switch self { case .unavailable: "Bluetooth unavailable"; case .poweredOff: "Bluetooth is powered off"; case .timeout: "Bluetooth operation timed out"; case .cancelled: "Bluetooth operation cancelled"; case .peripheralNotFound: "Peripheral not found"; case .characteristicUnavailable: "Characteristic unavailable"; case .operationFailed(let value): value }
    }
}

public struct PTBluetoothConnectionInfo: Sendable, Codable, Hashable {
    public let identifier: String
    public let state: PTBluetoothState
    public init(identifier: String, state: PTBluetoothState) { self.identifier = identifier; self.state = state }
}

// English: Production Bluetooth consumers use value snapshots instead of CBPeripheral objects.
// Español: Los consumidores Bluetooth de producción usan snapshots de valores en lugar de CBPeripheral.
// 中文：生产蓝牙调用方只使用值快照，不跨边界传递 CBPeripheral。
public protocol PTBluetoothProviding: Sendable {
    func discoveredPeripherals() async -> [PTDiscoveredPeripheral]
    func isConnected(identifier: String) async -> Bool
}


// MARK: - Production central contracts

public enum PTBluetoothSystemState: String, Codable, Sendable {
    case unknown, resetting, unsupported, unauthorized, poweredOff, poweredOn
}

/// A confirmed subscription. Await creation before sending a command that requires notifications.
public struct PTBluetoothSubscription: Sendable {
    public let values: AsyncThrowingStream<Data, Error>
    private let cancellation: @Sendable () async -> Void
    fileprivate init(values: AsyncThrowingStream<Data, Error>, cancellation: @escaping @Sendable () async -> Void) {
        self.values = values; self.cancellation = cancellation
    }
    /// Wait for unsubscribe confirmation before issuing a read on the same characteristic.
    public func cancel() async { await cancellation() }
}

/// Tokenized registry shared by the driver and deterministic tests. A timer from an old
/// operation must not complete a later operation reusing the same characteristic key.
struct PTBluetoothRequestRegistry<Value> {
    private struct Entry {
        let token: UUID
        let value: Value
    }
    private var entries: [String: Entry] = [:]
    var keys: [String] { Array(entries.keys) }
    var values: [Value] { entries.values.map(\.value) }
    subscript(key: String) -> Value? { entries[key]?.value }
    mutating func insert(_ value: Value, key: String, token: UUID) -> Bool {
        guard entries[key] == nil else { return false }
        entries[key] = Entry(token: token, value: value)
        return true
    }
    func matches(key: String, token: UUID) -> Bool { entries[key]?.token == token }
    mutating func removeValue(forKey key: String) -> Value? { entries.removeValue(forKey: key)?.value }
}

/// A cancelled/timed-out read still owns its callback until it arrives or the link ends.
struct PTRSSICallbackFence {
    private var peers: Set<String> = []
    func contains(_ peer: String) -> Bool { peers.contains(peer) }
    mutating func start(_ peer: String) -> Bool { peers.insert(peer).inserted }
    mutating func consume(_ peer: String) -> Bool { peers.remove(peer) != nil }
    mutating func invalidate(_ peer: String) { peers.remove(peer) }
}

#if canImport(CoreBluetooth)
@MainActor
private final class PTCoreBluetoothDriver: NSObject, @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
    private struct Pending {
        let peer: String
        let continuation: CheckedContinuation<Data, Error>
        let timer: Task<Void, Never>
    }
    private struct Subscription {
        let token: UUID
        let peer: String
        let continuation: AsyncThrowingStream<Data, Error>.Continuation
    }
    private struct Scan {
        let token: UUID
        let policy: PTBluetoothScanPolicy
        let continuation: AsyncThrowingStream<PTDiscoveredPeripheral, Error>.Continuation
        let timer: Task<Void, Never>
    }
    private var central: CBCentralManager!
    private var peripherals: [String: CBPeripheral] = [:]
    private var discoveredSnapshots: [String: PTDiscoveredPeripheral] = [:]
    private var generations: [String: UUID] = [:]
    private var quarantined: Set<String> = []
    // RSSI callbacks have no request ID. After timeout/cancel, drain the old callback before another read.
    private var rssiOutstanding = PTRSSICallbackFence()
    private var pending = PTBluetoothRequestRegistry<Pending>()
    private var closingSubscriptions: [UUID: Task<Void, Never>] = [:]
    private var subscriptions: [String: Subscription] = [:]
    private var stateObservers: [UUID: AsyncStream<PTBluetoothSystemState>.Continuation] = [:]
    private var connectionObservers: [UUID: (peer: String, generation: UUID, continuation: AsyncStream<PTBluetoothState>.Continuation)] = [:]
    private var scan: Scan?
    private var restoredPeripheralIdentifiers: Set<String> = []
    private(set) var lastErrorCount = 0
    private(set) var sentBytes: Int64 = 0
    private(set) var receivedBytes: Int64 = 0

    init(restorationConfiguration: PTBluetoothRestorationConfiguration?) {
        super.init()
        var options: [String: Any] = [:]
        if let restorationConfiguration {
            options[CBCentralManagerOptionRestoreIdentifierKey] = restorationConfiguration.restoreIdentifier
        }
        central = CBCentralManager(delegate: self, queue: .main, options: options.isEmpty ? nil : options)
    }

    var systemState: PTBluetoothSystemState {
        guard let central else { return .unknown }
        return switch central.state {
        case .unknown: .unknown
        case .resetting: .resetting
        case .unsupported: .unsupported
        case .unauthorized: .unauthorized
        case .poweredOff: .poweredOff
        case .poweredOn: .poweredOn
        @unknown default: .unknown
        }
    }

    private func systemError() -> PTBluetoothError {
        systemState == .poweredOff ? .poweredOff : .unavailable
    }

    func systemStates() -> AsyncStream<PTBluetoothSystemState> {
        let id = UUID()
        let (stream, continuation) = AsyncStream<PTBluetoothSystemState>.makeStream(bufferingPolicy: .bufferingNewest(1))
        stateObservers[id] = continuation
        continuation.yield(systemState)
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in self?.stateObservers.removeValue(forKey: id) }
        }
        return stream
    }

    func waitUntilPoweredOn(timeout: TimeInterval) async throws {
        try Task.checkCancellation()
        if systemState == .poweredOn { return }
        if systemState != .unknown && systemState != .resetting { throw systemError() }
        _ = try await perform(key: "power|\(UUID())", peer: "", timeout: timeout, disconnectOnFailure: false) {}
    }

    func startScan(policy: PTBluetoothScanPolicy) -> AsyncThrowingStream<PTDiscoveredPeripheral, Error> {
        guard !Task.isCancelled else { return .init { $0.finish(throwing: PTBluetoothError.cancelled) } }
        if let timeout = policy.timeout, !timeout.isFinite || timeout <= 0 {
            return .init { $0.finish(throwing: PTBluetoothError.operationFailed("Invalid scan timeout")) }
        }
        finishScan()
        let (stream, continuation) = AsyncThrowingStream<PTDiscoveredPeripheral, Error>.makeStream(bufferingPolicy: .bufferingNewest(256))
        let token = UUID()
        let timer = Task { @MainActor [weak self] in
            guard let timeout = policy.timeout else { return }
            guard timeout.isFinite, timeout > 0 else {
                self?.finishScan(token: token, error: PTBluetoothError.operationFailed("Invalid scan timeout"))
                return
            }
            do { try await Task.sleep(for: .seconds(timeout)) } catch { return }
            self?.finishScan(token: token)
        }
        scan = Scan(token: token, policy: policy, continuation: continuation, timer: timer)
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in self?.finishScan(token: token) }
        }
        beginScanIfPossible()
        return stream
    }

    private func beginScanIfPossible() {
        guard let scan else { return }
        switch systemState {
        case .poweredOn:
            let services = scan.policy.serviceUUIDs.map { CBUUID(string: $0.rawValue) }
            central.scanForPeripherals(withServices: services.isEmpty ? nil : services,
                                       options: [CBCentralManagerScanOptionAllowDuplicatesKey: scan.policy.duplicatePolicy == .allow])
        case .unknown, .resetting: break
        default: finishScan(error: systemError())
        }
    }

    func finishScan(token: UUID? = nil, error: Error? = nil) {
        guard let current = scan, token == nil || current.token == token else { return }
        scan = nil
        current.timer.cancel()
        if central.isScanning { central.stopScan() }
        if let error { current.continuation.finish(throwing: error) }
        else { current.continuation.finish() }
    }

    private func key(_ peer: String, _ operation: String, _ service: String = "", _ characteristic: String = "") -> String {
        "\(peer)|\(operation)|\(service.uppercased())|\(characteristic.uppercased())"
    }

    private func key(_ peripheral: CBPeripheral, _ operation: String, _ characteristic: CBCharacteristic) -> String {
        key(peripheral.identifier.uuidString, operation, characteristic.service?.uuid.uuidString ?? "", characteristic.uuid.uuidString)
    }

    // Install the continuation before issuing CoreBluetooth calls. A timeout/cancellation
    // quarantines the entire link until didDisconnect/didFail, since callbacks have no request ID.
    private func perform(key: String, peer: String, timeout: TimeInterval,
                         disconnectOnFailure: Bool = true, start: @MainActor () -> Void) async throws -> Data {
        try Task.checkCancellation()
        guard timeout.isFinite, timeout > 0 else { throw PTBluetoothError.operationFailed("Invalid timeout") }
        guard pending[key] == nil else { throw PTBluetoothError.operationFailed("Operation already in flight") }
        let token = UUID()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let timer = Task { @MainActor [weak self] in
                    do { try await Task.sleep(for: .seconds(timeout)) } catch { return }
                    self?.expire(key: key, token: token, error: .timeout, disconnect: disconnectOnFailure)
                }
                guard pending.insert(Pending(peer: peer, continuation: continuation, timer: timer), key: key, token: token) else {
                    timer.cancel()
                    continuation.resume(throwing: PTBluetoothError.operationFailed("Operation already in flight"))
                    return
                }
                start()
            }
        } onCancel: { [weak self] in
            Task { @MainActor in self?.expire(key: key, token: token, error: .cancelled, disconnect: disconnectOnFailure) }
        }
    }

    private func expire(key: String, token: UUID, error: PTBluetoothError, disconnect: Bool) {
        guard pending.matches(key: key, token: token), let entry = pending[key] else { return }
        if disconnect, !entry.peer.isEmpty { abort(peer: entry.peer, error: error) }
        else { complete(key, result: .failure(error)) }
    }

    private func complete(_ key: String, result: Result<Data, Error>) {
        guard let entry = pending.removeValue(forKey: key) else { return }
        entry.timer.cancel()
        entry.continuation.resume(with: result)
    }

    private func invalidate(peer: String, error: Error) {
        generations.removeValue(forKey: peer)
        rssiOutstanding.invalidate(peer)
        for k in pending.keys.filter({ pending[$0]?.peer == peer }) {
            complete(k, result: .failure(error))
        }
        for k in subscriptions.keys.filter({ subscriptions[$0]?.peer == peer }) {
            subscriptions.removeValue(forKey: k)?.continuation.finish(throwing: error)
        }
        for id in connectionObservers.keys.filter({ connectionObservers[$0]?.peer == peer }) {
            if let observer = connectionObservers.removeValue(forKey: id) {
                observer.continuation.yield(.disconnected)
                observer.continuation.finish()
            }
        }
    }

    private func abort(peer: String, error: Error) {
        lastErrorCount += 1
        quarantined.insert(peer)
        invalidate(peer: peer, error: error)
        if let peripheral = peripherals[peer] {
            // Keep the fence even if state already reports disconnected: its delegate event
            // may still be queued. A radio state reset also releases the fence.
            if peripheral.state != .disconnected, systemState == .poweredOn {
                central.cancelPeripheralConnection(peripheral)
            }
        } else { quarantined.remove(peer) }
    }

    func connect(identifier: String, timeout: TimeInterval) async throws -> UUID {
        try await waitUntilPoweredOn(timeout: timeout)
        try Task.checkCancellation()
        guard !quarantined.contains(identifier) else { throw PTBluetoothError.operationFailed("Previous connection is disconnecting") }
        if let generation = generations[identifier], isConnected(identifier: identifier) { return generation }
        guard let peripheral = peripherals[identifier] ?? UUID(uuidString: identifier).flatMap({ central.retrievePeripherals(withIdentifiers: [$0]).first }) else {
            throw PTBluetoothError.peripheralNotFound
        }
        guard peripheral.state != .disconnecting else { throw PTBluetoothError.operationFailed("Previous connection is disconnecting") }
        peripherals[identifier] = peripheral
        peripheral.delegate = self
        _ = try await perform(key: key(identifier, "connect"), peer: identifier, timeout: timeout) {
            if peripheral.state == .connected { peripheral.discoverServices(nil) }
            else if peripheral.state != .connecting { central.connect(peripheral) }
        }
        guard let generation = generations[identifier], isConnected(identifier: identifier) else {
            throw PTBluetoothError.operationFailed("Connection lost during discovery")
        }
        return generation
    }

    private func ready(_ peripheral: CBPeripheral) {
        let peer = peripheral.identifier.uuidString
        guard !quarantined.contains(peer), pending[key(peer, "connect")] != nil else { return }
        generations[peer] = UUID()
        complete(key(peer, "connect"), result: .success(Data()))
    }

    func disconnect(identifier: String, generation: UUID) {
        guard generations[identifier] == generation else { return }
        abort(peer: identifier, error: PTBluetoothError.cancelled)
    }

    private func connected(_ peer: String, generation: UUID) throws -> CBPeripheral {
        guard generations[peer] == generation, !quarantined.contains(peer),
              let peripheral = peripherals[peer], peripheral.state == .connected else {
            throw PTBluetoothError.operationFailed("Connection is no longer ready")
        }
        return peripheral
    }

    func connectionStates(identifier: String, generation: UUID) -> AsyncStream<PTBluetoothState> {
        let id = UUID()
        let (stream, continuation) = AsyncStream<PTBluetoothState>.makeStream(bufferingPolicy: .bufferingNewest(2))
        guard (try? connected(identifier, generation: generation)) != nil else {
            continuation.yield(.disconnected); continuation.finish(); return stream
        }
        connectionObservers[id] = (identifier, generation, continuation)
        continuation.yield(.ready)
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in self?.connectionObservers.removeValue(forKey: id) }
        }
        return stream
    }

    func connectionState(identifier: String, generation: UUID) -> PTBluetoothState {
        (try? connected(identifier, generation: generation)) == nil ? .disconnected : .ready
    }

    func characteristics(identifier: String, generation: UUID) throws -> [PTBluetoothCharacteristic] {
        let peripheral = try connected(identifier, generation: generation)
        return (peripheral.services ?? []).flatMap { service in
            (service.characteristics ?? []).map { characteristic in
                PTBluetoothCharacteristic(serviceUUID: .init(rawValue: service.uuid.uuidString),
                                          characteristicUUID: .init(rawValue: characteristic.uuid.uuidString),
                                          properties: UInt32(characteristic.properties.rawValue))
            }
        }
    }

    func maximumWriteLength(identifier: String, generation: UUID, withResponse: Bool) throws -> Int {
        try connected(identifier, generation: generation).maximumWriteValueLength(for: withResponse ? .withResponse : .withoutResponse)
    }

    private func find(_ peripheral: CBPeripheral, service: PTBluetoothUUID, characteristic: PTBluetoothUUID) throws -> CBCharacteristic {
        guard let value = peripheral.services?.first(where: { $0.uuid.uuidString.uppercased() == service.rawValue })?
            .characteristics?.first(where: { $0.uuid.uuidString.uppercased() == characteristic.rawValue }) else {
            throw PTBluetoothError.characteristicUnavailable
        }
        return value
    }

    func readRSSI(identifier: String, generation: UUID, timeout: TimeInterval) async throws -> Int {
        let peripheral = try connected(identifier, generation: generation)
        guard !rssiOutstanding.contains(identifier) else { throw PTBluetoothError.operationFailed("RSSI callback pending") }
        let data = try await perform(key:key(identifier,"rssi"),peer:identifier,timeout:timeout,disconnectOnFailure:false) {
            _ = rssiOutstanding.start(identifier)
            peripheral.readRSSI()
        }
        _ = try connected(identifier,generation:generation)
        guard let byte = data.first,data.count == 1 else { throw PTBluetoothError.operationFailed("Invalid RSSI") }
        return Int(Int8(bitPattern:byte))
    }

    func read(identifier: String, generation: UUID, service: PTBluetoothUUID, characteristic: PTBluetoothUUID, timeout: TimeInterval) async throws -> Data {
        let peripheral = try connected(identifier, generation: generation)
        let value = try find(peripheral, service: service, characteristic: characteristic)
        guard value.properties.contains(.read) else { throw PTBluetoothError.characteristicUnavailable }
        // CoreBluetooth uses the same callback for reads and notifications; don't guess which arrived.
        guard subscriptions[key(peripheral, "notify", value)] == nil, !value.isNotifying,
              pending[key(peripheral, "notify", value)] == nil else {
            throw PTBluetoothError.operationFailed("Cannot read while notifications are enabled on this characteristic")
        }
        return try await perform(key: key(peripheral, "read", value), peer: identifier, timeout: timeout) {
            peripheral.readValue(for: value)
        }
    }

    func write(_ data: Data, identifier: String, generation: UUID, service: PTBluetoothUUID,
               characteristic: PTBluetoothUUID, withResponse: Bool, timeout: TimeInterval) async throws {
        let peripheral = try connected(identifier, generation: generation)
        let value = try find(peripheral, service: service, characteristic: characteristic)
        let type: CBCharacteristicWriteType = withResponse ? .withResponse : .withoutResponse
        guard value.properties.contains(withResponse ? .write : .writeWithoutResponse) else { throw PTBluetoothError.characteristicUnavailable }
        guard data.count <= peripheral.maximumWriteValueLength(for: type) else {
            throw PTBluetoothError.operationFailed("Payload exceeds negotiated write length")
        }
        if withResponse {
            _ = try await perform(key: key(peripheral, "write", value), peer: identifier, timeout: timeout) {
                peripheral.writeValue(data, for: value, type: type)
                sentBytes += Int64(data.count)
            }
        } else {
            // Reserve one credit waiter per peripheral; competing callers must retry/serialize.
            guard pending[key(identifier, "credit")] == nil else { throw PTBluetoothError.operationFailed("Write credit already awaited") }
            if !peripheral.canSendWriteWithoutResponse {
                _ = try await perform(key: key(identifier, "credit"), peer: identifier, timeout: timeout) {}
            }
            try Task.checkCancellation()
            _ = try connected(identifier, generation: generation)
            guard peripheral.canSendWriteWithoutResponse else { throw PTBluetoothError.operationFailed("Write credit consumed by another caller") }
            peripheral.writeValue(data, for: value, type: type)
            sentBytes += Int64(data.count)
        }
    }

    func subscribe(identifier: String, generation: UUID, service: PTBluetoothUUID,
                   characteristic: PTBluetoothUUID, timeout: TimeInterval) async throws -> PTBluetoothSubscription {
        try Task.checkCancellation()
        let peripheral = try connected(identifier, generation: generation)
        let value = try find(peripheral, service: service, characteristic: characteristic)
        let k = key(peripheral, "notify", value)
        guard value.properties.contains(.notify) || value.properties.contains(.indicate) else { throw PTBluetoothError.characteristicUnavailable }
        guard subscriptions[k] == nil, pending[k] == nil, pending[key(peripheral, "read", value)] == nil else {
            throw PTBluetoothError.operationFailed("Characteristic already in use")
        }
        let token = UUID()
        let (stream, continuation) = AsyncThrowingStream<Data, Error>.makeStream(bufferingPolicy: .bufferingOldest(256))
        subscriptions[k] = Subscription(token: token, peer: identifier, continuation: continuation)
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in
                await self?.unsubscribe(identifier: identifier, generation: generation, service: service,
                                        characteristic: characteristic, token: token)
            }
        }
        do {
            if !value.isNotifying {
                _ = try await perform(key: k, peer: identifier, timeout: timeout) { peripheral.setNotifyValue(true, for: value) }
            }
            _ = try connected(identifier, generation: generation)
            guard value.isNotifying, subscriptions[k]?.token == token else { throw PTBluetoothError.operationFailed("Notification was not enabled") }
            return PTBluetoothSubscription(values: stream, cancellation: { [weak self] in
                await self?.unsubscribe(identifier: identifier, generation: generation, service: service,
                                        characteristic: characteristic, token: token)
            })
        } catch {
            if subscriptions[k]?.token == token { subscriptions.removeValue(forKey: k)?.continuation.finish(throwing: error) }
            throw error
        }
    }

    private func unsubscribe(identifier: String, generation: UUID, service: PTBluetoothUUID,
                             characteristic: PTBluetoothUUID, token: UUID) async {
        if let task = closingSubscriptions[token] { await task.value; return }
        let task = Task { @MainActor in
            await self.disableSubscription(identifier: identifier, generation: generation,
                                           service: service, characteristic: characteristic, token: token)
        }
        closingSubscriptions[token] = task
        await task.value
        closingSubscriptions.removeValue(forKey: token)
    }

    private func disableSubscription(identifier: String, generation: UUID, service: PTBluetoothUUID,
                                     characteristic: PTBluetoothUUID, token: UUID) async {
        guard let peripheral = try? connected(identifier, generation: generation),
              let value = try? find(peripheral, service: service, characteristic: characteristic) else { return }
        let k = key(peripheral, "notify", value)
        guard subscriptions[k]?.token == token else { return }
        // Retain the subscription reservation until disable is confirmed.
        do {
            if value.isNotifying {
                _ = try await perform(key: k, peer: identifier, timeout: 10) { peripheral.setNotifyValue(false, for: value) }
            }
        } catch {
            if generations[identifier] == generation { abort(peer: identifier, error: error) }
        }
        if subscriptions[k]?.token == token { subscriptions.removeValue(forKey: k)?.continuation.finish() }
    }

    func diagnostics(state: PTBluetoothState) -> PTBluetoothDiagnosticsSnapshot {
        let actual: PTBluetoothState = !generations.isEmpty ? .ready : (scan != nil ? .scanning : (quarantined.isEmpty ? (state == .ready ? .disconnected : state) : .disconnecting))
        return .init(state: actual, discoveredCount: discoveredSnapshots.count, connectedCount: generations.count,
                     sentBytes: sentBytes, receivedBytes: receivedBytes, errorCount: lastErrorCount)
    }
    func discoveredSnapshot() -> [PTDiscoveredPeripheral] { discoveredSnapshots.values.sorted { $0.identifier < $1.identifier } }
    func isConnected(identifier: String) -> Bool { peripherals[identifier]?.state == .connected && generations[identifier] != nil }
    func restorationSnapshot() -> PTBluetoothRestorationSnapshot { .init(peripheralIdentifiers: restoredPeripheralIdentifiers.sorted()) }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        for observer in stateObservers.values { observer.yield(systemState) }
        if systemState == .poweredOn {
            for k in pending.keys.filter({ $0.hasPrefix("power|") }) { complete(k, result: .success(Data())) }
            beginScanIfPossible()
        } else if systemState != .unknown && systemState != .resetting {
            finishScan(error: systemError())
            for k in pending.keys.filter({ $0.hasPrefix("power|") }) { complete(k, result: .failure(systemError())) }
        }
        if systemState != .poweredOn {
            for peer in Set(generations.keys).union(pending.values.map(\.peer).filter { !$0.isEmpty }) {
                invalidate(peer: peer, error: systemError())
            }
            quarantined.removeAll()
        }
    }

    func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        for peripheral in dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral] ?? [] {
            let id = peripheral.identifier.uuidString
            peripherals[id] = peripheral
            peripheral.delegate = self
            restoredPeripheralIdentifiers.insert(id)
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard let scan else { return }
        let name = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name
        if let required = scan.policy.nameContains, !(name?.localizedCaseInsensitiveContains(required) ?? false) { return }
        let rssi = RSSI.intValue
        if let minimum = scan.policy.minimumRSSI, rssi < minimum { return }
        let id = peripheral.identifier.uuidString
        peripherals[id] = peripheral
        let services = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []).map { PTBluetoothUUID(rawValue: $0.uuidString) }
        let snapshot = PTDiscoveredPeripheral(identifier: id, name: name, rssi: rssi, serviceUUIDs: services,
                                              manufacturerData: advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data)
        discoveredSnapshots[id] = snapshot
        scan.continuation.yield(snapshot)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        let peer = peripheral.identifier.uuidString
        guard !quarantined.contains(peer), pending[key(peer, "connect")] != nil else {
            if quarantined.contains(peer) { central.cancelPeripheralConnection(peripheral) }
            return
        }
        peripheral.discoverServices(nil)
    }
    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        let peer = peripheral.identifier.uuidString
        invalidate(peer: peer, error: error ?? PTBluetoothError.operationFailed("Connection failed"))
        quarantined.remove(peer)
    }
    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        let peer = peripheral.identifier.uuidString
        invalidate(peer: peer, error: error ?? PTBluetoothError.operationFailed("Disconnected"))
        quarantined.remove(peer)
    }
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        let peer = peripheral.identifier.uuidString
        guard !quarantined.contains(peer), pending[key(peer, "connect")] != nil else { return }
        if let error { abort(peer: peer, error: error); return }
        guard let services = peripheral.services, !services.isEmpty else { ready(peripheral); return }
        for service in services { peripheral.discoverCharacteristics(nil, for: service) }
    }
    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        let peer = peripheral.identifier.uuidString
        guard !quarantined.contains(peer), pending[key(peer, "connect")] != nil else { return }
        if let error { abort(peer: peer, error: error); return }
        guard let services = peripheral.services, services.allSatisfy({ $0.characteristics != nil }) else { return }
        ready(peripheral)
    }
    func peripheral(_ peripheral: CBPeripheral, didReadRSSI RSSI: NSNumber, error: Error?) {
        let peer = peripheral.identifier.uuidString
        guard generations[peer] != nil,!quarantined.contains(peer),rssiOutstanding.consume(peer) else { return }
        let k = key(peer,"rssi")
        if let error { complete(k,result:.failure(error)); return }
        let value = RSSI.intValue
        guard (-127...0).contains(value) else { complete(k,result:.failure(PTBluetoothError.operationFailed("RSSI unavailable"))); return }
        complete(k,result:.success(Data([UInt8(bitPattern:Int8(value))])))
    }
    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        let peer = peripheral.identifier.uuidString
        guard generations[peer] != nil, !quarantined.contains(peer) else { return }
        if let error { abort(peer: peer, error: error); return }
        let data = characteristic.value ?? Data()
        receivedBytes += Int64(data.count)
        if let sub = subscriptions[key(peripheral, "notify", characteristic)] {
            if case .dropped = sub.continuation.yield(data) {
                abort(peer: peer, error: PTBluetoothError.operationFailed("Notification buffer overflow"))
            }
        } else {
            complete(key(peripheral, "read", characteristic), result: .success(data))
        }
    }
    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        let peer = peripheral.identifier.uuidString
        guard generations[peer] != nil, !quarantined.contains(peer) else { return }
        if let error { complete(key(peripheral, "write", characteristic), result: .failure(error)) }
        else { complete(key(peripheral, "write", characteristic), result: .success(Data())) }
    }
    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        let peer = peripheral.identifier.uuidString
        guard generations[peer] != nil, !quarantined.contains(peer) else { return }
        if let error { abort(peer: peer, error: error) }
        else { complete(key(peripheral, "notify", characteristic), result: .success(Data())) }
    }
    func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        let peer = peripheral.identifier.uuidString
        guard generations[peer] != nil, !quarantined.contains(peer) else { return }
        complete(key(peer, "credit"), result: .success(Data()))
    }
    func peripheral(_ peripheral: CBPeripheral, didModifyServices invalidatedServices: [CBService]) {
        let peer = peripheral.identifier.uuidString
        if generations[peer] != nil { abort(peer: peer, error: PTBluetoothError.operationFailed("Services changed; reconnect required")) }
    }
}
#endif

public actor PTBluetoothConnection {
    private let identifier: String
    #if canImport(CoreBluetooth)
    private let driver: PTCoreBluetoothDriver
    private let generation: UUID
    fileprivate init(identifier: String, driver: PTCoreBluetoothDriver, generation: UUID) {
        self.identifier = identifier; self.driver = driver; self.generation = generation
    }
    #else
    init(identifier: String) { self.identifier = identifier }
    #endif

    /// Compatibility overload for consumers constructing a custom snapshot.
    public func info(state: PTBluetoothState) -> PTBluetoothConnectionInfo { .init(identifier: identifier, state: state) }
    public func info() async -> PTBluetoothConnectionInfo { await currentInfo() }
    public func currentInfo() async -> PTBluetoothConnectionInfo {
        #if canImport(CoreBluetooth)
        return .init(identifier: identifier, state: await driver.connectionState(identifier: identifier, generation: generation))
        #else
        return .init(identifier: identifier, state: .disconnected)
        #endif
    }
    public func states() async -> AsyncStream<PTBluetoothState> {
        #if canImport(CoreBluetooth)
        return await driver.connectionStates(identifier: identifier, generation: generation)
        #else
        return .init { $0.yield(.disconnected); $0.finish() }
        #endif
    }
    public func characteristics() async throws -> [PTBluetoothCharacteristic] {
        #if canImport(CoreBluetooth)
        return try await driver.characteristics(identifier: identifier, generation: generation)
        #else
        throw PTBluetoothError.unavailable
        #endif
    }
    public func maximumWriteValueLength(withResponse: Bool = true) async throws -> Int {
        #if canImport(CoreBluetooth)
        return try await driver.maximumWriteLength(identifier: identifier, generation: generation, withResponse: withResponse)
        #else
        throw PTBluetoothError.unavailable
        #endif
    }
    /// Read the current connected peripheral signal in dBm, not a cached scan sample.
    public func readRSSI(timeout: TimeInterval = 3) async throws -> Int {
        #if canImport(CoreBluetooth)
        return try await driver.readRSSI(identifier:identifier,generation:generation,timeout:timeout)
        #else
        throw PTBluetoothError.unavailable
        #endif
    }
    public func read(service: PTBluetoothUUID, characteristic: PTBluetoothUUID, timeout: TimeInterval = 10) async throws -> Data {
        #if canImport(CoreBluetooth)
        return try await driver.read(identifier: identifier, generation: generation, service: service, characteristic: characteristic, timeout: timeout)
        #else
        throw PTBluetoothError.unavailable
        #endif
    }
    public func write(_ data: Data, service: PTBluetoothUUID, characteristic: PTBluetoothUUID, withResponse: Bool = true, timeout: TimeInterval = 10) async throws {
        #if canImport(CoreBluetooth)
        try await driver.write(data, identifier: identifier, generation: generation, service: service, characteristic: characteristic, withResponse: withResponse, timeout: timeout)
        #else
        throw PTBluetoothError.unavailable
        #endif
    }
    public func subscribe(service: PTBluetoothUUID, characteristic: PTBluetoothUUID, timeout: TimeInterval = 10) async throws -> PTBluetoothSubscription {
        #if canImport(CoreBluetooth)
        return try await driver.subscribe(identifier: identifier, generation: generation, service: service, characteristic: characteristic, timeout: timeout)
        #else
        throw PTBluetoothError.unavailable
        #endif
    }
    public func notifications(service: PTBluetoothUUID, characteristic: PTBluetoothUUID) -> AsyncThrowingStream<Data, Error> {
        AsyncThrowingStream(bufferingPolicy: .bufferingOldest(256)) { continuation in
            let relay = Task {
                do {
                    let subscription = try await subscribe(service: service, characteristic: characteristic)
                    defer { Task { await subscription.cancel() } }
                    for try await value in subscription.values {
                        if case .dropped = continuation.yield(value) {
                            throw PTBluetoothError.operationFailed("Notification buffer overflow")
                        }
                    }
                    continuation.finish()
                } catch { continuation.finish(throwing: error) }
            }
            continuation.onTermination = { _ in relay.cancel() }
        }
    }
    public func disconnect() async {
        #if canImport(CoreBluetooth)
        await driver.disconnect(identifier: identifier, generation: generation)
        #endif
    }
}

public actor PTBluetoothCentral: PTBluetoothProviding {
    public static let shared = PTBluetoothCentral()
    private var state: PTBluetoothState = .idle
    #if canImport(CoreBluetooth)
    private var driverTask: Task<PTCoreBluetoothDriver, Never>?
    #endif
    private let restorationConfiguration: PTBluetoothRestorationConfiguration?

    public init(restorationConfiguration: PTBluetoothRestorationConfiguration? = nil) {
        self.restorationConfiguration = restorationConfiguration
    }

    public func systemStates() async -> AsyncStream<PTBluetoothSystemState> {
        #if canImport(CoreBluetooth)
        return await makeDriver().systemStates()
        #else
        return .init { $0.yield(.unsupported); $0.finish() }
        #endif
    }

    public func waitUntilPoweredOn(timeout: TimeInterval = 10) async throws {
        #if canImport(CoreBluetooth)
        try await makeDriver().waitUntilPoweredOn(timeout: timeout)
        #else
        throw PTBluetoothError.unavailable
        #endif
    }

    public func scanResults(policy: PTBluetoothScanPolicy = .init()) async -> AsyncThrowingStream<PTDiscoveredPeripheral, Error> {
        #if canImport(CoreBluetooth)
        let driver = await makeDriver()
        guard !Task.isCancelled else { return .init { $0.finish(throwing: PTBluetoothError.cancelled) } }
        return await driver.startScan(policy: policy)
        #else
        return .init { $0.finish(throwing: PTBluetoothError.unavailable) }
        #endif
    }

    public func scan(policy: PTBluetoothScanPolicy = .init()) -> AsyncStream<PTDiscoveredPeripheral> {
        AsyncStream(bufferingPolicy: .bufferingNewest(256)) { continuation in
            let relay = Task {
                let stream = await scanResults(policy: policy)
                do { for try await value in stream { continuation.yield(value) } } catch {}
                continuation.finish()
            }
            continuation.onTermination = { _ in relay.cancel() }
        }
    }
    public func stopScan() async {
        #if canImport(CoreBluetooth)
        if let task = driverTask { await task.value.finishScan() }
        #endif
    }

    public func connect(to peripheral: PTDiscoveredPeripheral, timeout: TimeInterval = 15, reconnect: PTBluetoothReconnectPolicy = .none) async throws -> PTBluetoothConnection {
        try await connect(identifier: peripheral.identifier, timeout: timeout, reconnect: reconnect)
    }

    /// Reattach a previously discovered or OS-restored CoreBluetooth identifier, not a BLE MAC address.
    public func connect(identifier: String, timeout: TimeInterval = 15, reconnect: PTBluetoothReconnectPolicy = .none) async throws -> PTBluetoothConnection {
        #if canImport(CoreBluetooth)
        let driver = await makeDriver()
        let identifier = UUID(uuidString: identifier)?.uuidString ?? identifier
        state = .connecting
        var attempt = 0
        while true {
            try Task.checkCancellation()
            do {
                let generation = try await driver.connect(identifier: identifier, timeout: timeout)
                state = .ready
                return PTBluetoothConnection(identifier: identifier, driver: driver, generation: generation)
            } catch {
                if Task.isCancelled || (error as? PTBluetoothError) == .cancelled { state = .disconnected; throw error }
                attempt += 1
                let delay: TimeInterval?
                switch reconnect {
                case .none: delay = nil
                case .immediate(let max): delay = attempt <= max ? 0.1 : nil
                case .exponentialBackoff(let max, let base, let cap):
                    delay = attempt <= max && base.isFinite && cap.isFinite && base >= 0 && cap >= 0 ? Swift.max(0.1, min(cap, base * pow(2, Double(attempt - 1)))) : nil
                }
                guard let delay else { state = .failed; throw error }
                do { try await Task.sleep(for: .seconds(delay)) }
                catch { state = .disconnected; throw error }
            }
        }
        #else
        throw PTBluetoothError.unavailable
        #endif
    }

    public func diagnostics() async -> PTBluetoothDiagnosticsSnapshot {
        #if canImport(CoreBluetooth)
        return await makeDriver().diagnostics(state: state)
        #else
        return .init(state: state)
        #endif
    }
    public func restorationSnapshot() async -> PTBluetoothRestorationSnapshot {
        #if canImport(CoreBluetooth)
        return await makeDriver().restorationSnapshot()
        #else
        return .init()
        #endif
    }
    public func discoveredPeripherals() async -> [PTDiscoveredPeripheral] {
        #if canImport(CoreBluetooth)
        return await makeDriver().discoveredSnapshot()
        #else
        return []
        #endif
    }
    public func isConnected(identifier: String) async -> Bool {
        #if canImport(CoreBluetooth)
        return await makeDriver().isConnected(identifier: UUID(uuidString: identifier)?.uuidString ?? identifier)
        #else
        return false
        #endif
    }
    #if canImport(CoreBluetooth)
    private func makeDriver() async -> PTCoreBluetoothDriver {
        if let driverTask { return await driverTask.value }
        let configuration = restorationConfiguration
        let task = Task { @MainActor in PTCoreBluetoothDriver(restorationConfiguration: configuration) }
        driverTask = task
        return await task.value
    }
    #endif
}
