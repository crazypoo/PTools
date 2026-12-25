//
//  PTSpeech.swift
//  PooTools_Example
//
//  Created by jax on 2022/10/12.
//  Copyright © 2022 crazypoo. All rights reserved.
//

import UIKit
import Speech
import AVFoundation

public typealias ErrorBlock = (_ error:NSError) -> Void
public typealias FinishBlock = (_ text:String) -> Void

@objc public enum PTSpeechErrorType:Int {
    case UnsupportedLocale
    case RecognitionDenied
    case IsBusy
}

@MainActor
@objcMembers
public class PTSpeech: NSObject {
    public static let share = PTSpeech()
    
    open var errorBlock:ErrorBlock?
    open var finishBlock:FinishBlock?
    
    lazy var recognizer:SFSpeechRecognizer? = {
        let re = SFSpeechRecognizer(locale: Locale.current)
        return re
    }()
    
    private var request: SFSpeechAudioBufferRecognitionRequest?
    
    lazy var audioEndine:AVAudioEngine = {
        let re = AVAudioEngine()
        return re
    }()
    
    private var currentTask:SFSpeechRecognitionTask?
    var buffer:String = ""
    private var tapInstalled = false
    private var recognitionGeneration: UInt64 = 0
    
    public override init() {
        super.init()
        requestAuthorization()
        setup()
    }
    
    func errorFunction(code:Int,desc:String)->NSError {
        NSError(domain: NSStringFromClass(type(of: self)), code: code, userInfo: [NSLocalizedDescriptionKey: desc])
    }
    
    func createError(errorType:PTSpeechErrorType)->NSError {
        switch errorType {
        case .UnsupportedLocale:
            return errorFunction(code: -999, desc: "PT Speech not support".localized())
        case .RecognitionDenied:
            return errorFunction(code: 100, desc: "PT Speech denied".localized())
        case .IsBusy:
            return errorFunction(code: 500, desc: "PT Speech speeching".localized())
        }
    }
    
    func requestAuthorization() {
        SFSpeechRecognizer.requestAuthorization { status in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch status {
                case .denied, .restricted:
                    self.errorBlock?(self.createError(errorType: .RecognitionDenied))
                case .authorized, .notDetermined:
                    break
                @unknown default:
                    self.errorBlock?(self.createError(errorType: .RecognitionDenied))
                }
            }
        }
    }
    
    func setup() {
        if recognizer != nil {
            recognizer?.defaultTaskHint = SFSpeechRecognitionTaskHint.dictation
        } else {
            errorBlock?(createError(errorType: .UnsupportedLocale))
        }
    }
    
    func isTaskInProgress()->Bool {
        currentTask?.state == .running
    }
    
    @discardableResult
    func performRecognition() -> Bool {
        guard let recognizer, recognizer.isAvailable else {
            errorBlock?(createError(errorType: .UnsupportedLocale))
            return false
        }
        let recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
        recognitionGeneration &+= 1
        buffer = ""
        request = recognitionRequest
        let node = audioEndine.inputNode
        if !tapInstalled {
            let recordingFormat = node.outputFormat(forBus: 0)
            node.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak self] buffer, _ in
                self?.request?.append(buffer)
            }
            tapInstalled = true
        }
        audioEndine.prepare()
        
        do {
            try audioEndine.start()
            currentTask = recognizer.recognitionTask(with: recognitionRequest, delegate: self)
            return true
        } catch {
            cleanupRecognition()
            errorBlock?(error as NSError)
            return false
        }
    }
    
    public func startRecognize(handleBlock:((_ success:Bool)->Void)?) {
        let isRunning = isTaskInProgress()
        if isRunning {
            errorBlock?(createError(errorType: .IsBusy))
            handleBlock?(false)
        } else {
            handleBlock?(performRecognition())
        }
    }
    
    public func stopRecognize() {
        guard currentTask != nil || audioEndine.isRunning else { return }
        request?.endAudio()
        currentTask?.finish()
        audioEndine.stop()
        recognitionGeneration &+= 1
        cleanupRecognition()
    }

    private func cleanupRecognition(removeTask: Bool = true) {
        if tapInstalled {
            audioEndine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        request = nil
        if removeTask { currentTask = nil }
    }
}

extension PTSpeech:@preconcurrency SFSpeechRecognitionTaskDelegate {
    public func speechRecognitionTask(_ task: SFSpeechRecognitionTask, didFinishRecognition recognitionResult: SFSpeechRecognitionResult) {
        guard currentTask === task else { return }
        buffer = recognitionResult.bestTranscription.formattedString
    }
    
    public func speechRecognitionTask(_ task: SFSpeechRecognitionTask, didFinishSuccessfully successfully: Bool) {
        // A finished task can report back after stop/start has already created a
        // replacement. Never let the old delegate clear or complete the new task.
        guard currentTask === task else { return }
        if !successfully {
            if let error = task.error {
                errorBlock?(error as NSError)
            } else {
                errorBlock?(errorFunction(code: -1, desc: "PT Speech recognition failed".localized()))
            }
        } else {
            finishBlock?(buffer)
        }
        cleanupRecognition()
    }
}
