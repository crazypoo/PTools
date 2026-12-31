//
//  PTBoundedGIFDownloadDelegate.swift
//  PooTools
//
//  Bounded streaming transport shared by the UIKit and AppKit GIF views.
//

import Foundation

enum PTGIFDownloadFailure: Error, Sendable {
    case invalidResponse
    case resourceTooLarge
    case transport(String)
    case customSessionDelegateUnsupported
}

/// Keeps GIF downloads bounded even when a caller supplies a custom URLSession.
/// URLSession's completion-handler convenience API buffers the complete body
/// before the caller can reject it, so GIF views use this task-level delegate.
final class PTBoundedGIFDownloadDelegate: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    typealias Completion = @Sendable (Data?, PTGIFDownloadFailure?) -> Void

    private let maximumBytes: Int
    private let completion: Completion
    private let lock = NSLock()
    private var data = Data()
    private var failure: PTGIFDownloadFailure?
    private var didFinish = false

    init(maximumBytes: Int, completion: @escaping Completion) {
        self.maximumBytes = max(1, maximumBytes)
        self.completion = completion
        super.init()
    }

    func urlSession(_ session: URLSession,
                    dataTask: URLSessionDataTask,
                    didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        lock.lock()
        defer { lock.unlock() }

        guard failure == nil else {
            completionHandler(.cancel)
            return
        }
        guard let httpResponse = response as? HTTPURLResponse,
              (200..<400).contains(httpResponse.statusCode),
              httpResponse.expectedContentLength <= Int64(maximumBytes) else {
            failure = httpResponseExpectedFailure(response)
            completionHandler(.cancel)
            return
        }
        if httpResponse.expectedContentLength > 0 {
            data.reserveCapacity(min(Int(httpResponse.expectedContentLength), maximumBytes))
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession,
                    dataTask: URLSessionDataTask,
                    didReceive data: Data) {
        lock.lock()
        guard failure == nil, !didFinish else {
            lock.unlock()
            return
        }
        guard self.data.count <= maximumBytes - data.count else {
            failure = .resourceTooLarge
            lock.unlock()
            dataTask.cancel()
            return
        }
        self.data.append(data)
        lock.unlock()
    }

    func urlSession(_ session: URLSession,
                    task: URLSessionTask,
                    didCompleteWithError error: Error?) {
        let result: (Data?, PTGIFDownloadFailure?)? = lock.withLock {
            guard !didFinish else { return nil }
            didFinish = true
            if let failure {
                return (nil, failure)
            }
            if let error {
                return (nil, .transport(error.localizedDescription))
            }
            return (data, nil)
        }
        guard let result else { return }
        completion(result.0, result.1)
        session.finishTasksAndInvalidate()
    }

    private func httpResponseExpectedFailure(_ response: URLResponse) -> PTGIFDownloadFailure {
        if let httpResponse = response as? HTTPURLResponse,
           httpResponse.expectedContentLength > Int64(maximumBytes) {
            return .resourceTooLarge
        }
        return .invalidResponse
    }
}
