import Foundation

// English: Events use string snapshots so future storage and Instruments consumers do not cross actors with UIKit objects.
// Español: Los eventos usan instantáneas String para que el almacenamiento y futuros consumidores de Instruments no crucen actores con objetos UIKit.
// 中文：事件只携带 String 快照，后续存储和 Instruments 消费者无需跨 actor 传递 UIKit 对象。
public struct PTDebugEvent: Codable, Sendable, Equatable {
    public let id: UUID
    public let date: Date
    public let name: String
    public let source: String
    public let payload: [String: String]
    public let sceneID: String?
    public let sessionID: UUID?
    public let sequence: UInt64
    public let monotonicNanoseconds: UInt64

    public init(id: UUID = UUID(),
                date: Date = Date(),
                name: String,
                source: String,
                payload: [String: String] = [:],
                sceneID: String? = nil,
                sessionID: UUID? = nil,
                sequence: UInt64 = 0,
                monotonicNanoseconds: UInt64 = PTDebugEvent.currentMonotonicNanoseconds()) {
        self.id = id
        self.date = date
        self.name = name
        self.source = source
        self.payload = payload
        self.sceneID = sceneID
        self.sessionID = sessionID
        self.sequence = sequence
        self.monotonicNanoseconds = monotonicNanoseconds
    }

    public static func currentMonotonicNanoseconds() -> UInt64 {
        UInt64(max(0, ProcessInfo.processInfo.systemUptime * 1_000_000_000))
    }

    func assigning(sequence: UInt64) -> PTDebugEvent {
        PTDebugEvent(id: id,
                     date: date,
                     name: name,
                     source: source,
                     payload: payload,
                     sceneID: sceneID,
                     sessionID: sessionID,
                     sequence: sequence,
                     monotonicNanoseconds: monotonicNanoseconds)
    }
}

public struct PTDebugEventReadResult: Codable, Sendable, Equatable {
    public let events: [PTDebugEvent]
    public let firstAvailableSequence: UInt64
    public let nextSequence: UInt64
    public let droppedCount: UInt64
    public let epoch: UInt64
    /// This is computed by the producer from the requested cursor and the
    /// retained window. Consumers must not infer a gap from nextSequence.
    public let hasGap: Bool

    public init(events: [PTDebugEvent],
                firstAvailableSequence: UInt64,
                nextSequence: UInt64,
                droppedCount: UInt64,
                epoch: UInt64 = 0,
                hasGap: Bool? = nil) {
        self.events = events
        self.firstAvailableSequence = firstAvailableSequence
        self.nextSequence = nextSequence
        self.droppedCount = droppedCount
        self.epoch = epoch
        self.hasGap = hasGap ?? {
            guard let first = events.first else { return false }
            return first.sequence > firstAvailableSequence
        }()
    }
}

// English: MainActor event delivery makes observer registration, removal, and UI updates deterministic.
// Español: La entrega de eventos en MainActor hace deterministas el registro, la eliminación y las actualizaciones UI.
// 中文：事件统一在 MainActor 投递，让观察者注册、移除和 UI 更新保持确定性。
@MainActor
public final class PTDebugEventCenter {
    public static let shared = PTDebugEventCenter()

    private var observers: [UUID: @MainActor (PTDebugEvent) -> Void] = [:]
    private var history: [PTDebugEvent] = []
    private var maxHistoryCount: Int
    private var nextSequence: UInt64 = 1
    private var droppedCount: UInt64 = 0
    private var epoch: UInt64 = 0

    private init(maxHistoryCount: Int = 2_048) {
        self.maxHistoryCount = min(max(1, maxHistoryCount), 100_000)
    }

    @discardableResult
    public func addObserver(_ observer: @escaping @MainActor (PTDebugEvent) -> Void) -> UUID {
        let token = UUID()
        observers[token] = observer
        return token
    }

    public func removeObserver(_ token: UUID) {
        observers.removeValue(forKey: token)
    }

    public func publish(_ event: PTDebugEvent) {
        let normalized = event.assigning(sequence: nextSequence)
        nextSequence &+= 1
        history.append(normalized)
        if history.count > maxHistoryCount {
            let removed = history.count - maxHistoryCount
            history.removeFirst(removed)
            droppedCount &+= UInt64(removed)
        }
        Array(observers.values).forEach { $0(normalized) }
    }

    public func read(after sequence: UInt64 = 0, limit: Int = 512) -> PTDebugEventReadResult {
        let boundedLimit = min(max(1, limit), maxHistoryCount)
        let events = history.filter { $0.sequence > sequence }.prefix(boundedLimit)
        let firstAvailable = history.first?.sequence ?? nextSequence
        return PTDebugEventReadResult(events: Array(events),
                                      firstAvailableSequence: firstAvailable,
                                      nextSequence: nextSequence,
                                      droppedCount: droppedCount,
                                      epoch: epoch,
                                      hasGap: !history.isEmpty &&
                                        (sequence == 0
                                         ? droppedCount > 0
                                         : sequence < firstAvailable &&
                                           (sequence == UInt64.max || sequence + 1 < firstAvailable)))
    }

    public var bufferedEventCount: Int { history.count }
    public var totalDroppedCount: UInt64 { droppedCount }

    /// Applies the typed Debug environment budget without replacing the
    /// singleton or invalidating existing observers.
    public func updateMaximumHistoryCount(_ value: Int) {
        maxHistoryCount = min(max(1, value), 100_000)
        if history.count > maxHistoryCount {
            let removed = history.count - maxHistoryCount
            history.removeFirst(removed)
            droppedCount &+= UInt64(removed)
        }
    }

    public func resetHistory() {
        history.removeAll(keepingCapacity: true)
        droppedCount = 0
        nextSequence = 1
        epoch &+= 1
    }
}

