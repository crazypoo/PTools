//
//  C7CollectorCamera.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 30/11/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import Foundation

// English: Import the umbrella Core target explicitly for standalone SwiftPM builds.
// Español: Importa explícitamente el target Core para las compilaciones SwiftPM independientes.
// 中文：独立 SwiftPM 编译时，显式导入 Core 聚合 target。
#if SWIFT_PACKAGE
import ptools
#endif
@preconcurrency import AVFoundation
import Harbeth
import Photos

/// CVPixelBuffer is supplied by AVFoundation on a capture queue. It is kept in
/// this narrow system-framework compatibility box until it reaches the
/// MainActor-owned collector; business models do not use this escape hatch.
private struct PTSystemPixelBufferBox: @unchecked Sendable {
    let value: CVPixelBuffer
}

// English: Capture callbacks may outlive a session transition. This gate
// invalidates old frames without allowing AVFoundation objects to cross the
// MainActor boundary.
// Español: Los callbacks de captura pueden sobrevivir a una transición de
// sesión. Esta compuerta invalida los frames antiguos sin mover AVFoundation.
// 中文：采集回调可能晚于 session 切换到达；该 gate 让旧帧失效，避免旧回调继续进入主线程。
private final class PTCaptureSessionLifecycleGate: @unchecked Sendable {
    private let lock = NSLock()
    private var generation: UInt64 = 0
    private var invalidated = false

    func begin() -> UInt64 {
        lock.lock()
        defer { lock.unlock() }
        generation &+= 1
        invalidated = false
        return generation
    }

    func invalidate() {
        lock.lock()
        generation &+= 1
        invalidated = true
        lock.unlock()
    }

    func currentToken() -> UInt64? {
        lock.lock()
        defer { lock.unlock() }
        return invalidated ? nil : generation
    }

    func isCurrent(_ token: UInt64) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return !invalidated && generation == token
    }
}

/// 相机数据采集器，在主线程返回图片
/// The camera data collector returns pictures in the main thread.
@MainActor
public final class C7CollectorCamera: C7Collector {
    
    public var shotImageCallback: ((UIImage) -> Void)!
    private var videoUrl: URL?
    
    // English: Keep camera and filter settings owned by this capture session so concurrent cameras cannot overwrite each other.
    // Español: Mantén la configuración de cámara y filtros en esta sesión para que cámaras concurrentes no se sobrescriban.
    // 中文：让相机与滤镜配置归属于当前采集会话，避免并行相机互相覆盖。
    public let cameraConfig: C7CameraConfig
    public let filterConfig: PTCameraFilterConfig
    
    public var largeCircleView: UIView!
    
    public var smallCircleView: UIView!

    public var borderLayer: CAShapeLayer!
    public var focusCursorView: UIImageView!
    public var isAdjustingFocusPoint = false

    public var recordLongGes: UILongPressGestureRecognizer?

    /// 是否正在拍照
    public var isTakingPicture = false
    private var recordUrls: [URL] = []
    private var recordDurations: [Double] = []

    private var microPhontIsAvailable = true
    private var restartRecordAfterSwitchCamera = false
    
    public var animateLayer: CAShapeLayer!
    
    private var videoRotationAngle: CGFloat = 90
    private var cacheVideoRotationAngle: CGFloat = 90
    
    public let sessionQueue = DispatchQueue(label: "camera.session.collector.metal")
    private let bufferQueue  = DispatchQueue(label: "camera.collector.buffer.metal")
    private let lifecycleGate = PTCaptureSessionLifecycleGate()
    private var sessionObserverTokens: [NSObjectProtocol] = []
    private var shouldResumeAfterInterruption = false
    
    public var deviceInput: AVCaptureDeviceInput?

    public var movieFileOutput: AVCaptureMovieFileOutput?
    
    public lazy var captureSession: AVCaptureSession = {
        let session = AVCaptureSession()
        let preset = AVCaptureSession.Preset.hd1280x720
        if session.canSetSessionPreset(preset) {
            session.sessionPreset = preset
        }
        return session
    }()
    
    public lazy var imageOutput: AVCapturePhotoOutput = {
        let imageOutput = AVCapturePhotoOutput()
        return imageOutput
    }()
    
