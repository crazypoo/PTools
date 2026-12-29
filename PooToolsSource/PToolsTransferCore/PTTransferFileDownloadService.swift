// English: Foundation-only file downloading is the single foreground executor for Network and media caches.
// Español: La descarga de archivos basada solo en Foundation es el único ejecutor de primer plano para Network y las cachés multimedia.
// 中文：仅依赖 Foundation 的文件下载器是 Network 与媒体缓存共用的前台唯一执行器。

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if canImport(CryptoKit)
import CryptoKit
#endif

public typealias PTTransferProgressHandler = @Sendable (PTTransferProgress) async -> Void

public struct PTTransferDownloadResult: Sendable, Equatable {
    public let fileURL: URL
    public let statusCode: Int?
    public let headers: [String: String]

    public init(fileURL: URL,
                statusCode: Int? = nil,
                headers: [String: String] = [:]) {
        self.fileURL = fileURL
        self.statusCode = statusCode
        self.headers = headers
    }
}

/// The shared foreground file executor. Each subscriber owns cancellation independently.
/// El ejecutor compartido de archivos en primer plano. Cada suscriptor posee su propia cancelación.
/// 共享的前台文件执行器，每个订阅者独立拥有取消权。
public actor PTTransferFileDownloadService {
    public static let shared = PTTransferFileDownloadService()

    private struct DownloadKey: Hashable, Sendable {
        let source: URL
        let destination: URL
        let headers: [String: String]
        let allowsResume: Bool
        let checksum: String?
        let retryPolicy: PTTransferRetryPolicy
        let policy: PTTransferPolicy
        let configuration: PTTransferDownloadConfiguration
    }

    private struct ActiveDownload {
        let task: Task<PTTransferDownloadResult, Error>
        var subscribers: [UUID: PTTransferProgressHandler]
    }

    private struct HTTPStatusError: Error, Sendable {
        let statusCode: Int
    }

    private var activeDownloads: [DownloadKey: ActiveDownload] = [:]
    // A destination may be shared only by identical requests that join the
    // same active task. Different source/header scopes must fail before they
    // can touch the common .part/.meta pair.
    private var destinationLeases: [String: DownloadKey] = [:]
    private let concurrencyLimiter = PTTransferConcurrencyLimiter()

    public init() {}

    public func download(from sourceURL: URL,
                         to destinationURL: URL,
                         headers: [String: String] = [:],
                         allowsResume: Bool = true,
                         checksum: String? = nil,
                         retryPolicy: PTTransferRetryPolicy = .init(),
                         policy: PTTransferPolicy = .init(),
                         configuration: PTTransferDownloadConfiguration = .init(),
                         progress: PTTransferProgressHandler? = nil) async throws -> URL {
        try await downloadResult(from: sourceURL,
                                 to: destinationURL,
                                 headers: headers,
                                 allowsResume: allowsResume,
                                 checksum: checksum,
                                 retryPolicy: retryPolicy,
                                 policy: policy,
                                 configuration: configuration,
                                 progress: progress).fileURL
    }

    public func downloadResult(from sourceURL: URL,
                               to destinationURL: URL,
                               headers: [String: String] = [:],
                               allowsResume: Bool = true,
                               checksum: String? = nil,
                               retryPolicy: PTTransferRetryPolicy = .init(),
                               policy: PTTransferPolicy = .init(),
                               configuration: PTTransferDownloadConfiguration = .init(),
                               progress: PTTransferProgressHandler? = nil) async throws -> PTTransferDownloadResult {
        guard sourceURL.scheme != nil, !destinationURL.path.isEmpty else {
            throw PTTransferError.invalidRequest
        }

        let key = DownloadKey(source: sourceURL,
                              destination: destinationURL,
                              headers: headers,
                              allowsResume: allowsResume,
                              checksum: checksum,
                              retryPolicy: retryPolicy,
                              policy: policy,
                              configuration: configuration)
        let subscriberID = UUID()
        let handler = progress ?? { _ in }
        let task: Task<PTTransferDownloadResult, Error>

        if var active = activeDownloads[key] {
            active.subscribers[subscriberID] = handler
            activeDownloads[key] = active
            task = active.task
        } else {
            let destinationKey = destinationURL.standardizedFileURL.path
            if let existing = destinationLeases[destinationKey], existing != key {
                throw PTTransferError.destinationUnavailable
            }
            destinationLeases[destinationKey] = key
            let request = PTTransferRequest(source: .download(sourceURL),
                                            destination: destinationURL,
                                            checksum: checksum,
                                            executionMode: .foreground,
                                            retryPolicy: retryPolicy,
                                            policy: policy,
                                            headers: headers,
                                            allowsResume: allowsResume,
                                            downloadConfiguration: configuration)
            let service = self
            let concurrencyLimiter = self.concurrencyLimiter
            task = Task(priority: .utility) { [service, concurrencyLimiter] in
                let permit = try await concurrencyLimiter.acquire(maxConcurrent: request.policy.maxConcurrent)
                do {
                    let result = try await Self.perform(request: request) { snapshot in
                        await service.publish(snapshot, for: key)
                    }
                    await concurrencyLimiter.release(permit)
                    return result
                } catch {
                    await concurrencyLimiter.release(permit)
                    throw error
                }
            }
            activeDownloads[key] = ActiveDownload(task: task,
                                                  subscribers: [subscriberID: handler])
        }

        let initial = PTTransferProgress(completed: 0, fraction: 0)
        Task { await handler(initial) }

        do {
            let result = try await Self.waitForResult(task)
            removeSubscriber(subscriberID, from: key)
            return result
        } catch {
            removeSubscriber(subscriberID, from: key)
            throw error
        }
    }

    private func publish(_ progress: PTTransferProgress, for key: DownloadKey) {
        let handlers = activeDownloads[key].map { Array($0.subscribers.values) } ?? []
        for handler in handlers {
            Task { await handler(progress) }
        }
    }

    private func removeSubscriber(_ id: UUID, from key: DownloadKey) {
        guard var active = activeDownloads[key] else { return }
        active.subscribers[id] = nil
        if active.subscribers.isEmpty {
            active.task.cancel()
            activeDownloads[key] = nil
            let destinationKey = key.destination.standardizedFileURL.path
            if destinationLeases[destinationKey] == key {
                destinationLeases[destinationKey] = nil
            }
        } else {
            activeDownloads[key] = active
        }
    }

    private static func waitForResult(_ task: Task<PTTransferDownloadResult, Error>) async throws -> PTTransferDownloadResult {
        let cancellationSignal = PTTransferCancellationSignal()
        return try await withThrowingTaskGroup(of: PTTransferDownloadResult.self) { group in
            group.addTask { try await task.value }
            group.addTask {
                try await withTaskCancellationHandler(operation: {
                    try await cancellationSignal.wait()
                    throw CancellationError()
                }, onCancel: {
                    Task { await cancellationSignal.cancel() }
                })
            }
            defer {
                group.cancelAll()
                Task { await cancellationSignal.cancel() }
            }
            guard let result = try await group.next() else {
                throw PTTransferError.destinationUnavailable
            }
            return result
        }
    }

    private static func perform(request: PTTransferRequest,
                                progress: @escaping PTTransferProgressHandler) async throws -> PTTransferDownloadResult {
        guard case .download = request.source, let destination = request.destination else {
            throw PTTransferError.invalidRequest
        }

        var attempt = 0
        while true {
            do {
                return try await performOnce(request: request,
                                             destination: destination,
                                             progress: progress)
            } catch is CancellationError {
                throw CancellationError()
            } catch let error as HTTPStatusError {
                guard isRetryableStatus(error.statusCode), attempt + 1 < request.retryPolicy.maxAttempts else {
                    throw PTTransferError.failed("HTTP status \(error.statusCode)")
                }
                attempt += 1
                try await sleepBeforeRetry(attempt: attempt, policy: request.retryPolicy)
            } catch {
                guard isRetryable(error), attempt + 1 < request.retryPolicy.maxAttempts else {
                    throw error
                }
                attempt += 1
                try await sleepBeforeRetry(attempt: attempt, policy: request.retryPolicy)
            }
        }
    }

    private static func performOnce(request: PTTransferRequest,
                                    destination: URL,
                                    progress: @escaping PTTransferProgressHandler) async throws -> PTTransferDownloadResult {
        guard case .download(let sourceURL) = request.source else {
            throw PTTransferError.invalidRequest
        }

        let fileManager = FileManager.default
        let directory = destination.deletingLastPathComponent()
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

        let temporaryURL: URL
        if request.allowsResume {
            temporaryURL = destination.appendingPathExtension("part")
        } else {
            temporaryURL = directory.appendingPathComponent(".\(destination.lastPathComponent).\(UUID().uuidString).pt-download")
        }

        let metadataURL = temporaryURL.appendingPathExtension("meta")
        let ownerMetadata = ResumeMetadata(source: sourceURL.absoluteString,
                                           destination: destination.standardizedFileURL.path,
                                           ownerDigest: ownerDigest(source: sourceURL,
                                                                    destination: destination,
                                                                    headers: request.headers),
                                           etag: nil)
        var storedResumeMetadata: ResumeMetadata?
        if request.allowsResume,
           fileManager.fileExists(atPath: temporaryURL.path) {
            let matchesOwner: Bool = {
                guard let data = try? Data(contentsOf: metadataURL),
                      let metadata = try? JSONDecoder().decode(ResumeMetadata.self, from: data) else {
                    return false
                }
                storedResumeMetadata = metadata
                return metadata.source == ownerMetadata.source &&
                    metadata.destination == ownerMetadata.destination &&
                    metadata.ownerDigest == ownerMetadata.ownerDigest
            }()
            if !matchesOwner {
                // Never append an unowned .part file to a new URL or account.
                try? fileManager.removeItem(at: temporaryURL)
                try? fileManager.removeItem(at: metadataURL)
                storedResumeMetadata = nil
            }
        }

        if !fileManager.fileExists(atPath: temporaryURL.path) {
            guard fileManager.createFile(atPath: temporaryURL.path, contents: nil) else {
                throw PTTransferError.destinationUnavailable
            }
        }

        var existingBytes: Int64 = 0
        if request.allowsResume,
           let attributes = try? fileManager.attributesOfItem(atPath: temporaryURL.path),
           let size = attributes[.size] as? NSNumber {
            existingBytes = max(0, size.int64Value)
        }

        defer {
            if !request.allowsResume || Task.isCancelled {
                try? fileManager.removeItem(at: temporaryURL)
                try? fileManager.removeItem(at: metadataURL)
            }
        }

        if request.allowsResume {
            try? writeResumeMetadata(ownerMetadata, to: metadataURL)
        }

        var urlRequest = URLRequest(url: sourceURL)
        request.headers.forEach { key, value in
            urlRequest.setValue(value, forHTTPHeaderField: key)
        }
        if existingBytes > 0 {
            urlRequest.setValue("bytes=\(existingBytes)-", forHTTPHeaderField: "Range")
            if let etag = storedResumeMetadata?.etag,
               !etag.isEmpty {
                urlRequest.setValue(etag, forHTTPHeaderField: "If-Range")
            }
        }

        let sessionConfiguration = URLSessionConfiguration.default
        sessionConfiguration.timeoutIntervalForRequest = request.downloadConfiguration.requestTimeout
        sessionConfiguration.timeoutIntervalForResource = request.downloadConfiguration.resourceTimeout
        sessionConfiguration.waitsForConnectivity = request.policy.waitsForConnectivity
        sessionConfiguration.allowsCellularAccess = request.policy.allowsCellular
        if #available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *) {
            sessionConfiguration.allowsExpensiveNetworkAccess = request.policy.allowsExpensiveNetwork
            sessionConfiguration.allowsConstrainedNetworkAccess = request.policy.allowsConstrainedNetwork
        }
        let session = URLSession(configuration: sessionConfiguration)
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(for: urlRequest)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw HTTPStatusError(statusCode: 0)
        }
        if httpResponse.statusCode == 416, existingBytes > 0 {
            try? fileManager.removeItem(at: temporaryURL)
            try? fileManager.removeItem(at: metadataURL)
            throw PTTransferError.invalidResumeData
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
            throw HTTPStatusError(statusCode: statusCode)
        }

        let shouldAppend: Bool
        if existingBytes > 0, httpResponse.statusCode == 206 {
            guard Self.partialResponseIsCompatible(httpResponse,
                                                   existingBytes: existingBytes,
                                                   previousETag: storedResumeMetadata?.etag) else {
                try? fileManager.removeItem(at: temporaryURL)
                try? fileManager.removeItem(at: metadataURL)
                throw PTTransferError.invalidResumeData
            }
            shouldAppend = true
        } else if existingBytes > 0, httpResponse.statusCode == 200 {
            shouldAppend = false
        } else if existingBytes == 0, httpResponse.statusCode == 200 {
            shouldAppend = false
        } else {
            try? fileManager.removeItem(at: temporaryURL)
            try? fileManager.removeItem(at: metadataURL)
            throw PTTransferError.invalidResumeData
        }
        if existingBytes > 0 && !shouldAppend {
            existingBytes = 0
            try fileManager.removeItem(at: temporaryURL)
            guard fileManager.createFile(atPath: temporaryURL.path, contents: nil) else {
                throw PTTransferError.destinationUnavailable
            }
            try? fileManager.removeItem(at: metadataURL)
            if request.allowsResume { try? writeResumeMetadata(ownerMetadata, to: metadataURL) }
        }

        if request.allowsResume {
            try? writeResumeMetadata(ResumeMetadata(source: ownerMetadata.source,
                                                     destination: ownerMetadata.destination,
                                                     ownerDigest: ownerMetadata.ownerDigest,
                                                     etag: httpResponse.value(forHTTPHeaderField: "ETag")),
                                     to: metadataURL)
        }

        let contentLength = max(0, response.expectedContentLength)
        let totalBytes = shouldAppend ? existingBytes + contentLength : contentLength
        let fileHandle = try FileHandle(forWritingTo: temporaryURL)
        var isClosed = false
        defer {
            if !isClosed { try? fileHandle.close() }
        }
        if shouldAppend { try fileHandle.seekToEnd() }
        else { try fileHandle.truncate(atOffset: 0) }

        var receivedBytes = shouldAppend ? existingBytes : 0
        var buffer = Data()
        buffer.reserveCapacity(64 * 1024)
        var lastProgressAt = -Double.infinity
        var lastFraction = shouldAppend && totalBytes > 0 ? Double(receivedBytes) / Double(totalBytes) : 0

        for try await byte in bytes {
            try Task.checkCancellation()
            buffer.append(byte)
            if buffer.count >= 64 * 1024 {
                try fileHandle.write(contentsOf: buffer)
                receivedBytes += Int64(buffer.count)
                buffer.removeAll(keepingCapacity: true)
                let now = ProcessInfo.processInfo.systemUptime
                if now - lastProgressAt >= 0.1 {
                    let fraction = totalBytes > 0 ? max(lastFraction, Double(receivedBytes) / Double(totalBytes)) : lastFraction
                    lastFraction = min(1, fraction)
                    await progress(.init(completed: receivedBytes,
                                         total: totalBytes > 0 ? totalBytes : nil,
                                         fraction: lastFraction))
                    lastProgressAt = now
                }
            }
        }

        if !buffer.isEmpty {
            try fileHandle.write(contentsOf: buffer)
            receivedBytes += Int64(buffer.count)
        }
        try fileHandle.close()
        isClosed = true

        if shouldAppend {
            let total = httpResponse.value(forHTTPHeaderField: "Content-Range")?
                .split(separator: "/", maxSplits: 1)
                .last
                .flatMap { Int64($0) }
            guard let total, receivedBytes == total else {
                try? fileManager.removeItem(at: temporaryURL)
                try? fileManager.removeItem(at: metadataURL)
                throw PTTransferError.invalidResumeData
            }
        }
        guard receivedBytes > 0 else { throw URLError(.zeroByteResource) }
        if let checksum = request.checksum, !checksum.isEmpty {
            guard try streamingChecksum(for: temporaryURL).caseInsensitiveCompare(checksum) == .orderedSame else {
                throw PTTransferError.checksumMismatch
            }
        }
        if fileManager.fileExists(atPath: destination.path) {
            _ = try fileManager.replaceItemAt(destination, withItemAt: temporaryURL)
        } else {
            try fileManager.moveItem(at: temporaryURL, to: destination)
        }
        try? fileManager.removeItem(at: metadataURL)
        await progress(.init(completed: receivedBytes,
                             total: totalBytes > 0 ? totalBytes : receivedBytes,
                             fraction: 1))

        let headers = httpResponse.allHeaderFields.reduce(into: [String: String]()) { result, entry in
            guard let key = entry.key as? String else { return }
            result[key] = String(describing: entry.value)
        }
        return PTTransferDownloadResult(fileURL: destination,
                                        statusCode: httpResponse.statusCode,
                                        headers: headers)
    }

    private static func sleepBeforeRetry(attempt: Int,
                                         policy: PTTransferRetryPolicy) async throws {
        let exponent = min(max(0, attempt > 1 ? attempt - 1 : 0), 30)
        let multiplier = pow(2, Double(exponent))
        let base = seconds(policy.baseDelay) * multiplier
        let delay = min(max(0, base.isFinite ? base : seconds(policy.maxDelay)),
                        seconds(policy.maxDelay),
                        PTTransferRetryPolicy.maximumSupportedDelay)
        try await Task.sleep(for: .seconds(delay))
    }

    private static func isRetryable(_ error: Error) -> Bool {
        guard let urlError = error as? URLError else { return false }
        switch urlError.code {
        case .timedOut, .cannotConnectToHost, .networkConnectionLost, .notConnectedToInternet,
             .dnsLookupFailed, .cannotFindHost, .resourceUnavailable:
            return true
        default:
            return false
        }
    }

    private static func isRetryableStatus(_ statusCode: Int) -> Bool {
        statusCode == 408 || statusCode == 429 || (500..<600).contains(statusCode)
    }

    private static func seconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1_000_000_000_000_000_000
    }

    private struct ResumeMetadata: Codable, Sendable {
        let source: String
        let destination: String
        let ownerDigest: String
        let etag: String?
    }

    private static func ownerDigest(source: URL,
                                    destination: URL,
                                    headers: [String: String]) -> String {
        let excluded = Set(["range", "if-range", "date", "x-request-nonce"])
        let headerMaterial = headers
            .filter { !excluded.contains($0.key.lowercased()) }
            .map { "\($0.key.lowercased())=\($0.value)" }
            .sorted()
            .joined(separator: "\n")
        let material = [source.absoluteString, destination.standardizedFileURL.path, headerMaterial]
            .joined(separator: "\0")
#if canImport(CryptoKit)
        return SHA256.hash(data: Data(material.utf8)).map { String(format: "%02x", $0) }.joined()
#else
        var hash: UInt64 = 14695981039346656037
        for byte in material.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1099511628211
        }
        return String(format: "%016llx", hash)
