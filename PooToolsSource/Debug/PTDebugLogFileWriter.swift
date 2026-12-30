import Foundation
#if canImport(Darwin)
import Darwin
#endif

/// Owns Debug log files on a private serial queue.  The writer is deliberately
/// independent from LocalConsole so a visible console cannot block on disk I/O.
final class PTDebugLogFileWriter: @unchecked Sendable {
    static let shared = PTDebugLogFileWriter()

    private let queue = DispatchQueue(label: "com.pootools.debug.log-writer", qos: .utility)
    private let stateLock = NSLock()
    private var generation: UInt64 = 0
    private var isOpen = false
    private var pendingBytes: UInt64 = 0
    private var droppedBytes: UInt64 = 0
    private var budgetRevision: UInt64 = 0

    private var fileURL: URL?
    private var fileHandle: FileHandle?
    private var fileSize: UInt64 = 0

    private let maximumFileSize: UInt64 = 5 * 1024 * 1024
    private var maximumRetainedBytes: UInt64 = 1_000_000
    private let maximumRotatedFiles = 3
    private let retentionInterval: TimeInterval = 7 * 24 * 60 * 60
    private var maximumQueuedBytes: UInt64 = 256 * 1024
    private let maximumWriteChunkSize = 16 * 1024

    private init() {}

    func begin(fileURL: URL) -> UInt64 {
        let nextGeneration: UInt64 = stateLock.withLock {
            generation &+= 1
            isOpen = true
            pendingBytes = 0
            return generation
        }
        // Opening/rotating a log file is disk I/O. Keep the caller (usually
        // MainActor) non-blocking; queue ordering still places this before
        // later append/end commands.
        queue.async { [weak self] in
            guard let self else { return }
            let isCurrent = self.stateLock.withLock {
                self.isOpen && self.generation == nextGeneration
            }
            guard isCurrent else { return }
            self.closeFile()
            self.fileURL = fileURL.standardizedFileURL
            self.prepareDirectory(for: fileURL)
            self.removeExpiredRotations(for: fileURL)
            self.openFile(at: fileURL)
        }
        return nextGeneration
    }

    func currentGeneration() -> UInt64? {
        stateLock.withLock { isOpen ? generation : nil }
    }

    var droppedByteCount: UInt64 {
        stateLock.withLock { droppedBytes }
    }

    /// Binds the typed Debug environment budget to the actual writer. The
    /// queue remains the only owner of disk I/O; this method only updates the
    /// bounded policy and schedules a trim.
    func updateBudget(maximumBytes: Int, revision: UInt64 = 0) {
        let budget = UInt64(min(max(16_384, maximumBytes), 16_000_000))
        let acceptedRevision = stateLock.withLock { () -> UInt64? in
            guard revision >= budgetRevision else { return nil }
            budgetRevision = revision
            maximumRetainedBytes = budget
            maximumQueuedBytes = min(256 * 1024, budget)
            return revision
        }
        guard let acceptedRevision else { return }
        queue.async { [weak self] in
            guard let self,
                  self.stateLock.withLock({ self.budgetRevision == acceptedRevision }),
                  let fileURL = self.fileURL else { return }
            self.trimRotations(for: fileURL)
        }
    }

    /// Appends only to the exact open generation.  There is intentionally no
    /// nil-generation overload: a caller that did not opt into a file session
    /// must not persist bytes accidentally into another owner's writer.
    func append(_ data: Data, generation expectedGeneration: UInt64) {
        guard !data.isEmpty else { return }
        let accepted = stateLock.withLock {
            guard isOpen else { return false }
            guard expectedGeneration == generation else { return false }
            let incoming = UInt64(data.count)
            let (projected, overflow) = pendingBytes.addingReportingOverflow(incoming)
            guard !overflow, projected <= maximumQueuedBytes else {
                droppedBytes &+= incoming
                return false
            }
            pendingBytes = projected
            return true
        }
        guard accepted else { return }
        queue.async { [weak self] in
            guard let self else { return }
            defer {
                self.stateLock.withLock {
                    let count = UInt64(data.count)
                    self.pendingBytes = self.pendingBytes >= count ? self.pendingBytes - count : 0
                }
            }
            let stillOpen = self.stateLock.withLock {
                guard self.isOpen else { return false }
                return expectedGeneration == self.generation
            }
            guard stillOpen else { return }
            self.write(data)
        }
    }

    func end(generation expectedGeneration: UInt64? = nil) {
        let shouldClose = stateLock.withLock {
            guard isOpen else { return false }
            if let expectedGeneration, expectedGeneration != generation { return false }
            isOpen = false
            generation &+= 1
            return true
        }
        guard shouldClose else { return }
        // Do not synchronously wait for pending disk work on MainActor. Any
        // queued append checks isOpen/generation before writing, and this
        // close command remains ordered ahead of a later begin command.
        queue.async { [weak self] in
            guard let self else { return }
            self.closeFile()
            self.fileURL = nil
            self.fileSize = 0
        }
    }