    public lazy var videoOutput: AVCaptureVideoDataOutput = {
        let output = AVCaptureVideoDataOutput()
        output.videoSettings = videoSettings
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: bufferQueue)
        if captureSession.canAddOutput(output) {
            captureSession.addOutput(output)
        }
        if let xx = output.connection(with: .video), xx.isVideoRotationAngleSupported(90) {
            xx.videoRotationAngle = 90
        }
        return output
    }()
    
    public var showedImageView:UIImageView!
    public var haveRecordVideo:PTActionTask? = nil
    public var avPlayer:C7CollectorVideo?
    public var savedVideo:PTActionTask? = nil

    public required init(delegate: C7CollectorImageDelegate) {
        self.cameraConfig = C7CameraConfig()
        self.filterConfig = PTCameraFilterConfig()
        super.init(delegate: delegate)
    }

    public init(delegate: C7CollectorImageDelegate,
                cameraConfig: C7CameraConfig = C7CameraConfig(),
                filterConfig: PTCameraFilterConfig = PTCameraFilterConfig()) {
        self.cameraConfig = cameraConfig
        self.filterConfig = filterConfig
        super.init(delegate: delegate)
    }

    deinit {
        lifecycleGate.invalidate()
    }
    
    public override func setupInit() {
        super.setupInit()
                
        Task { @MainActor in
            if self.filterConfig.allowRecordVideo {
                do {
                    try AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .videoRecording, options: .duckOthers)
                    try AVAudioSession.sharedInstance().setActive(true, options: .notifyOthersOnDeactivation)
                } catch {
                    let err = error as NSError
                    if err.code == AVAudioSession.ErrorCode.insufficientPriority.rawValue ||
                        err.code == AVAudioSession.ErrorCode.isBusy.rawValue {
                        microPhontIsAvailable = false
                    }
                }
            }
            
            setupCaptureSession()
        }
    }
    
    private func setupCaptureSession() {
        guard let camera = getCamera(position: cameraConfig.devicePosition.avDevicePosition) else { return }
        self.deviceInput = try? AVCaptureDeviceInput(device: camera)
        captureSession.beginConfiguration()
        refreshSessionPreset(device: camera)
        
        let movieFileOutput = AVCaptureMovieFileOutput()
        // 解决视频录制超过10s没有声音的bug
        movieFileOutput.movieFragmentInterval = .invalid
        self.movieFileOutput = movieFileOutput
        
        // 添加视频输入
        if let videoInput = deviceInput, captureSession.canAddInput(videoInput) {
            captureSession.addInput(videoInput)
        }
        
        // 添加音频输入
        self.addAudioInput()
        
        // 照片输出流
        let imageOutput = AVCapturePhotoOutput()
        self.imageOutput = imageOutput
        // 将输出流添加到session
        if captureSession.canAddOutput(imageOutput) {
            captureSession.addOutput(imageOutput)
        }
        if self.captureSession.canAddOutput(movieFileOutput) {
            self.captureSession.addOutput(movieFileOutput)
        }
        
        let _ = videoOutput
        captureSession.commitConfiguration()
        installSessionObservers()
    }

    private func installSessionObservers() {
        guard sessionObserverTokens.isEmpty else { return }
        let center = NotificationCenter.default
        sessionObserverTokens = [
            center.addObserver(forName: AVCaptureSession.wasInterruptedNotification,
                               object: captureSession,
                               queue: .main) { [weak self] _ in
                PTMainActorBridge.perform { [weak self] in
                    self?.shouldResumeAfterInterruption = true
                    self?.lifecycleGate.invalidate()
                }
            },
            center.addObserver(forName: AVCaptureSession.interruptionEndedNotification,
                               object: captureSession,
                               queue: .main) { [weak self] _ in
                PTMainActorBridge.perform { [weak self] in
                    guard let self, self.shouldResumeAfterInterruption else { return }
                    self.shouldResumeAfterInterruption = false
                    self.startRunning()
                }
            },
            center.addObserver(forName: AVCaptureSession.runtimeErrorNotification,
                               object: captureSession,
                               queue: .main) { [weak self] notification in
                let errorDescription = (notification.userInfo?[AVCaptureSessionErrorKey] as? NSError)?.localizedDescription ?? "unknown"
                PTMainActorBridge.perform { [weak self, errorDescription] in
                    guard let self else { return }
                    PTNSLogConsole("Camera session runtime error: \(errorDescription)",
                                   levelType: .error,
                                   loggerType: .filter)
                    self.shouldResumeAfterInterruption = true
                    self.lifecycleGate.invalidate()
                    self.startRunning()
                }
            }
        ]
    }

    private func removeSessionObservers() {
        let tokens = sessionObserverTokens
        sessionObserverTokens.removeAll(keepingCapacity: false)
        tokens.forEach { NotificationCenter.default.removeObserver($0) }
    }
    
    private func getMicrophone() -> AVCaptureDevice? {
        return AVCaptureDevice.DiscoverySession(deviceTypes: [AVCaptureDevice.DeviceType.microphone], mediaType: .audio, position: .unspecified).devices.first
    }
    
    private func removeAudioInput() {
        var audioInput: AVCaptureInput?
        for input in captureSession.inputs {
            if (input as? AVCaptureDeviceInput)?.device.deviceType == AVCaptureDevice.DeviceType.microphone {
                audioInput = input
            }
        }
        guard let audioInput = audioInput else { return }
        
        if captureSession.isRunning {
            captureSession.beginConfiguration()
        }
        captureSession.removeInput(audioInput)
        if captureSession.isRunning {
            captureSession.commitConfiguration()
        }
    }
    
    private func addAudioInput() {
        guard filterConfig.allowRecordVideo else { return }
        
        // 音频输入流
        var audioInput: AVCaptureDeviceInput?
        if let microphone = getMicrophone() {
            audioInput = try? AVCaptureDeviceInput(device: microphone)
        }
        
        guard microPhontIsAvailable, let ai = audioInput else { return }
        
        removeAudioInput()
        
        if captureSession.isRunning {
            captureSession.beginConfiguration()
        }
        if captureSession.canAddInput(ai) {
            captureSession.addInput(ai)
        }
        if captureSession.isRunning {
            captureSession.commitConfiguration()
        }
    }
    
    // 点击拍照
    public func takePicture(flashBtn:UIButton) {
        guard C7CameraConfig.hasCameraAuthority(), !isTakingPicture else {
            return
        }
        
        guard captureSession.outputs.contains(videoOutput) else {
            //MARK: 相机不能用
            PTNSLogConsole("相机不能用",levelType: .error,loggerType: .filter)
            return
        }
        
        isTakingPicture = true
        
        let connection = imageOutput.connection(with: .video)
        if connection?.isVideoRotationAngleSupported(videoRotationAngle) == true {
            connection?.videoRotationAngle = videoRotationAngle
        }
        if deviceInput?.device.position == .front, connection?.isVideoMirroringSupported == true {
            connection?.isVideoMirrored = true
        }
        let setting = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
        if deviceInput?.device.hasFlash == true, flashBtn.isSelected {
            setting.flashMode = .on
        } else {
            setting.flashMode = .off
        }
        imageOutput.capturePhoto(with: setting, delegate: self)
        
        if let image = self.showedImageView.image {
            if deviceInput?.device.position == .front {
                shotImageCallback(image.c7.rotate(degrees: 90))
            } else {
                shotImageCallback(image)
            }
        }
    }
        
    public func changeCamera(handle:PTActionTask?) {
        guard deviceInput != nil else { return }
        guard !restartRecordAfterSwitchCamera else { return }
        guard let currInput = deviceInput, let movieFileOutput = movieFileOutput else { return }

        lifecycleGate.invalidate()

        if movieFileOutput.isRecording {
            let pauseTime = animateLayer.convertTime(CACurrentMediaTime(), from: nil)
            animateLayer.speed = 0
            animateLayer.timeOffset = pauseTime
            restartRecordAfterSwitchCamera = true
        }

        sessionQueue.async {
            Task { @MainActor in
                // Ensure the session is stopped completely before reconfiguring
                self.captureSession.stopRunning()

                do {
                    // Determine the new camera input
                    var newVideoInput: AVCaptureDeviceInput?
                    if currInput.device.position == .back, let front = self.getCamera(position: .front) {
                        newVideoInput = try AVCaptureDeviceInput(device: front)
                    } else if currInput.device.position == .front, let back = self.getCamera(position: .back) {
                        newVideoInput = try AVCaptureDeviceInput(device: back)
                    } else {
                        return
                    }

                    // Start configuring the session
                    self.captureSession.beginConfiguration()

                    // Remove the current input and clear the reference
                    self.captureSession.removeInput(currInput)
                                    
                    // Attempt to add the new input
                    if let newVideoInput = newVideoInput, self.captureSession.canAddInput(newVideoInput) {
                        // Update session preset based on the new device
                        self.refreshSessionPreset(device: newVideoInput.device)
                        self.captureSession.addInput(newVideoInput)
                        self.deviceInput = newVideoInput  // Set the new device input
                    } else {
                        // If unable to add, restore the original input
                        self.refreshSessionPreset(device: currInput.device)
                        self.captureSession.addInput(currInput)
                        self.deviceInput = currInput
                    }

                    // Restart the session after configuration
                    self.startRunning()
                    self.captureSession.commitConfiguration()
                    handle?()
                } catch {
                    PTAlertTipsViewController.tipsAlertShow(title: "PT Alert Opps".localized(),subtitle: "PT Filter cam change failed".localized() + "\(error.localizedDescription)", icon: .Error)
                }
            }
        }
    }
    
    private func getCamera(position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        let devices = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera], mediaType: .video, position: position).devices
        for device in devices {
            if device.position == position {
                return device
            }
        }
        return nil
    }
    
    private func refreshSessionPreset(device: AVCaptureDevice) {
        func setSessionPreset(_ preset: AVCaptureSession.Preset) {
            guard captureSession.sessionPreset != preset else {
                return
            }
            
            captureSession.sessionPreset = preset
        }
        
        let preset = cameraConfig.sessionPreset.avSessionPreset
        if device.supportsSessionPreset(preset), captureSession.canSetSessionPreset(preset) {
            setSessionPreset(preset)
        } else {
            setSessionPreset(.photo)
        }
    }
        
    public func startRecord() {
        guard let movieFileOutput = movieFileOutput else {
            return
        }
        
        guard !movieFileOutput.isRecording else {
            return
        }
        
        guard captureSession.outputs.contains(movieFileOutput) else {
            return
        }
        
        let connection = movieFileOutput.connection(with: .video)
        connection?.videoScaleAndCropFactor = 1
        let targetAngle = restartRecordAfterSwitchCamera ? cacheVideoRotationAngle : videoRotationAngle
        if connection?.isVideoRotationAngleSupported(targetAngle) == true {
            connection?.videoRotationAngle = targetAngle
        }

        if !restartRecordAfterSwitchCamera {
            cacheVideoRotationAngle = videoRotationAngle
        }
        
        // 解决不同系统版本,因为录制视频编码导致安卓端无法播放的问题
        if movieFileOutput.availableVideoCodecTypes.contains(filterConfig.videoCodecType),
           let connection = connection {
            let outputSettings = [AVVideoCodecKey: filterConfig.videoCodecType]
            movieFileOutput.setOutputSettings(outputSettings, for: connection)
        }
        // 解决前置摄像头录制视频时候左右颠倒的问题
        if deviceInput?.device.position == .front {
            // 镜像设置
            if connection?.isVideoMirroringSupported == true {
                connection?.isVideoMirrored = true
            }
            closeTorch()
        }
        
        let url = URL(fileURLWithPath: filterConfig.makeVideoExportFilePath())
        movieFileOutput.startRecording(to: url, recordingDelegate: self)
    }
    
    func closeTorch() {
        if deviceInput!.device.hasTorch {
            do {
                try deviceInput!.device.lockForConfiguration()
                deviceInput!.device.torchMode = .off
                deviceInput!.device.unlockForConfiguration()
            } catch {
                PTNSLogConsole(error.localizedDescription,levelType: .error,loggerType: .filter)
            }
        }
    }
    
    func openTorch() {
        if deviceInput!.device.hasTorch {
            do {
                try deviceInput!.device.lockForConfiguration()
                deviceInput!.device.torchMode = .on
                deviceInput!.device.unlockForConfiguration()
            } catch {
                PTNSLogConsole(error.localizedDescription,levelType: .error,loggerType: .filter)
            }
        }
    }
    
    public func setVideoZoomFactor(_ zoomFactor: CGFloat) {
        guard let device = deviceInput?.device else {
            return
        }
        do {
            try device.lockForConfiguration()
            device.videoZoomFactor = zoomFactor
            device.unlockForConfiguration()
        } catch {
            PTAlertTipsViewController.tipsAlertShow(title: "PT Alert Opps".localized(),subtitle: "PT Camera focus error".localized() + ": " + error.localizedDescription, icon: .Error)
        }
    }

    public func finishRecord() {
        closeTorch()
        restartRecordAfterSwitchCamera = false

        guard let movieFileOutput = movieFileOutput else {
            return
        }

        guard movieFileOutput.isRecording else {
            return
        }

        movieFileOutput.stopRecording()
    }
}

