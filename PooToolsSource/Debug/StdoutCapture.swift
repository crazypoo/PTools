//
//  StdoutCapture.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 2024/5/27.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit
#if SWIFT_PACKAGE
import ptools
#endif

/// Captures stdout without doing disk I/O or UTF-8 conversion on MainActor.
/// The pipe callback is generation-bound so a notification from an old pipe
/// cannot write into a newly opened log session.
@MainActor
final class StdoutCapture {
    private static let shared = StdoutCapture()

    private var inputPipe: Pipe?
    private var outputPipe: Pipe?
    private var originalDescriptor: Int32?
    private var notificationToken: NSObjectProtocol?
    private var isCapturing = false
    private let readQueue = DispatchQueue(label: "com.pootools.debug.stdout-reader", qos: .utility)
    private lazy var readOperationQueue: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        queue.underlyingQueue = readQueue
        return queue
    }()
    private let outputMirror = PTDebugOutputMirror()
    private var outputMirrorGeneration: UInt64?
    private var writerGeneration: UInt64?

    let logUrl: URL? = {
        guard let path = NSSearchPathForDirectoriesInDomains(.cachesDirectory, .userDomainMask, true).first else {
            return nil
        }
        let directory = URL(fileURLWithPath: path)
        return directory.appendingPathComponent("\(Bundle.main.bundleIdentifier ?? "app")-output.log")
    }()

    static func startCapturing() {
        guard !shared.isCapturing else { return }
        let writerGeneration: UInt64?
        if PTLogRuntimeConfiguration.defaultWritesToFile, let logUrl = shared.logUrl {
            writerGeneration = PTDebugLogFileWriter.shared.begin(fileURL: logUrl)
        } else {
            writerGeneration = nil
        }
        guard shared.openConsolePipe(writerGeneration: writerGeneration) else {
            if let writerGeneration {
                PTDebugLogFileWriter.shared.end(generation: writerGeneration)
            }
            return
        }
    }

    static func stopCapturing() {
        shared.closeConsolePipe()
    }

    @discardableResult
    private func openConsolePipe(writerGeneration: UInt64?) -> Bool {
        guard !isCapturing else { return false }
        setvbuf(stdout, nil, _IONBF, 0)

        let descriptor = dup(STDOUT_FILENO)
        guard descriptor >= 0 else { return false }
        originalDescriptor = descriptor

        let inputPipe = Pipe()
        let outputPipe = Pipe()
        self.inputPipe = inputPipe
        self.outputPipe = outputPipe

        let outputDescriptor = outputPipe.fileHandleForWriting.fileDescriptor
        guard dup2(descriptor, outputDescriptor) >= 0,
              dup2(inputPipe.fileHandleForWriting.fileDescriptor, STDOUT_FILENO) >= 0 else {
            dup2(descriptor, STDOUT_FILENO)
            inputPipe.fileHandleForReading.closeFile()
            inputPipe.fileHandleForWriting.closeFile()
            outputPipe.fileHandleForReading.closeFile()
            outputPipe.fileHandleForWriting.closeFile()
            close(descriptor)
            self.inputPipe = nil
            self.outputPipe = nil
            self.originalDescriptor = nil
            return false
        }

        let pipeReadHandle = inputPipe.fileHandleForReading
        let mirrorGeneration = outputMirror.begin(descriptor: outputDescriptor)
        outputMirrorGeneration = mirrorGeneration
        self.writerGeneration = writerGeneration

        let outputMirror = self.outputMirror
        let writer = PTDebugLogFileWriter.shared
        notificationToken = NotificationCenter.default.addObserver(
            forName: FileHandle.readCompletionNotification,
            object: pipeReadHandle,
            queue: readOperationQueue
        ) { [pipeReadHandle, outputMirror, writer, mirrorGeneration, writerGeneration] notification in
            guard let data = notification.userInfo?[NSFileHandleNotificationDataItem] as? Data,
                  !data.isEmpty else {
                return
            }
            outputMirror.write(data, generation: mirrorGeneration)
            if let writerGeneration {
                writer.append(data, generation: writerGeneration)
            }
            pipeReadHandle.readInBackgroundAndNotify()
        }

        pipeReadHandle.readInBackgroundAndNotify()
        isCapturing = true
        return true
    }

    private func closeConsolePipe() {
        guard isCapturing else { return }
        isCapturing = false
        if let notificationToken {
            NotificationCenter.default.removeObserver(notificationToken)
            self.notificationToken = nil
        }
        outputMirror.end(generation: outputMirrorGeneration)
        outputMirrorGeneration = nil
        if let writerGeneration {
            PTDebugLogFileWriter.shared.end(generation: writerGeneration)
        }
        writerGeneration = nil

        if let originalDescriptor {
            dup2(originalDescriptor, STDOUT_FILENO)
            close(originalDescriptor)
            self.originalDescriptor = nil
        }
        inputPipe?.fileHandleForReading.closeFile()
        inputPipe?.fileHandleForWriting.closeFile()
        outputPipe?.fileHandleForReading.closeFile()
        outputPipe?.fileHandleForWriting.closeFile()
        inputPipe = nil
        outputPipe = nil
    }

    @objc
    func handlePipeNotification(notification: Notification) {
        handlePipeData(notification.userInfo?[NSFileHandleNotificationDataItem] as? Data)
    }

    // Kept as a compatibility callback for existing integrations.  New pipe
    // notifications use the background observer above.
    private func handlePipeData(_ data: Data?) {
        guard isCapturing, let data else { return }
        outputMirrorGeneration.map { outputMirror.write(data, generation: $0) }
        if let writerGeneration {
            PTDebugLogFileWriter.shared.append(data, generation: writerGeneration)
        }
    }
}
