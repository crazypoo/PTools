// English: Actor-backed transfer queue with cancellation, progress events, and checksums.
// Español: Cola de transferencias basada en actor con cancelación, eventos de progreso y checksums.
// 中文：基于 actor 的传输队列，支持取消、进度事件和校验和。

import Foundation
import CryptoKit
#if SWIFT_PACKAGE
import PToolsTransferCore
#endif

public struct PTBackgroundTransferCapability: Sendable, Equatable {
    public let identifier: String
    public init(identifier: String) { self.identifier = identifier }

    #if os(iOS)
    public func makeConfiguration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.background(withIdentifier: identifier)
        configuration.waitsForConnectivity = true
        configuration.sessionSendsLaunchEvents = true
        return configuration
    }
    #endif
}

private actor PTTransferResumeStoreCoordinator {
    private struct Envelope: Codable, Sendable {
        let owner: UUID
        let scope: String
        let data: Data
    }

    private struct Lease: Equatable {
        let owner: UUID
        let scope: String
    }

    private let store: any PTTransferResumeStore
    private var leases: [PTTransferID: Lease] = [:]

    init(store: any PTTransferResumeStore) {
        self.store = store
    }

    func begin(_ requestedOwner: UUID,
               for id: PTTransferID,
               scope: String,
               adoptExisting: Bool = true) async -> UUID {
        if adoptExisting,
           let stored = try? await store.load(for: id),
           let envelope = try? JSONDecoder().decode(Envelope.self, from: stored),
           envelope.scope == scope {
            leases[id] = Lease(owner: envelope.owner, scope: scope)
            return envelope.owner
        }

        // Raw legacy bytes have no account/source scope. Reject them instead
        // of allowing an unrelated request to claim the blob.
        if let stored = try? await store.load(for: id) {
            _ = try? await store.compareAndSwap(expected: stored,
                                                 replacement: nil,
                                                 for: id)
        }
        leases[id] = Lease(owner: requestedOwner, scope: scope)
        return requestedOwner
    }

    func load(for id: PTTransferID) async throws -> Data? {
        guard let stored = try await store.load(for: id) else { return nil }
        guard let envelope = try? JSONDecoder().decode(Envelope.self, from: stored) else {
            // Raw records predate owner generations. They may be replaced by
            // the current owner, but they are never handed back as resumable
            // data because their account/source scope is unknowable.
            return nil
        }
        guard let lease = leases[id],
              envelope.owner == lease.owner,
              envelope.scope == lease.scope else { return nil }
        return envelope.data
    }

    func save(_ data: Data, expected: Data?, for id: PTTransferID, owner: UUID) async throws {
        guard let lease = leases[id], lease.owner == owner else { throw PTTransferError.cancelled }
        let current = try await store.load(for: id)
        let currentValue = logicalValue(current, lease: lease)
        guard currentValue == expected else { throw PTTransferError.invalidResumeData }
        guard leases[id] == lease else { throw PTTransferError.cancelled }
        let replacement = try JSONEncoder().encode(Envelope(owner: owner, scope: lease.scope, data: data))
        guard try await store.compareAndSwap(expected: current, replacement: replacement, for: id) else {
            throw PTTransferError.invalidResumeData
        }
    }

    func remove(for id: PTTransferID, owner: UUID) async throws {
        guard let lease = leases[id], lease.owner == owner else { throw PTTransferError.cancelled }
        let current = try await store.load(for: id)
        guard leases[id] == lease else { throw PTTransferError.cancelled }
        guard try await store.compareAndSwap(expected: current, replacement: nil, for: id) else {
            throw PTTransferError.invalidResumeData
        }
    }

    func terminal(for id: PTTransferID, owner: UUID) async throws {
        guard let lease = leases[id], lease.owner == owner else { return }
        let current = try await store.load(for: id)
        guard leases[id] == lease else { return }
        _ = try? await store.compareAndSwap(expected: current, replacement: nil, for: id)
        // Remove the lease after the compare-and-swap. A late save using the
        // old lease now fails its owner check and cannot resurrect data.
        if leases[id] == lease { leases[id] = nil }
    }

    private func logicalValue(_ stored: Data?, lease: Lease) -> Data? {
        guard let stored else { return nil }
        guard let envelope = try? JSONDecoder().decode(Envelope.self, from: stored) else {
            // Legacy raw bytes have no owner scope and must be replaced rather
            // than compared as if they belonged to the current generation.
            return nil
        }
        return envelope.owner == lease.owner && envelope.scope == lease.scope ? envelope.data : nil
    }
}