extension C7CollectorCamera {
    
    public func startRunning() {
        installSessionObservers()
        let session = self.captureSession
        let token = lifecycleGate.begin()
        sessionQueue.async { [weak self] in
            guard let self, self.lifecycleGate.isCurrent(token) else { return }
            if !session.isRunning {
                session.startRunning()
            }
        }
    }
    
    public func stopRunning() {
        lifecycleGate.invalidate()
        avPlayer?.stop()
        removeSessionObservers()
        let session = self.captureSession
        sessionQueue.async {
            if session.isRunning {
                session.stopRunning()
            }
        }
    }
}

extension C7CollectorCamera: AVCaptureVideoDataOutputSampleBufferDelegate {
    nonisolated public func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let token = lifecycleGate.currentToken(), lifecycleGate.isCurrent(token) else { return }
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let safePixelBuffer = PTSystemPixelBufferBox(value: pixelBuffer)
        Task { @MainActor [weak self] in
            guard let self = self else { return }
            guard self.lifecycleGate.isCurrent(token) else { return }
            self.processing(with: safePixelBuffer.value)
        }
    }
}

extension C7CollectorCamera:@MainActor AVCapturePhotoCaptureDelegate {
    public func photoOutput(_ output: AVCapturePhotoOutput, willCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings) {
    }
    