#endif
    }

    private static func partialResponseIsCompatible(_ response: HTTPURLResponse,
                                                    existingBytes: Int64,
                                                    previousETag: String?) -> Bool {
        guard let previousETag, !previousETag.isEmpty,
              let contentRange = response.value(forHTTPHeaderField: "Content-Range") else { return false }
        let parts = contentRange.split(separator: "/", maxSplits: 1).map(String.init)
        guard parts.count == 2, parts[0].hasPrefix("bytes ") else { return false }
        let range = parts[0].dropFirst("bytes ".count).split(separator: "-", maxSplits: 1).map(String.init)
        guard range.count == 2,
              let start = Int64(range[0]),
              let end = Int64(range[1]),
              let total = Int64(parts[1]),
              start == existingBytes,
              end >= start,
              total > end,
              end + 1 == total,
              response.expectedContentLength < 0 || response.expectedContentLength == end - start + 1,
              let responseETag = response.value(forHTTPHeaderField: "ETag"),
              responseETag == previousETag else {
            return false
        }
        return true
    }

    private static func writeResumeMetadata(_ metadata: ResumeMetadata, to url: URL) throws {
        try JSONEncoder().encode(metadata).write(to: url, options: [.atomic])
    }

    private static func streamingChecksum(for url: URL) throws -> String {
        #if canImport(CryptoKit)
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = try handle.read(upToCount: 64 * 1024) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
        #else
        throw PTTransferError.failed("SHA-256 is unavailable on this platform")
        #endif
    }
}