public actor PTTransferQueue: PTTransferService {
    private var tasks: [PTTransferID: Task<URL, Error>] = [:]
    // Every owner of an ID gets a generation. A waiter from an older
    // transaction must never clear or publish state for a newer one.
    private var transactionGenerations: [PTTransferID: UUID] = [:]
    // Durable resume ownership is separate from the in-memory transaction
    // generation. A resumed envelope may keep its owner across relaunches,
    // while every new operation still gets a fresh cancellation generation.
    private var resumeOwners: [PTTransferID: UUID] = [:]
    private var resumeScopes: [PTTransferID: String] = [:]
    private var downloadControllers: [PTTransferID: PTTransferDownloadController] = [:]
    private var states: [PTTransferID: PTTransferState] = [:]
    private var requests: [PTTransferID: PTTransferRequest] = [:]
    private var progress: [PTTransferID: PTTransferProgress] = [:]
    private var continuations: [UUID: AsyncStream<PTTransferEvent>.Continuation] = [:]
    private let resumeStore: PTTransferResumeStoreCoordinator?
    private var progressStartedAt: [PTTransferID: Date] = [:]
    private var lastEventStreamError: PTTransferEventStreamError?
    private let terminalResultCapacity = 256
    private var terminalResultOrder: [PTTransferID] = []
    private var waiterCounts: [PTTransferID: Int] = [:]
    private enum Completion: Sendable {
        case succeeded(URL)
        case failed(PTTransferError)

        func get() throws -> URL {
            switch self {
            case .succeeded(let url): return url
            case .failed(let error): throw error
            }
        }
    }
    private var terminalResults: [PTTransferID: Completion] = [:]

    public init(resumeStore: (any PTTransferResumeStore)? = nil) {
        self.resumeStore = resumeStore.map(PTTransferResumeStoreCoordinator.init)
    }

    public func enqueue(_ request: PTTransferRequest) async throws -> PTTransferID {
        if case .download = request.source {
            // English: Download destinations may be omitted so URLSession can own the temporary file.
            // Español: El destino de una descarga puede omitirse para que URLSession gestione el temporal.
            // 中文：下载可以不指定目标路径，让 URLSession 管理临时文件。
        } else if request.destination == nil {
            throw PTTransferError.invalidRequest
        }
        tasks[request.id]?.cancel()
        downloadControllers[request.id]?.cancel()
        let generation = UUID()
        transactionGenerations[request.id] = generation
        resumeScopes[request.id] = Self.resumeScope(for: request)
        resumeOwners[request.id] = await resumeStore?.begin(generation,
                                                            for: request.id,
                                                            scope: resumeScopes[request.id] ?? "request:\(request.id)",
                                                            adoptExisting: true) ?? generation
        guard transactionGenerations[request.id] == generation else {
            throw PTTransferError.cancelled
        }
        terminalResults[request.id] = nil
        terminalResultOrder.removeAll { $0 == request.id }
        requests[request.id] = request
        states[request.id] = .queued
        publish(.stateChanged(request.id, .queued))
        states[request.id] = .preparing
        publish(.stateChanged(request.id, .preparing))
        let task: Task<URL, Error>
        if case .download = request.source {
            if case .foreground = request.executionMode {
                task = makeForegroundDownloadTask(for: request, generation: generation)
            } else {
                let storedResumeData: Data?
                if let resumeStore {
                    storedResumeData = try? await resumeStore.load(for: request.id)
                    guard transactionGenerations[request.id] == generation else {
                        throw PTTransferError.cancelled
                    }
                } else {
                    storedResumeData = nil
                }
                let controller = PTTransferDownloadController(request: request,
                                                               resumeData: storedResumeData,
                                                               session: Self.makeSession(for: request.executionMode,
                                                                                         policy: request.policy)) { [weak self] written, completed, expected in
                    Task { await self?.updateProgress(id: request.id,
                                                      generation: generation,
                                                      written: written,
                                                      completed: completed,
                                                      expected: expected) }
                }
                downloadControllers[request.id] = controller
                controller.start()
                task = Task(priority: request.priority.taskPriority) { try await controller.value() }
            }
        } else {
            task = Task(priority: request.priority.taskPriority) { [request] in try await Self.perform(request) }
        }
        tasks[request.id] = task
        observe(task: task, id: request.id, generation: generation)
        states[request.id] = .running
        publish(.stateChanged(request.id, .running))
        let initial = PTTransferProgress(completed: 0, fraction: 0)
        progress[request.id] = initial
        publish(.progress(request.id, initial))
        return request.id
    }

    public func wait(for id: PTTransferID) async throws -> URL {
        if let terminal = terminalResults[id] {
            return try terminal.get()
        }
        guard let task = tasks[id], let generation = transactionGenerations[id] else {
            throw PTTransferError.destinationUnavailable
        }
        waiterCounts[id, default: 0] += 1
        defer {
            waiterCounts[id] = max(0, (waiterCounts[id] ?? 1) - 1)
            trimTerminalResults()
        }
        do {
            let url = try await task.value
            await finish(id: id, generation: generation, completion: .succeeded(url))
        } catch is CancellationError {
            await finish(id: id, generation: generation, completion: .failed(.cancelled))
        } catch {
            let transferError = error as? PTTransferError ?? .failed(String(describing: error))
            await finish(id: id, generation: generation, completion: .failed(transferError))
        }
        guard transactionGenerations[id] == generation else { throw PTTransferError.cancelled }
        guard let terminal = terminalResults[id] else {
            throw PTTransferError.failed("Transfer completed without a terminal result")
        }
        return try terminal.get()
    }

    public func cancel(_ id: PTTransferID) async {
        let previousTask = tasks[id]
        let previousController = downloadControllers[id]
        let generation = UUID()
        transactionGenerations[id] = generation
        let scope = resumeScopes[id] ?? requests[id].map { Self.resumeScope(for: $0) } ?? "request:\(id)"
        resumeScopes[id] = scope
        resumeOwners[id] = await resumeStore?.begin(generation,
                                                    for: id,
                                                    scope: scope,
                                                    adoptExisting: false) ?? generation
        guard transactionGenerations[id] == generation else { return }
        previousController?.cancel()
        previousTask?.cancel()
        guard transactionGenerations[id] == generation else { return }
        states[id] = .cancelled
        recordTerminal(.failed(.cancelled), for: id)
        if let resumeStore {
            _ = try? await resumeStore.terminal(for: id, owner: resumeOwners[id] ?? generation)
            guard transactionGenerations[id] == generation else { return }
        }
        resumeOwners[id] = nil
        tasks[id] = nil
        downloadControllers[id] = nil
        progressStartedAt[id] = nil
        publish(.stateChanged(id, .cancelled))
        trimTerminalResults()
    }

    public func pause(_ id: PTTransferID) async {
        guard tasks[id] != nil, states[id] == .running else { return }
        guard let generation = transactionGenerations[id] else { return }
        states[id] = .pausing
        publish(.stateChanged(id, .pausing))
        if let controller = downloadControllers[id] {
            if let data = await controller.pause() {
                guard transactionGenerations[id] == generation else { return }
                do {
                    if let resumeStore {
                        let expected = try? await resumeStore.load(for: id)
                        try await resumeStore.save(data,
                                                   expected: expected,
                                                   for: id,
                                                   owner: resumeOwners[id] ?? generation)
                    }
                } catch {
                    guard transactionGenerations[id] == generation else { return }
                    states[id] = .failed("Resume data persistence failed: \(error)")
                    publish(.stateChanged(id, states[id]!))
                    return
                }
                guard transactionGenerations[id] == generation else { return }
            } else {
                guard transactionGenerations[id] == generation else { return }
                do {
                    try await resumeStore?.remove(for: id, owner: resumeOwners[id] ?? generation)
                } catch {
                    guard transactionGenerations[id] == generation else { return }
                    states[id] = .failed("Resume data cleanup failed: \(error)")
                    publish(.stateChanged(id, states[id]!))
                    return
                }
                guard transactionGenerations[id] == generation else { return }
            }
        } else {
            tasks[id]?.cancel()
        }
        guard transactionGenerations[id] == generation else { return }
        states[id] = .paused
        publish(.stateChanged(id, .paused))
    }

    public func resume(_ id: PTTransferID) async throws {
        guard let request = requests[id], states[id] == .paused else { throw PTTransferError.invalidRequest }
        let generation = UUID()
        transactionGenerations[id] = generation
        let scope = resumeScopes[id] ?? Self.resumeScope(for: request)
        resumeScopes[id] = scope
        resumeOwners[id] = await resumeStore?.begin(generation,
                                                    for: id,
                                                    scope: scope,
                                                    adoptExisting: true) ?? generation
        guard transactionGenerations[id] == generation else {
            throw PTTransferError.cancelled
        }
        states[id] = .resuming
        publish(.stateChanged(id, .resuming))
        let task: Task<URL, Error>
        if let controller = downloadControllers[id] {
            controller.setProgressHandler { [weak self] written, completed, expected in
                Task { await self?.updateProgress(id: id,
                                                  generation: generation,
                                                  written: written,
                                                  completed: completed,
                                                  expected: expected) }
            }
            controller.resume()
            task = Task(priority: request.priority.taskPriority) { try await controller.value() }
        } else if case .download = request.source, case .foreground = request.executionMode {
            task = makeForegroundDownloadTask(for: request, generation: generation)
        } else {
            task = Task(priority: request.priority.taskPriority) { [request] in try await Self.perform(request) }
        }
        tasks[id] = task
        terminalResults[id] = nil
        terminalResultOrder.removeAll { $0 == id }
        observe(task: task, id: id, generation: generation)
        states[id] = .running
        publish(.stateChanged(id, .running))
    }

    public func pauseAll() async {
        for id in tasks.keys { await pause(id) }
    }

    public func resumeAll() async {
        for id in requests.keys where states[id] == .paused {
            try? await resume(id)
        }
    }

    public func cancelAll() async {
        for id in tasks.keys { await cancel(id) }
    }

    public func retry(_ id: PTTransferID) async throws {
        guard let request = requests[id], states[id].map({ if case .failed = $0 { true } else { false } }) == true else {
            throw PTTransferError.invalidRequest
        }
        let generation = UUID()
        transactionGenerations[id] = generation
        let scope = resumeScopes[id] ?? Self.resumeScope(for: request)
        resumeScopes[id] = scope
        resumeOwners[id] = await resumeStore?.begin(generation,
                                                    for: id,
                                                    scope: scope,
                                                    adoptExisting: true) ?? generation
        guard transactionGenerations[id] == generation else {
            throw PTTransferError.cancelled
        }
        states[id] = .retrying(attempt: 1)
        publish(.stateChanged(id, .retrying(attempt: 1)))
        let task: Task<URL, Error>
        if case .download = request.source, case .foreground = request.executionMode {
            task = makeForegroundDownloadTask(for: request, generation: generation)
        } else {
            task = Task(priority: request.priority.taskPriority) { [request] in try await Self.perform(request) }
        }
        tasks[id] = task
        terminalResults[id] = nil
        terminalResultOrder.removeAll { $0 == id }
        observe(task: task, id: id, generation: generation)
        states[id] = .running
        publish(.stateChanged(id, .running))
    }

    public func state(for id: PTTransferID) -> PTTransferState? { states[id] }

    public func snapshot(for id: PTTransferID) -> PTTransferSnapshot? {
        guard let request = requests[id], let state = states[id] else { return nil }
        return PTTransferSnapshot(request: request,
                                  state: state,
                                  progress: progress[id] ?? .init(completed: 0, fraction: 0))
    }

    public func runtimeSnapshot(for id: PTTransferID) -> PTTransferRuntimeSnapshot? {
        guard let state = states[id] else { return nil }
        return PTTransferRuntimeSnapshot(id: id,
                                         state: state,
                                         progress: progress[id] ?? .init(completed: 0, fraction: 0),
                                         canResume: state == .paused)
    }

    /// Releases retained terminal history once callers no longer need a result.
    /// Active tasks and waiters are never removed by this API.
    public func forgetFinished(_ id: PTTransferID) {
        guard tasks[id] == nil, waiterCounts[id, default: 0] == 0,
              terminalResults[id] != nil else { return }
        terminalResults[id] = nil
        terminalResultOrder.removeAll { $0 == id }
        requests[id] = nil
        states[id] = nil
        progress[id] = nil
        progressStartedAt[id] = nil
        transactionGenerations[id] = nil
        resumeOwners[id] = nil
        resumeScopes[id] = nil
    }

    private func observe(task: Task<URL, Error>,
                         id: PTTransferID,
                         generation: UUID) {
        Task { [weak self] in
            do {
                let url = try await task.value
                await self?.finish(id: id, generation: generation, completion: .succeeded(url))
            } catch is CancellationError {
                await self?.finish(id: id, generation: generation, completion: .failed(.cancelled))
            } catch let error as PTTransferError {
                await self?.finish(id: id, generation: generation, completion: .failed(error))
            } catch {
                await self?.finish(id: id,
                                  generation: generation,
                                  completion: .failed(.failed(String(describing: error))))
            }
        }
    }

    private func finish(id: PTTransferID,
                        generation: UUID,
                        completion: Completion) async {
        guard transactionGenerations[id] == generation,
              terminalResults[id] == nil else { return }
        if case .failed(.cancelled) = completion,
           states[id] == .pausing || states[id] == .paused {
            return
        }
        recordTerminal(completion, for: id)
        switch completion {
        case .succeeded(let url):
            states[id] = .completed(url)
            publish(.stateChanged(id, .completed(url)))
            let final = PTTransferProgress(completed: 1, fraction: 1)
            progress[id] = final
            publish(.progress(id, final))
        case .failed(let error):
            if error == .cancelled {
                states[id] = .cancelled
                publish(.stateChanged(id, .cancelled))
            } else {
                let message = String(describing: error)
                states[id] = .failed(message)
                publish(.stateChanged(id, .failed(message)))
            }
        }
        tasks[id] = nil
        downloadControllers[id] = nil
        progressStartedAt[id] = nil
        _ = try? await resumeStore?.terminal(for: id, owner: resumeOwners[id] ?? generation)
        resumeOwners[id] = nil
        trimTerminalResults()
    }

    private func recordTerminal(_ completion: Completion, for id: PTTransferID) {
        terminalResults[id] = completion
        terminalResultOrder.removeAll { $0 == id }
        terminalResultOrder.append(id)
    }

    private func trimTerminalResults() {
        guard terminalResultOrder.count > terminalResultCapacity else { return }
        // Keep the newest terminal results. A live waiter is always retained,
        // even when it temporarily takes the cache over the normal cap.
        let newest = Set(terminalResultOrder.suffix(terminalResultCapacity))
        let live = Set(terminalResultOrder.filter { waiterCounts[$0, default: 0] > 0 })
        let keep = newest.union(live)
        for id in terminalResultOrder where !keep.contains(id) {
            terminalResults[id] = nil
            requests[id] = nil
            states[id] = nil
            progress[id] = nil
            progressStartedAt[id] = nil
            transactionGenerations[id] = nil
            resumeOwners[id] = nil
            resumeScopes[id] = nil
        }
        terminalResultOrder.removeAll { !keep.contains($0) }
    }

    private static func resumeScope(for request: PTTransferRequest) -> String {
        if let explicit = request.resumeScope {
            return "explicit:" + digest(explicit)
        }
        var material: [String] = []
        switch request.source {
        case .download(let url): material.append("download:" + sanitizedURL(url))
        case .upload(let fileURL, let endpoint):
            material.append("upload:\(fileURL.standardizedFileURL.path):" + sanitizedURL(endpoint))
        case .uploadData(_, let endpoint): material.append("uploadData:" + sanitizedURL(endpoint))
        case .uploadMultipart(let parts, let endpoint):
            material.append("multipart:\(parts.map(\.name).joined(separator: ",")):" + sanitizedURL(endpoint))
        }
        material.append("destination:\(request.destination?.standardizedFileURL.path ?? "temporary")")
        material.append("checksum:\(request.checksum ?? "")")
        material.append("headers:\(request.headers.keys.sorted().joined(separator: ","))")
        return "derived:" + digest(material.joined(separator: "|"))
    }

    private static func sanitizedURL(_ url: URL) -> String {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return url.scheme ?? "unknown"
        }
        components.user = nil
        components.password = nil
        components.query = nil
        components.fragment = nil
        return components.string ?? url.scheme ?? "unknown"
    }

    private static func digest(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }


    private func updateProgress(id: PTTransferID,
                                generation: UUID,
                                written: Int64,
                                completed: Int64,
                                expected: Int64) {
        guard transactionGenerations[id] == generation else { return }
        let startedAt = progressStartedAt[id] ?? .now
        progressStartedAt[id] = startedAt
        let total = expected > 0 ? expected : nil
        let fraction = total.map { Double(completed) / Double($0) } ?? 0
        let elapsed = max(0.001, Date.now.timeIntervalSince(startedAt))
        let rate = Double(completed) / elapsed
        let remaining = total.flatMap { rate > 0 ? Duration.seconds(Double(max(0, $0 - completed)) / rate) : nil }
        let previous = progress[id]
        let monotonicCompleted = max(previous?.completed ?? 0, completed)
        let monotonicFraction = max(previous?.fraction ?? 0, fraction)
        let value = PTTransferProgress(completed: monotonicCompleted,
                                       total: total,
                                       fraction: monotonicFraction,
                                       bytesPerSecond: rate,
                                       estimatedRemaining: remaining)
        progress[id] = value
        publish(.progress(id, value))
        _ = written
    }

    private func updateProgress(id: PTTransferID, generation: UUID, snapshot: PTTransferProgress) {
        guard transactionGenerations[id] == generation else { return }
        progress[id] = snapshot
        publish(.progress(id, snapshot))
    }

    private func makeForegroundDownloadTask(for request: PTTransferRequest, generation: UUID) -> Task<URL, Error> {
        let queue = self
        return Task(priority: request.priority.taskPriority) {
            guard case .download(let url) = request.source,
                  let destination = request.destination else {
                throw PTTransferError.invalidRequest
            }
            return try await PTTransferFileDownloadService.shared.download(
                from: url,
                to: destination,
                headers: request.headers,
                allowsResume: request.allowsResume,
                checksum: request.checksum,
                retryPolicy: request.retryPolicy,
                policy: request.policy,
                configuration: request.downloadConfiguration,
                progress: { snapshot in
                    await queue.updateProgress(id: request.id, generation: generation, snapshot: snapshot)
                }
            )
        }
    }

    public func events() async -> AsyncStream<PTTransferEvent> {
        let id = UUID()
        lastEventStreamError = nil
        // Progress is a snapshot and can be reconstructed from runtimeSnapshot;
        // the bounded stream therefore uses newest-wins and exposes a named
        // terminal gap instead of silently finishing after an overflow.
        return AsyncStream(bufferingPolicy: .bufferingNewest(256)) { continuation in
            continuations[id] = continuation
            continuation.onTermination = { @Sendable [weak self] _ in
                Task { await self?.removeContinuation(id) }
            }
        }
    }

    public func eventStreamError() -> PTTransferEventStreamError? {
        lastEventStreamError
    }

    private func publish(_ event: PTTransferEvent) {
        var terminated: [UUID] = []
        for (id, continuation) in continuations {
            if case .dropped = continuation.yield(event) {
                // Progress may be coalesced by the caller through runtimeSnapshot,
                // but an event gap must still be observable. End this subscription
                // and expose a named stream error; the transfer terminal result
                // remains queryable independently of this subscription.
                lastEventStreamError = .gap
                continuation.finish()
                terminated.append(id)
            }
        }
        terminated.forEach { continuations[$0] = nil }
    }
    private func removeContinuation(_ id: UUID) { continuations[id] = nil }

    private static func perform(_ request: PTTransferRequest) async throws -> URL {
        var attempt = 0
        while true {
            do {
                return try await performOnce(request)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                if isUpload(request), !hasIdempotencyKey(request) {
                    // The server may have accepted the body before the client
                    // observed the failure; unsafe uploads are never replayed.
                    throw error
                }
                attempt += 1
                guard attempt < request.retryPolicy.maxAttempts else { throw error }
                let exponent = min(max(0, attempt > 1 ? attempt - 1 : 0), 30)
                let multiplier = pow(2, Double(exponent))
                let base = seconds(request.retryPolicy.baseDelay) * multiplier
                let delay = min(max(0, base.isFinite ? base : seconds(request.retryPolicy.maxDelay)),
                                seconds(request.retryPolicy.maxDelay),
                                PTTransferRetryPolicy.maximumSupportedDelay)
                try await Task.sleep(for: .seconds(delay))
            }
        }
    }

    private static func performOnce(_ request: PTTransferRequest) async throws -> URL {
        let session = makeSession(for: request.executionMode, policy: request.policy)
        let output: URL
        switch request.source {
        case .download(let url):
            guard let destination = request.destination else { throw PTTransferError.destinationUnavailable }
            output = try await PTTransferFileDownloadService.shared.download(
                from: url,
                to: destination,
                headers: request.headers,
                allowsResume: request.allowsResume,
                checksum: request.checksum,
                retryPolicy: request.retryPolicy,
                policy: request.policy,
                configuration: request.downloadConfiguration
            )
        case .upload(let fileURL, let endpoint):
            var uploadRequest = URLRequest(url: endpoint)
            uploadRequest.httpMethod = "POST"
            request.headers.forEach { key, value in
                uploadRequest.setValue(value, forHTTPHeaderField: key)
            }
            let (_, response) = try await session.upload(for: uploadRequest, fromFile: fileURL)
            try validateUploadResponse(response)
            guard let destination = request.destination else { throw PTTransferError.destinationUnavailable }
            output = destination
        case .uploadData(let data, let endpoint):
            var uploadRequest = URLRequest(url: endpoint)
            uploadRequest.httpMethod = "POST"
            request.headers.forEach { key, value in
                uploadRequest.setValue(value, forHTTPHeaderField: key)
            }
            let (_, response) = try await session.upload(for: uploadRequest, from: data)
            try validateUploadResponse(response)
            guard let destination = request.destination else { throw PTTransferError.destinationUnavailable }
            try data.write(to: destination, options: .atomic)
            output = destination
        case .uploadMultipart(let parts, let endpoint):
            var uploadRequest = URLRequest(url: endpoint)
            uploadRequest.httpMethod = "POST"
            let boundary = "PTools-\(UUID().uuidString)"
            request.headers.forEach { key, value in
                uploadRequest.setValue(value, forHTTPHeaderField: key)
            }
            // The generated boundary is part of the body contract and must win
            // over a caller-provided generic Content-Type value.
            uploadRequest.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
            let body = multipartBody(parts: parts, boundary: boundary)
            let (_, response) = try await session.upload(for: uploadRequest, from: body)
            try validateUploadResponse(response)
            guard let destination = request.destination else { throw PTTransferError.destinationUnavailable }
            try body.write(to: destination, options: .atomic)
            output = destination
        }
        if let checksum = request.checksum {
            let sourceURL: URL
            if case .upload(fileURL: let fileURL, endpoint: _) = request.source { sourceURL = fileURL }
            else { sourceURL = output }
            let calculated = try streamingChecksum(for: sourceURL)
            guard calculated.caseInsensitiveCompare(checksum) == .orderedSame else {
                throw PTTransferError.checksumMismatch
            }
        }
        return output
    }

    // English: Apply network and Low Data Mode policy at session construction time.
    // Español: Aplica la política de red y Low Data Mode al crear la sesión.
    // 中文：在创建 URLSession 时一次性应用网络和低数据模式策略。
    static func makeSession(for mode: PTTransferExecutionMode,
                            policy: PTTransferPolicy) -> URLSession {
        #if os(iOS)
        if case .background(let identifier) = mode {
            let configuration = PTBackgroundTransferCapability(identifier: identifier).makeConfiguration()
            configuration.allowsCellularAccess = policy.allowsCellular
            configuration.waitsForConnectivity = policy.waitsForConnectivity
            if #available(iOS 13.0, *) {
                configuration.allowsExpensiveNetworkAccess = policy.allowsExpensiveNetwork
                configuration.allowsConstrainedNetworkAccess = policy.allowsConstrainedNetwork
            }
            return URLSession(configuration: configuration)
        }
        #endif
        let configuration = URLSessionConfiguration.default
        configuration.allowsCellularAccess = policy.allowsCellular
        configuration.waitsForConnectivity = policy.waitsForConnectivity
        if #available(iOS 13.0, macOS 10.15, *) {
            configuration.allowsExpensiveNetworkAccess = policy.allowsExpensiveNetwork
            configuration.allowsConstrainedNetworkAccess = policy.allowsConstrainedNetwork
        }
        return URLSession(configuration: configuration)
    }

    private static func streamingChecksum(for url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = try handle.read(upToCount: 64 * 1024) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func multipartBody(parts: [PTTransferMultipartPart], boundary: String) -> Data {
        var body = Data()
        for part in parts {
            body.append(Data("--\(boundary)\r\n".utf8))
            var disposition = "Content-Disposition: form-data; name=\"\(part.name)\""
            if let filename = part.filename { disposition += "; filename=\"\(filename)\"" }
            body.append(Data("\(disposition)\r\n".utf8))
            if let contentType = part.contentType { body.append(Data("Content-Type: \(contentType)\r\n".utf8)) }
            body.append(Data("\r\n".utf8))
            body.append(part.data)
            body.append(Data("\r\n".utf8))
        }
        body.append(Data("--\(boundary)--\r\n".utf8))
        return body
    }

    private static func isUpload(_ request: PTTransferRequest) -> Bool {
        switch request.source {
        case .upload, .uploadData, .uploadMultipart: return true
        case .download: return false
        }
    }

    private static func hasIdempotencyKey(_ request: PTTransferRequest) -> Bool {
        request.headers.contains { key, value in
            key.caseInsensitiveCompare("Idempotency-Key") == .orderedSame && !value.isEmpty
        }
    }

    private static func validateUploadResponse(_ response: URLResponse) throws {
        guard let response = response as? HTTPURLResponse,
              (200..<300).contains(response.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            throw PTTransferError.failed("Upload HTTP status \(code)")
        }
    }

    private static func seconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1_000_000_000_000_000_000
    }
}

private extension PTTransferPriority {
    var taskPriority: TaskPriority {
        switch self {
        case .low: return .low
        case .normal: return .medium
        case .high: return .high
        }
    }
}