    public func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photoSampleBuffer: CMSampleBuffer?, previewPhoto previewPhotoSampleBuffer: CMSampleBuffer?, resolvedSettings: AVCaptureResolvedPhotoSettings, bracketSettings: AVCaptureBracketedStillImageSettings?, error: Error?) {
    }
    
    public func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        self.stopRunning()
        if let data = photo.fileDataRepresentation() {
            let image = UIImage(data: data)?.c7.fixOrientation()
            
            var dest = HarbethIO(element: image, filters: self.filters)
            dest.transmitOutputRealTimeCommit = true
            self.delegate?.preview(self, fliter: (try? dest.output() ?? image!)!)
        }
    }
}

extension C7CollectorCamera: @MainActor AVCaptureFileOutputRecordingDelegate {
    public func fileOutput(_ output: AVCaptureFileOutput, didStartRecordingTo fileURL: URL, from connections: [AVCaptureConnection]) {
        guard recordLongGes?.state != .possible else {
            finishRecordAndMergeVideo()
            return
        }
        
        if restartRecordAfterSwitchCamera {
            restartRecordAfterSwitchCamera = false
            
            Task { @MainActor in
                let pauseTime = self.animateLayer.timeOffset
                self.animateLayer.speed = 1
                self.animateLayer.timeOffset = 0
                self.animateLayer.beginTime = 0
                let timeSincePause = self.animateLayer.convertTime(CACurrentMediaTime(), from: nil) - pauseTime
                self.animateLayer.beginTime = timeSincePause
            }
        } else {
            Task { @MainActor in
                self.startRecordAnimation()
            }
        }
    }
    