// English: Limit concurrent foreground downloads without blocking an actor or a URLSession worker.
// Español: Limita las descargas de primer plano sin bloquear un actor ni un trabajador de URLSession.
// 中文：限制前台下载并发数，同时不阻塞 actor 或 URLSession 工作线程。
private actor PTTransferConcurrencyLimiter {
    private var activeLimits: [UUID: Int] = [:]

    func acquire(maxConcurrent: Int) async throws -> UUID {
        let requestedLimit = max(1, maxConcurrent)
        while true {
            try Task.checkCancellation()
            let effectiveLimit = activeLimits.values.reduce(requestedLimit, min)
            if activeLimits.count < effectiveLimit {
                let permit = UUID()
                activeLimits[permit] = requestedLimit
                return permit
            }
            try await Task.sleep(for: .milliseconds(50))
        }
    }

    func release(_ permit: UUID) {
        activeLimits[permit] = nil
    }
}

// English: AsyncStream avoids a Swift compiler diagnostic failure in the cancellation continuation.
// Español: AsyncStream evita un fallo de diagnóstico del compilador Swift en la continuación de cancelación.
// 中文：使用 AsyncStream 避免 Swift 编译器在取消 continuation 闭包上的诊断失败。
private actor PTTransferCancellationSignal {
    private let stream: AsyncStream<Void>
    private let continuation: AsyncStream<Void>.Continuation
    private var isCancelled = false

    init() {
        let channel = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        stream = channel.stream
        continuation = channel.continuation
    }

    func wait() async throws {
        if isCancelled {
            throw CancellationError()
        }
        for await _ in stream {
            throw CancellationError()
        }
        throw CancellationError()
    }

    func cancel() {
        guard !isCancelled else { return }
        isCancelled = true
        continuation.yield(())
        continuation.finish()
    }
}
