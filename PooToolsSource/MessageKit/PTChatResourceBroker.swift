import Foundation

/// Shared cost accounting for image/audio/video/custom attachment work.
@MainActor
public final class PTChatResourceBudget {
    public static let shared = PTChatResourceBudget(maximumCost: 12)
    public let maximumCost: Int
    public private(set) var activeCost = 0
    public private(set) var peakCost = 0
    private var leases: [UUID: Int] = [:]

    public init(maximumCost: Int) { self.maximumCost = max(1, maximumCost) }

    public func reserve(cost: Int) -> UUID? {
        let normalized = max(1, cost)
        guard normalized <= maximumCost, activeCost <= maximumCost - normalized else { return nil }
        let id = UUID()
        leases[id] = normalized
        activeCost += normalized
        peakCost = max(peakCost, activeCost)
        return id
    }

    @discardableResult
    public func release(_ lease: UUID?) -> Bool {
        guard let lease, let cost = leases.removeValue(forKey: lease) else { return false }
        activeCost = max(0, activeCost - cost)
        return true
    }

    public func releaseAll() {
        leases.removeAll()
        activeCost = 0
    }
}

@MainActor
public final class PTChatAttachmentResourceRegistry {
    public struct Descriptor: Sendable, Equatable {
        public let identifier: String
        public let cost: Int
        public init(identifier: String, cost: Int) {
            self.identifier = identifier
            self.cost = max(1, cost)
        }
    }

    public let budget: PTChatResourceBudget
    private var descriptors: [String: Descriptor] = [:]
    private var leases: [UUID: UUID] = [:]

    public init(budget: PTChatResourceBudget) { self.budget = budget }

    @discardableResult
    public func register(identifier: String, cost: Int) -> Bool {
        let key = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return false }
        if let old = descriptors[key] { return old.cost == max(1, cost) }
        descriptors[key] = Descriptor(identifier: key, cost: cost)
        return true
    }

    public func descriptor(for identifier: String) -> Descriptor? { descriptors[identifier] }

    @discardableResult
    public func acquire(identifier: String) -> UUID? {
        guard let descriptor = descriptors[identifier], let lease = budget.reserve(cost: descriptor.cost) else { return nil }
        let handle = UUID()
        leases[handle] = lease
        return handle
    }

    @discardableResult
    public func release(_ handle: UUID?) -> Bool {
        guard let handle, let lease = leases.removeValue(forKey: handle) else { return false }
        return budget.release(lease)
    }
}

/// Local UI resource state, never a transport acknowledgement or remote read receipt.
@objc public enum PTChatResourceState: Int, Sendable {
    case idle, loading, ready, failed, cancelled
}

/// MainActor subscriber broker. A cancelled non-cancellable provider retains its concurrency
/// slot until it calls back, so cancellation cannot accidentally create unbounded requests.
@MainActor
internal final class PTChatResourceBroker<Value> {
    typealias Completion = @MainActor (Value?) -> Void
    typealias Cancel = @MainActor () -> Void
    typealias Start = @MainActor (@escaping Completion) -> Cancel?

    @MainActor private final class Job {
        let id = UUID()
        let key: String
        let start: Start
        var waiters: [UUID: Completion] = [:]
        var running = false
        var cancel: Cancel?
        let cost: Int
        init(key: String, cost: Int, start: @escaping Start) {
            self.key = key; self.cost = max(1, cost); self.start = start
        }
    }

    private let maximumActive: Int
    private let maximumPending: Int
    private let budget: PTChatResourceBudget?
    private var leases: [UUID: UUID] = [:]
    private var jobs: [UUID: Job] = [:]
    private var keys: [String: UUID] = [:]
    private var tokens: [UUID: UUID] = [:]
    private var pending: [UUID] = []
    private var isPumping = false
    private(set) var peakActiveCount = 0
    private(set) var startedCount = 0
    private(set) var coalescedCount = 0
    private(set) var cancelledSubscriberCount = 0
    private(set) var rejectedCount = 0
    private(set) var activeCount = 0
    var pendingCount: Int { pending.count }

    init(maximumActive: Int, maximumPending: Int = 128, budget: PTChatResourceBudget? = nil) {
        self.maximumActive = max(1, maximumActive)
        self.maximumPending = max(1, maximumPending)
        self.budget = budget
    }

    @discardableResult
    func request(key: String, start: @escaping Start, completion: @escaping Completion) -> UUID? {
        request(key: key, cost: 1, start: start, completion: completion)
    }

    @discardableResult
    func request(key: String, cost: Int, start: @escaping Start, completion: @escaping Completion) -> UUID? {
        let token = UUID()
        if let id = keys[key], let job = jobs[id] {
            guard job.waiters.count < maximumPending else { rejectedCount += 1; completion(nil); return nil }
            coalescedCount += 1
            job.waiters[token] = completion
            tokens[token] = id
            return token
        }
        guard pending.count < maximumPending else { rejectedCount += 1; completion(nil); return nil }
        let job = Job(key: key, cost: cost, start: start)
        job.waiters[token] = completion
        jobs[job.id] = job
        keys[key] = job.id
        tokens[token] = job.id
        pending.append(job.id)
        pump()
        return token
    }

    func cancel(_ token: UUID?) {
        guard let token, let id = tokens.removeValue(forKey: token), let job = jobs[id] else { return }
        cancelledSubscriberCount += 1
        job.waiters.removeValue(forKey: token)
        guard job.waiters.isEmpty else { return }
        if keys[job.key] == id { keys.removeValue(forKey: job.key) }
        if job.running {
            job.cancel?()
        } else {
            pending.removeAll { $0 == id }
            jobs.removeValue(forKey: id)
        }
    }

    private func pump() {
        guard !isPumping else { return }
        isPumping = true
        defer { isPumping = false }
        while activeCount < maximumActive, !pending.isEmpty {
            guard let first = pending.first, let firstJob = jobs[first], !firstJob.waiters.isEmpty else {
                if !pending.isEmpty { pending.removeFirst() }
                continue
            }
            let lease = budget?.reserve(cost: firstJob.cost)
            guard budget == nil || lease != nil else { break }
            let id = pending.removeFirst()
            guard let job = jobs[id], !job.waiters.isEmpty else {
                budget?.release(lease)
                continue
            }
            if let lease { leases[id] = lease }
            job.running = true
            activeCount += 1
            startedCount += 1
            peakActiveCount = max(peakActiveCount, activeCount)
            let cancellation = job.start { [weak self] value in self?.finish(id, value: value) }
            if jobs[id] != nil {
                job.cancel = cancellation
                // A synchronous/reentrant provider may cancel before returning its handler.
                if job.waiters.isEmpty { cancellation?() }
            }
        }
    }

    private func finish(_ id: UUID, value: Value?) {
        guard let job = jobs.removeValue(forKey: id) else { return }
        if keys[job.key] == id { keys.removeValue(forKey: job.key) }
        if job.running { activeCount -= 1 }
        if let lease = leases.removeValue(forKey: id) { budget?.release(lease) }
        let waiters = job.waiters
        for token in waiters.keys { tokens.removeValue(forKey: token) }
        for completion in waiters.values { completion(value) }
        pump()
    }
}