    public func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL, from connections: [AVCaptureConnection], error: Error?) {
        Task { @MainActor in
            self.recordUrls.append(outputFileURL)
            self.recordDurations.append(output.recordedDuration.seconds)
            
            if self.restartRecordAfterSwitchCamera {
                self.startRecord()
                return
            }
            
            self.finishRecordAndMergeVideo()
        }
    }
    
    private func finishRecordAndMergeVideo() {
        Task { @MainActor in
            self.stopRecordAnimation()
            
            defer {
                //                self.resetSubViewStatus()
            }
            
            guard !self.recordUrls.isEmpty else {
                return
            }
            
            let duration = self.recordDurations.reduce(0, +)
            
            // 重置焦距
            self.setVideoZoomFactor(1)
            if duration < Double(self.filterConfig.minRecordDuration) {
                self.recordUrls.forEach { try? FileManager.default.removeItem(at: $0) }
                self.recordUrls.removeAll()
                self.recordDurations.removeAll()
                return
            }
            
            self.captureSession.stopRunning()
            
            // 拼接视频
            if self.recordUrls.count > 1 {
                self.filterConfig.mergeVideos(fileUrls: self.recordUrls) { [weak self = self] url, error in
                    PTGCDManager.shared.runOnMain { [weak self = self] in
                        if let url = url, error == nil {
                            self?.videoUrl = url
                            self?.playRecordVideo(fileUrl: url)
                        } else if let error = error {
                            self?.videoUrl = nil
                            PTNSLogConsole("\(error)")
                        }
                        
                        self?.recordUrls.forEach { try? FileManager.default.removeItem(at: $0) }
                        self?.recordUrls.removeAll()
                        self?.recordDurations.removeAll()
                    }
                }
            } else {
                let url = self.recordUrls[0]
                self.videoUrl = url
                self.playRecordVideo(fileUrl: url)
                self.recordUrls.removeAll()
                self.recordDurations.removeAll()
            }
        }
    }
    
    private func startRecordAnimation() {
        UIView.animate(withDuration: 0.1, animations: {
            self.largeCircleView.layer.transform = CATransform3DScale(CATransform3DIdentity, C7CameraConfig.largeCircleRecordScale, C7CameraConfig.largeCircleRecordScale, 1)
            self.smallCircleView.layer.transform = CATransform3DScale(CATransform3DIdentity, C7CameraConfig.smallCircleRecordScale, C7CameraConfig.smallCircleRecordScale, 1)
            self.borderLayer.strokeColor = C7CameraConfig.cameraBtnRecodingBorderColor.cgColor
            self.borderLayer.lineWidth = C7CameraConfig.animateLayerWidth
        }) { _ in
            self.largeCircleView.layer.addSublayer(self.animateLayer)
            let animation = CABasicAnimation(keyPath: "strokeEnd")
            animation.fromValue = 0
            animation.toValue = 1
            animation.duration = Double(self.filterConfig.maxRecordDuration)
            animation.delegate = self
            self.animateLayer.add(animation, forKey: nil)
        }
    }
    
    private func stopRecordAnimation() {
        Task { @MainActor in
            self.borderLayer.strokeColor = C7CameraConfig.cameraBtnNormalColor.cgColor
            self.borderLayer.lineWidth = C7CameraConfig.borderLayerWidth
            self.animateLayer.speed = 1
            self.animateLayer.timeOffset = 0
            self.animateLayer.beginTime = 0
            self.animateLayer.removeFromSuperlayer()
            self.animateLayer.removeAllAnimations()
            self.largeCircleView.transform = .identity
            self.smallCircleView.transform = .identity
        }
    }
    
    private func playRecordVideo(fileUrl: URL) {
        haveRecordVideo?()
        stopRunning()
        let asset = AVURLAsset(url: fileUrl)
        let playerItem = AVPlayerItem(asset: asset)
        let player = AVPlayer(playerItem: playerItem)
        avPlayer = C7CollectorVideo(player: player, delegate: self)
        avPlayer?.filters = self.filters
        
        avPlayer?.play()
    }
    
    public func saveVideoToAlbum() {
        if let fileUrl = self.videoUrl {
            cameraConfig.hudShow()
            let timeRange = CMTimeRange(start: CMTime(seconds: Double(filterConfig.minRecordDuration), preferredTimescale: 600),
                                        duration: CMTime(seconds: Double(filterConfig.maxRecordDuration - filterConfig.minRecordDuration), preferredTimescale: 600))
            Task { [weak self] in
                guard let self else { return }
                do {
                    // English: Use the native AVFoundation exporter; the old Kakapos path is no longer required.
                    // Español: Usa el exportador nativo de AVFoundation; la ruta antigua de Kakapos ya no es necesaria.
                    // 中文：使用 AVFoundation 原生导出器，不再依赖旧的 Kakapos 路径。
                    let outputURL = try await PTC7VideoExportService.export(assetURL: fileUrl,
                                                                              timeRange: timeRange,
                                                                              optimizeForNetworkUse: false,
                                                                              filters: self.filters)
                    self.rotateVideo(inputURL: outputURL) { [weak self] error in
                        Task { @MainActor in
                            guard let self else { return }
                            if let error {
                                PTNSLogConsole(error.localizedDescription, levelType: .error, loggerType: .media)
                            } else {
                                self.savedVideo?()
                            }
                            self.cameraConfig.hudHide()
                        }
                    }
                } catch {
                    PTNSLogConsole(error.localizedDescription, levelType: .error, loggerType: .media)
                    self.cameraConfig.hudHide()
                }
            }
        }
    }
    
    public func resetCameraView() {
        avPlayer?.pause()
        startRunning()
    }
    
    func rotateVideo(inputURL: URL, completion: @escaping @Sendable (Error?) -> Void) {
        // 开启异步任务
        Task {
            do {
                let asset = AVURLAsset(url: inputURL)
                let _ = AVMutableComposition()
                
                // 🌟 iOS 16+ 适配：异步获取视频轨道
                let tracks = try await asset.loadTracks(withMediaType: .video)
                guard let videoTrack = tracks.first else {
                    completion(NSError(domain: "RotateVideo", code: -1, userInfo: [NSLocalizedDescriptionKey: "Failed to get video track"]))
                    return
                }
                
                // 🌟 iOS 16+ 适配：异步获取视频轨道的尺寸、帧率和总体时长
                let naturalSize = try await videoTrack.load(.naturalSize)
                let minFrameDuration = try await videoTrack.load(.minFrameDuration)
                let duration = try await asset.load(.duration)
                
                let videoComposition = AVMutableVideoComposition()
                // 注意宽高调换，因为是旋转 90 度
                videoComposition.renderSize = CGSize(width: naturalSize.height, height: naturalSize.width)
                videoComposition.frameDuration = minFrameDuration
                
                let instruction = AVMutableVideoCompositionInstruction()
                instruction.timeRange = CMTimeRange(start: .zero, duration: duration)
                
                let transformer = AVMutableVideoCompositionLayerInstruction(assetTrack: videoTrack)
                let t1 = CGAffineTransform(translationX: naturalSize.height, y: 0)
                let t2 = t1.rotated(by: .pi / 2)
                transformer.setTransform(t2, at: .zero)
                
                instruction.layerInstructions = [transformer]
                videoComposition.instructions = [instruction]
                
                guard let exportSession = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else {
                    completion(NSError(domain: "RotateVideo", code: -1, userInfo: [NSLocalizedDescriptionKey: "Failed to create export session"]))
                    return
                }
                
                let outputURL = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString).appendingPathExtension("mp4")
                
                exportSession.videoComposition = videoComposition
                exportSession.outputFileType = .mp4
                exportSession.outputURL = outputURL
                
                // 异步等待导出完成
                await exportSession.export()
                
                if let error = exportSession.error {
                    completion(error)
                } else {
                    // 回到原始逻辑，保存到相册
                    PTMediaSaveService.save(videoURL: outputURL) { result in
                        switch result {
                        case .success:
                            try? FileManager.default.removeItem(at: outputURL)
                            try? FileManager.default.removeItem(at: inputURL)
                            completion(nil)
                        case .failure(let saveError):
                            let error = NSError(domain: "C7CollectorCamera",
                                                 code: 502,
                                                 userInfo: [NSLocalizedDescriptionKey: saveError.localizedDescription])
                            completion(error)
                        }
                    }
                }
            } catch {
                // 捕获任何 load 抛出的异步错误
                completion(error)
            }
        }
    }
}

