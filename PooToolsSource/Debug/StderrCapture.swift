//
//  StderrCapture.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 2024/5/27.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import Foundation
#if SWIFT_PACKAGE
import ptools
#endif

/// stderr uses the same generation-bound relay and writer as stdout.  The
/// readability callback never touches UIKit or waits on MainActor.
enum StderrCapture {
    @MainActor static var isCapturing = false
    @MainActor private static var inputPipe: Pipe?
    @MainActor private static var outputPipe: Pipe?
    @MainActor private static var originalDescriptor: Int32?
    @MainActor private static var mirrorGeneration: UInt64?
    @MainActor private static var writerGeneration: UInt64?
    private static let outputMirror = PTDebugOutputMirror()
    private static let readQueue = DispatchQueue(label: "com.pootools.debug.stderr-reader", qos: .utility)

    @MainActor static func startCapturing() {
        guard !isCapturing else { return }

        let inputPipe = Pipe()
        let outputPipe = Pipe()
        let descriptor = dup(STDERR_FILENO)
        guard descriptor >= 0 else { return }

        let inputDescriptor = inputPipe.fileHandleForWriting.fileDescriptor
        let outputDescriptor = outputPipe.fileHandleForWriting.fileDescriptor
        guard dup2(descriptor, outputDescriptor) >= 0,
              dup2(inputDescriptor, STDERR_FILENO) >= 0 else {
            dup2(descriptor, STDERR_FILENO)
            inputPipe.fileHandleForReading.closeFile()
            inputPipe.fileHandleForWriting.closeFile()
            outputPipe.fileHandleForReading.closeFile()
            outputPipe.fileHandleForWriting.closeFile()
            close(descriptor)
            return
        }

        self.inputPipe = inputPipe
        self.outputPipe = outputPipe
        self.originalDescriptor = descriptor
        let mirrorGeneration = outputMirror.begin(descriptor: outputDescriptor)
        self.mirrorGeneration = mirrorGeneration
        let writerGeneration = PTDebugLogFileWriter.shared.currentGeneration()
        self.writerGeneration = writerGeneration

        let pipeReadHandle = inputPipe.fileHandleForReading
        let outputMirror = self.outputMirror
        let writer = PTDebugLogFileWriter.shared
        let readQueue = Self.readQueue
        pipeReadHandle.readabilityHandler = { [outputMirror, writer, mirrorGeneration, writerGeneration, readQueue] fileHandle in
            let data = fileHandle.availableData
            guard !data.isEmpty else { return }
            readQueue.async {
                outputMirror.write(data, generation: mirrorGeneration)
                if let writerGeneration {
                    writer.append(data, generation: writerGeneration)
                }
            }
        }
        setvbuf(stderr, nil, _IONBF, 0)
        isCapturing = true
    }

    @MainActor static func syncData() {
        // The readability callback consumes data continuously.  No synchronous
        // drain is performed here, avoiding startup loss and MainActor stalls.
    }

    @MainActor static func stopCapturing() {
        guard isCapturing else { return }
        isCapturing = false
        inputPipe?.fileHandleForReading.readabilityHandler = nil
        outputMirror.end(generation: mirrorGeneration)
        mirrorGeneration = nil
        self.writerGeneration = nil
        if let originalDescriptor {
            dup2(originalDescriptor, STDERR_FILENO)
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
}