    private func prepareDirectory(for url: URL) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
    }

    private func openFile(at url: URL) {
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: nil)
        }
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let value = attributes[.size] as? NSNumber else {
            return
        }
        fileSize = value.uint64Value
        let fileLimit = currentFileLimit()
        if fileSize > fileLimit {
            truncateCurrentFile(to: fileLimit)
        }
        if fileSize >= fileLimit {
            closeFile()
            rotateCurrentFile()
            FileManager.default.createFile(atPath: url.path, contents: nil)
        }
        fileHandle = try? FileHandle(forWritingTo: url)
        fileHandle?.seekToEndOfFile()
        trimRotations(for: url)
    }

    private func write(_ data: Data) {
        var offset = 0
        while offset < data.count {
            let end = min(data.count, offset + maximumWriteChunkSize)
            writeChunk(data.subdata(in: offset..<end))
            offset = end
        }
    }

    private func writeChunk(_ data: Data) {
        guard !data.isEmpty, let fileURL else { return }
        let fileLimit = currentFileLimit()
        let (projectedSize, overflow) = fileSize.addingReportingOverflow(UInt64(data.count))
        if overflow || projectedSize > fileLimit {
            rotateCurrentFile()
            openFile(at: fileURL)
        }
        guard let fileHandle else { return }
        do {
            try fileHandle.write(contentsOf: data)
            let (newSize, sizeOverflow) = fileSize.addingReportingOverflow(UInt64(data.count))
            guard !sizeOverflow else {
                stateLock.withLock { isOpen = false }
                closeFile()
                return
            }
            fileSize = newSize
            trimRotations(for: fileURL)
        } catch {
            stateLock.withLock {
                isOpen = false
                droppedBytes &+= UInt64(data.count)
            }
            closeFile()
        }
    }

    private func rotateCurrentFile() {
        guard let fileURL else { return }
        closeFile()
        let manager = FileManager.default
        for index in stride(from: maximumRotatedFiles - 1, through: 1, by: -1) {
            let oldURL = rotatedURL(for: fileURL, index: index)
            let newURL = rotatedURL(for: fileURL, index: index + 1)
            try? manager.removeItem(at: newURL)
            try? manager.moveItem(at: oldURL, to: newURL)
        }
        try? manager.removeItem(at: rotatedURL(for: fileURL, index: 1))
        try? manager.moveItem(at: fileURL, to: rotatedURL(for: fileURL, index: 1))
        fileSize = 0
    }

    private func closeFile() {
        fileHandle?.synchronizeFile()
        fileHandle?.closeFile()
        fileHandle = nil
    }

    private func rotatedURL(for url: URL, index: Int) -> URL {
        url.deletingPathExtension().appendingPathExtension("log.\(index)")
    }

    private func removeExpiredRotations(for url: URL) {
        let manager = FileManager.default
        let cutoff = Date().addingTimeInterval(-retentionInterval)
        for index in 1...maximumRotatedFiles {
            let rotated = rotatedURL(for: url, index: index)
            guard let modified = try? manager.attributesOfItem(atPath: rotated.path)[.modificationDate] as? Date,
                  modified < cutoff else { continue }
            try? manager.removeItem(at: rotated)
        }
    }

    private func trimRotations(for url: URL) {
        let manager = FileManager.default
        let budget = retentionBudget()
        let fileLimit = currentFileLimit()
        if manager.fileExists(atPath: url.path),
           let currentSize = fileSize(at: url),
           currentSize > fileLimit {
            truncateCurrentFile(to: fileLimit)
        }
        var urls = [url] + (1...maximumRotatedFiles).map { rotatedURL(for: url, index: $0) }
        urls = urls.filter { manager.fileExists(atPath: $0.path) }
        var total: UInt64 = 0
        for candidate in urls {
            let size = fileSize(at: candidate) ?? 0
            let (next, overflow) = total.addingReportingOverflow(size)
            total = overflow ? UInt64.max : next
        }
        guard total > budget else { return }
        for candidate in urls.dropFirst().reversed() {
            guard total > budget else { break }
            let size = fileSize(at: candidate) ?? 0
            try? manager.removeItem(at: candidate)
            total = total > size ? total - size : 0
        }
    }

    private func retentionBudget() -> UInt64 {
        stateLock.withLock { maximumRetainedBytes }
    }

    private func currentFileLimit() -> UInt64 {
        stateLock.withLock { min(maximumFileSize, maximumRetainedBytes) }
    }

    private func fileSize(at url: URL) -> UInt64? {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.uint64Value
    }

    private func truncateCurrentFile(to limit: UInt64) {
        guard let fileURL else { return }
        let openedHandle = fileHandle == nil
        let handle = fileHandle ?? (try? FileHandle(forWritingTo: fileURL))
        guard let handle else { return }
        do {
            try handle.truncate(atOffset: limit)
            try handle.seek(toOffset: limit)
            if openedHandle { try? handle.close() }
            fileSize = limit
        } catch {
            if openedHandle { try? handle.close() }
        }
    }
}

final class PTDebugOutputMirror: @unchecked Sendable {
    private let lock = NSLock()
    private var descriptor: Int32 = -1
    private var generation: UInt64 = 0

    func begin(descriptor: Int32) -> UInt64 {
        lock.withLock {
            generation &+= 1
            self.descriptor = descriptor
            return generation
        }
    }

    func end(generation expectedGeneration: UInt64? = nil) {
        lock.withLock {
            if let expectedGeneration, expectedGeneration != generation { return }
            descriptor = -1
            generation &+= 1
        }
    }

    func write(_ data: Data, generation expectedGeneration: UInt64) {
        lock.withLock {
            guard descriptor >= 0, expectedGeneration == generation else { return }
            data.withUnsafeBytes { pointer in
                guard let baseAddress = pointer.baseAddress else { return }
                var offset = 0
                while offset < data.count {
                    let result = Darwin.write(descriptor,
                                             baseAddress.advanced(by: offset),
                                             data.count - offset)
                    guard result > 0 else { break }
                    offset += result
                }
            }
        }
    }
}

private extension NSLock {
    func withLock<T>(_ body: () throws -> T) rethrows -> T {
        lock()
        defer { unlock() }
        return try body()
    }
}