extension C7CollectorCamera: @preconcurrency CAAnimationDelegate {
    public func animationDidStop(_ anim: CAAnimation, finished flag: Bool) {
        if anim is CAAnimationGroup {
            focusCursorView.alpha = 0
            focusCursorView.layer.removeAllAnimations()
            isAdjustingFocusPoint = false
        } else {
            finishRecord()
        }
    }
}

extension C7CollectorCamera: @preconcurrency C7CollectorImageDelegate {
    public func preview(_ collector: C7Collector, fliter image: C7Image) {
        self.showedImageView.image = image.rotated(by: 90)
    }
}

extension UIImage {
    func rotated(by degrees: CGFloat) -> UIImage? {
        let radians = degrees * .pi / 180
        var newSize = CGRect(origin: .zero, size: self.size)
            .applying(CGAffineTransform(rotationAngle: radians)).integral.size
        // Ensure the new size has even dimensions to avoid rendering issues
        newSize.width = floor(newSize.width / 2) * 2
        newSize.height = floor(newSize.height / 2) * 2
        
        guard newSize.width > 0, newSize.height > 0,
              newSize.width.isFinite, newSize.height.isFinite,
              newSize.width * newSize.height <= 16_777_216 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = self.scale.isFinite && self.scale > 0 ? self.scale : 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: newSize, format: format).image { context in
            context.cgContext.translateBy(x: newSize.width / 2, y: newSize.height / 2)
            context.cgContext.rotate(by: radians)
            self.draw(in: CGRect(x: -self.size.width / 2,
                                 y: -self.size.height / 2,
                                 width: self.size.width,
                                 height: self.size.height))
        }
    }
}
