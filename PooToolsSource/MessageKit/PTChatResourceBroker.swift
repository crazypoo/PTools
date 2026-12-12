import Foundation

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
        init(key: String, start: @escaping Start) { self.key = key; self.start = start }
    }

    private let maximumActive: Int
    private let maximumPending: Int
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

    init(maximumActive: Int, maximumPending: Int = 128) {
        self.maximumActive = max(1, maximumActive)
        self.maximumPending = max(1, maximumPending)
    }

    @discardableResult
    func request(key: String, start: @escaping Start, completion: @escaping Completion) -> UUID? {
        let token = UUID()
        if let id = keys[key], let job = jobs[id] {
            guard job.waiters.count < maximumPending else { rejectedCount += 1; completion(nil); return nil }
            coalescedCount += 1
            job.waiters[token] = completion
            tokens[token] = id
            return token
        }
        guard pending.count < maximumPending else { rejectedCount += 1; completion(nil); return nil }
        let job = Job(key: key, start: start)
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
            let id = pending.removeFirst()
            guard let job = jobs[id], !job.waiters.isEmpty else { continue }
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
        let waiters = job.waiters
        for token in waiters.keys { tokens.removeValue(forKey: token) }
        for completion in waiters.values { completion(value) }
        pump()
    }
}
