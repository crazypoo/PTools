//
//  PHAsset+PTEX.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 28/11/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import Photos
import MobileCoreServices
import UIKit
import PhotosUI
import os.lock

extension PHAsset: PTProtocolCompatible {}

// English: Keep the public wrapper explicit outside the public extension to preserve the API inventory without a redundant-access warning.
// Español: Mantén explícito el wrapper público fuera de la extensión pública para conservar el inventario API sin una advertencia de acceso redundante.
// 中文：将公开包装器放在公开扩展之外，保留 API 清单并消除冗余访问级别警告。
extension PHAsset {
    public struct PTSendableAVAsset: @unchecked Sendable {
        public let asset: AVAsset
    }
}

// PhotoKit can deliver the export-session request on a non-main queue while
// AVAssetExportSession finishes on another queue. Keep every mutable export
// owner on MainActor and identify it by request UUID so a later export cannot
// cancel, complete, or report progress for an earlier one.
@MainActor
private final class PTPHAssetExportRegistry {
    private(set) var operations: [UUID: PTPHAssetExportOperation] = [:]
    private(set) var currentID: UUID?

    func insert(_ operation: PTPHAssetExportOperation) {
        operations[operation.id] = operation
        currentID = operation.id
    }

    func operation(for id: UUID) -> PTPHAssetExportOperation? {
        operations[id]
    }

    func currentOperation() -> PTPHAssetExportOperation? {
        guard let currentID else { return nil }
        return operations[currentID]
    }

    func complete(_ id: UUID, result: PHAsset.PTSendableAVAsset?) {
        guard let operation = operations[id], !operation.didFinish else { return }
        operation.finish(result)
        operations.removeValue(forKey: id)
        if currentID == id {
            currentID = nil
        }
    }

    func cancelCurrent() {
        guard let operation = currentOperation() else { return }
        operation.session?.cancelExport()
        operation.progressTask?.cancel()
        complete(operation.id, result: nil)
    }
}

@MainActor
private final class PTPHAssetExportOperation {
    let id: UUID
    let progressHandler: @Sendable (Float) -> Void
    let completion: @Sendable (PHAsset.PTSendableAVAsset?) -> Void
    var session: AVAssetExportSession?
    var progressTask: Task<Void, Never>?
    var didFinish = false

    init(id: UUID = UUID(),
         progressHandler: @escaping @Sendable (Float) -> Void,
         completion: @escaping @Sendable (PHAsset.PTSendableAVAsset?) -> Void) {
        self.id = id
        self.progressHandler = progressHandler
        self.completion = completion
    }

    func startMonitoring() {
        progressTask?.cancel()
        progressTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self, let session = self.session, !self.didFinish else { return }
                let progress = session.progress
                self.progressHandler(progress)
                if progress >= 1.0 || session.status == .completed || session.status == .failed || session.status == .cancelled {
                    return
                }
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }
    }

    func finish(_ result: PHAsset.PTSendableAVAsset?) {
        guard !didFinish else { return }
        didFinish = true
        progressTask?.cancel()
        progressTask = nil
        completion(result)
    }
}

// English: This lock protects the PhotoKit request ID and continuation until either result or cancellation wins.
// Español: Este bloqueo protege el ID de PhotoKit y la continuación hasta que gane el resultado o la cancelación.
// 中文：这个锁保护 PhotoKit 请求 ID 和 continuation，确保结果与取消只有一个能够完成请求。
private struct PTAsyncImageRequestState: Sendable {
    var requestID = PHInvalidImageRequestID
    var continuation: CheckedContinuation<UIImage?, Never>?
    var didFinish = false
}

private struct PTAsyncAVURLRequestState: Sendable {
    var requestID = PHInvalidImageRequestID
    var continuation: CheckedContinuation<URL?, Error>?
    var didFinish = false
}

private struct PTAsyncLivePhotoRequestState: Sendable {
    var requestID = PHInvalidImageRequestID
    var continuation: CheckedContinuation<PHLivePhoto?, Never>?
    var didFinish = false
}

public extension PHAsset {
    // 使用 objc_Association 来存储状态
    @MainActor
    private struct AssociatedKeys {
        static var requestID = 1
        static var exportRegistry = 4
    }
    
    private struct PTSendableExportSession: @unchecked Sendable {
        let session: AVAssetExportSession
    }

    // 🌟 修改：接收 PTSendableExportSession 包装器
    @MainActor private func startExportProgressMonitoring(sendableSession: PTSendableExportSession, progressHandler: @escaping @Sendable (Float) -> Void) {
        // Kept as a source-compatible helper for older callers. New exports
        // are owned by PTPHAssetExportOperation and do not share this task.
        exportTask = Task { @MainActor in
            while !Task.isCancelled {
                let progress = sendableSession.session.progress
                progressHandler(progress)
                if progress >= 1.0 || sendableSession.session.status == .completed || sendableSession.session.status == .failed || sendableSession.session.status == .cancelled {
                    return
                }
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }
    }

    @MainActor private var exportRegistry: PTPHAssetExportRegistry {
        if let registry = objc_getAssociatedObject(self, &AssociatedKeys.exportRegistry) as? PTPHAssetExportRegistry {
            return registry
        }
        let registry = PTPHAssetExportRegistry()
        objc_setAssociatedObject(self, &AssociatedKeys.exportRegistry, registry, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        return registry
    }
    
    @MainActor var requestID: PHImageRequestID? {
        get {
            return objc_getAssociatedObject(self, &AssociatedKeys.requestID) as? PHImageRequestID
        }
        set {
            objc_setAssociatedObject(self, &AssociatedKeys.requestID, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }
    
    @MainActor var exportSession: AVAssetExportSession? {
        get {
            return exportRegistry.currentOperation()?.session
        }
        set {
            exportRegistry.currentOperation()?.session = newValue
        }
    }

    // 🌟 将原本的 exportTimer 改为 exportTask
    @MainActor var exportTask: Task<Void, Never>? {
        get {
            return exportRegistry.currentOperation()?.progressTask
        }
        set {
            exportRegistry.currentOperation()?.progressTask = newValue
        }
    }
    
    // 🌟 修复 2：将 progressHandler 标记为 @Sendable，并使用 withCheckedContinuation
    @MainActor
    func convertPHAssetToAVAsset(progressHandler: @escaping @Sendable (Float) -> Void) async throws -> AVAsset? {
        
        // continuation 期待返回安全的 PTSendableAVAsset? 类型
        let safeResult = await withCheckedContinuation { continuation in
            self.convertPHAssetToAVAsset(progress: { progress in
                progressHandler(progress)
            }, completion: { safeAssetWrapper in
                // 此时 safeAssetWrapper 是 Sendable 的，跨越隔离边界绝对安全！
                continuation.resume(returning: safeAssetWrapper)
            })
        }
        
        // 当代码执行到这里，我们已经安全地回到了 @MainActor 隔离区。
        // 现在可以放心地将原始的 AVAsset 剥离出来并返回了。
        return safeResult?.asset
    }

    // 🌟 修改：将 completion 的参数改为我们新建的安全包装器 PTSendableAVAsset?
    @MainActor func convertPHAssetToAVAsset(progress: @escaping @Sendable (Float) -> Void,
                                 completion: @escaping @Sendable (PTSendableAVAsset?) -> Void) {
        let registry = exportRegistry
        let operation = PTPHAssetExportOperation(progressHandler: progress, completion: completion)
        registry.insert(operation)
        
        let options = PHVideoRequestOptions()
        options.version = .original
        options.isNetworkAccessAllowed = true
        
        PHImageManager.default().requestExportSession(forVideo: self, options: options, exportPreset: AVAssetExportPresetHighestQuality) { [weak self] exportSession, _ in
            Task { @MainActor [weak self] in
                guard let _ = self, let current = registry.operation(for: operation.id), !current.didFinish else {
                    exportSession?.cancelExport()
                    return
                }
                guard let exportSession else {
                    PTNSLogConsole("导出会话创建失败")
                    registry.complete(operation.id, result: nil)
                    return
                }

                let outputURL = FileManager.default.temporaryDirectory
                    .appendingPathComponent("\(UUID().uuidString).mov")
                exportSession.outputURL = outputURL
                exportSession.outputFileType = .mov
                current.session = exportSession
                current.startMonitoring()

                let safeSession = PTSendableExportSession(session: exportSession)
                exportSession.exportAsynchronously {
                    Task { @MainActor in
                        guard let current = registry.operation(for: operation.id), !current.didFinish else { return }
                        switch safeSession.session.status {
                        case .completed:
                            let asset = AVAsset(url: outputURL)
                            registry.complete(operation.id, result: PTSendableAVAsset(asset: asset))
                        case .failed, .cancelled:
                            try? FileManager.default.removeItem(at: outputURL)
                            registry.complete(operation.id, result: nil)
                        default:
                            break
                        }
                    }
                }
            }
        }
    }

    // 🌟 修复 3：使用 Swift 并发中的 Task 替代 Timer，彻底解决后台线程无法触发定时器的问题
    @MainActor private func startExportProgressMonitoring(exportSession: AVAssetExportSession, progressHandler: @escaping @Sendable (Float) -> Void) {
        let task = Task { @MainActor [weak exportSession] in
            while !Task.isCancelled {
                guard let session = exportSession else { return }
                progressHandler(session.progress)
                if session.progress >= 1.0 || session.status == .completed || session.status == .failed || session.status == .cancelled {
                    return
                }
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }
        exportRegistry.currentOperation()?.progressTask = task
    }

    // MARK: - PHAsset 转换为 AVURLAsset
    func converPHAssetToAVURLAsset(version: PHVideoRequestOptionsVersion = .current,
                                   supportIcloud: Bool = true,
                                   deliveryMode: PHVideoRequestOptionsDeliveryMode = .highQualityFormat,
                                   completion: @escaping @Sendable (AVURLAsset?) -> Void) {
        let options = PHVideoRequestOptions()
        options.version = version
        options.isNetworkAccessAllowed = supportIcloud
        options.deliveryMode = deliveryMode
        
        PHImageManager.default().requestAVAsset(forVideo: self, options: options) { avAsset, _, _ in
            if let urlAsset = avAsset as? AVURLAsset {
                completion(urlAsset)
            } else {
                completion(nil)
            }
        }
    }
            
    func converPHAssetToAVURLAssetAsync() async -> AVURLAsset? {
        try? await converPHAssetToAVURLAssetURLAsync().map(AVURLAsset.init(url:))
    }

    // English: Make PhotoKit AVAsset preparation cancellable so an abandoned upload does not keep a request alive.
    // Español: Hace cancelable la preparación de AVAsset de PhotoKit para que una carga abandonada no mantenga la solicitud.
    // 中文：让 PhotoKit AVAsset 准备支持取消，避免放弃上传后请求继续存活。
    func converPHAssetToAVURLAssetURLAsync() async throws -> URL? {
        let state = OSAllocatedUnfairLock(initialState: PTAsyncAVURLRequestState())
        return try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL?, Error>) in
                let shouldResumeImmediately = state.withLock { state -> Bool in
                    guard !state.didFinish else { return true }
                    state.continuation = continuation
                    return false
                }
                guard !shouldResumeImmediately else {
                    continuation.resume(returning: nil)
                    return
                }

                let options = PHVideoRequestOptions()
                options.version = .current
                options.isNetworkAccessAllowed = true
                let requestID = PHImageManager.default().requestAVAsset(forVideo: self, options: options) { asset, _, _ in
                    let continuation = state.withLock { state -> CheckedContinuation<URL?, Error>? in
                        guard !state.didFinish else { return nil }
                        state.didFinish = true
                        state.requestID = PHInvalidImageRequestID
                        let continuation = state.continuation
                        state.continuation = nil
                        return continuation
                    }
                    continuation?.resume(returning: (asset as? AVURLAsset)?.url)
                }

                let shouldCancelImmediately = state.withLock { state -> Bool in
                    guard !state.didFinish else { return true }
                    state.requestID = requestID
                    return false
                }
                if shouldCancelImmediately, requestID != PHInvalidImageRequestID {
                    PHImageManager.default().cancelImageRequest(requestID)
                }
            }
        }, onCancel: {
            Task { @MainActor in
                let cancellation = state.withLock { state -> (PHImageRequestID, CheckedContinuation<URL?, Error>?) in
                    guard !state.didFinish else {
                        return (PHInvalidImageRequestID, nil)
                    }
                    state.didFinish = true
                    let requestID = state.requestID
                    state.requestID = PHInvalidImageRequestID
                    let continuation = state.continuation
                    state.continuation = nil
                    return (requestID, continuation)
                }
                if cancellation.0 != PHInvalidImageRequestID {
                    PHImageManager.default().cancelImageRequest(cancellation.0)
                }
                cancellation.1?.resume(throwing: CancellationError())
            }
        })
    }
    
    // 🌟 修复 4：适配新的 Task 取消机制
    @MainActor func calcelExport() {
        exportRegistry.cancelCurrent()
    }
    
    // MARK: - LivePhoto 转换 Image
    func convertLivePhotoToImage(completion: @escaping @Sendable (UIImage?) -> Void) {
        let imageManager = PHImageManager.default()
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.isSynchronous = true

        imageManager.requestImage(for: self,
                                  targetSize: CGSize(width: self.pixelWidth, height: self.pixelHeight),
                                  contentMode: .aspectFit,
                                  options: options) { (image, _) in
            completion(image)
        }
    }
    
    func convertLivePhotoToImageAsync() async -> UIImage? {
        await withCheckedContinuation { continuation in
            convertLivePhotoToImage { image in
                continuation.resume(returning: image)
            }
        }
    }
    
    /// 导出 PHAsset 视频为临时文件
    func exportVideo(version: PHVideoRequestOptionsVersion = .current,
                     supportIcloud: Bool = true,
                     deliveryMode: PHVideoRequestOptionsDeliveryMode = .highQualityFormat,
                     completion: @escaping @Sendable (URL?) -> Void) {
        let options = PHVideoRequestOptions()
        options.version = version
        options.isNetworkAccessAllowed = supportIcloud
        options.deliveryMode = deliveryMode

        PHImageManager.default().requestExportSession(forVideo: self, options: options, exportPreset: AVAssetExportPresetHighestQuality) { exportSession, _ in
            guard let session = exportSession else {
                DispatchQueue.main.async { completion(nil) }
                return
            }

            let outputURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mp4")

            session.outputURL = outputURL
            session.outputFileType = .mp4
            session.shouldOptimizeForNetworkUse = true
            
            // 🌟 修复关键点：使用我们在上一步创建的安全包装器
            let safeSession = PTSendableExportSession(session: session)

            // 启动异步导出
            session.exportAsynchronously {
                DispatchQueue.main.async {
                    // 🌟 在跨线程的闭包内部，统一通过 safeSession 读取状态，避免直接捕获 session
                    switch safeSession.session.status {
                    case .completed:
                        PTNSLogConsole("✅ 导出成功: \(outputURL)")
                        completion(outputURL)
                    case .failed, .cancelled:
                        PTNSLogConsole("❌ 导出失败: \(safeSession.session.error?.localizedDescription ?? "未知错误")")
                        completion(nil)
                    default:
                        break
                    }
                }
            }
        }
    }

    // English: Keep the PhotoKit request ID in a locked state so Task cancellation reaches PhotoKit.
    // Español: Mantiene el ID de solicitud de PhotoKit en un estado protegido para propagar la cancelación.
    // 中文：将 PhotoKit 请求 ID 保存在受锁保护的状态中，让 Task 取消能够传递到 PhotoKit。
    @MainActor
    func asyncImage() async -> UIImage? {
        let state = OSAllocatedUnfairLock(initialState: PTAsyncImageRequestState())

        return await withTaskCancellationHandler(operation: {
            await withCheckedContinuation { (continuation: CheckedContinuation<UIImage?, Never>) in
                let shouldResumeImmediately = state.withLock { state -> Bool in
                    guard !state.didFinish else { return true }
                    state.continuation = continuation
                    return false
                }
                guard !shouldResumeImmediately else {
                    continuation.resume(returning: nil)
                    return
                }

                let options = PHImageRequestOptions()
                options.deliveryMode = .highQualityFormat
                options.version = .current
                options.isNetworkAccessAllowed = true
                options.resizeMode = .fast
                let requestID = PHImageManager.default().requestImage(for: self,
                                                                       targetSize: PHImageManagerMaximumSize,
                                                                       contentMode: .aspectFit,
                                                                       options: options) { image, info in
                    let isCancelled = info?[PHImageCancelledKey] as? Bool ?? false
                    let isDegraded = info?[PHImageResultIsDegradedKey] as? Bool ?? false
                    guard isCancelled || !isDegraded else { return }
                    let continuation = state.withLock { state -> CheckedContinuation<UIImage?, Never>? in
                        guard !state.didFinish else { return nil }
                        state.didFinish = true
                        state.requestID = PHInvalidImageRequestID
                        let continuation = state.continuation
                        state.continuation = nil
                        return continuation
                    }
                    continuation?.resume(returning: isCancelled ? nil : image)
                }

                let shouldCancelImmediately = state.withLock { state -> Bool in
                    guard !state.didFinish else { return true }
                    state.requestID = requestID
                    return false
                }
                if shouldCancelImmediately, requestID != PHInvalidImageRequestID {
                    PHImageManager.default().cancelImageRequest(requestID)
                }
            }
        }, onCancel: {
            Task { @MainActor in
                let cancellation = state.withLock { state -> (PHImageRequestID, CheckedContinuation<UIImage?, Never>?) in
                    guard !state.didFinish else {
                        return (PHInvalidImageRequestID, nil)
                    }
                    state.didFinish = true
                    let requestID = state.requestID
                    state.requestID = PHInvalidImageRequestID
                    let continuation = state.continuation
                    state.continuation = nil
                    return (requestID, continuation)
                }
                if cancellation.0 != PHInvalidImageRequestID {
                    PHImageManager.default().cancelImageRequest(cancellation.0)
                }
                cancellation.1?.resume(returning: nil)
            }
        })
    }
}

public extension PTPOP where Base: PHAsset {
    var isInCloud: Bool {
        guard let resource = resource else { return false }
        return !(resource.value(forKey: "locallyAvailable") as? Bool ?? true)
    }

    var isGif: Bool {
        guard let filename = filename else { return false }
        return filename.hasSuffix("GIF")
    }
    
    var filename: String? {
        base.value(forKey: "filename") as? String
    }
    
    var resource: PHAssetResource? {
        PHAssetResource.assetResources(for: base).first
    }
    
    // MARK: - 判断是否为 LivePhoto
    func isLivePhoto() -> Bool {
        return base.mediaSubtypes.contains(.photoLive)
    }
        
    func convertPHAssetToPHLivePhoto(completion: @escaping @Sendable (PHLivePhoto?) -> Void) {
        guard base.pt.isLivePhoto() else {
            completion(nil)
            return
        }

        let options = PHLivePhotoRequestOptions()
        options.isNetworkAccessAllowed = true
        let completionGate = PTCompletionGate()

        PHImageManager.default().requestLivePhoto(for: base, targetSize: PHImageManagerMaximumSize, contentMode: .aspectFit, options: options) { livePhoto, info in
            let isCancelled = info?[PHImageCancelledKey] as? Bool ?? false
            let isDegraded = info?[PHImageResultIsDegradedKey] as? Bool ?? false
            // PhotoKit may deliver a degraded preview before the final asset.
            // Ignore the preview; only the terminal callback may complete the
            // source-compatible callback API, and it must do so once.
            guard !isDegraded else { return }
            completionGate.complete {
                completion(isCancelled ? nil : livePhoto)
            }
        }
    }
    
    func convertPHAssetToPHLivePhotoAsync() async -> PHLivePhoto? {
        let state = OSAllocatedUnfairLock(initialState: PTAsyncLivePhotoRequestState())
        return await withTaskCancellationHandler(operation: {
            await withCheckedContinuation { (continuation: CheckedContinuation<PHLivePhoto?, Never>) in
                let shouldResumeImmediately = state.withLock { state -> Bool in
                    guard !state.didFinish else { return true }
                    state.continuation = continuation
                    return false
                }
                guard !shouldResumeImmediately else {
                    continuation.resume(returning: nil)
                    return
                }

                let options = PHLivePhotoRequestOptions()
                options.isNetworkAccessAllowed = true
                let requestID = PHImageManager.default().requestLivePhoto(
                    // This extension is on PTPOP, so `self` is the wrapper;
                    // PhotoKit requires the wrapped PHAsset instance.
                    for: base,
                    targetSize: PHImageManagerMaximumSize,
                    contentMode: .aspectFit,
                    options: options) { livePhoto, info in
                    let isCancelled = info?[PHImageCancelledKey] as? Bool ?? false
                    let isDegraded = info?[PHImageResultIsDegradedKey] as? Bool ?? false
                    guard !isDegraded else { return }
                    let continuation = state.withLock { state -> CheckedContinuation<PHLivePhoto?, Never>? in
                        guard !state.didFinish else { return nil }
                        state.didFinish = true
                        state.requestID = PHInvalidImageRequestID
                        let continuation = state.continuation
                        state.continuation = nil
                        return continuation
                    }
                    continuation?.resume(returning: isCancelled ? nil : livePhoto)
                }
                let shouldCancelImmediately = state.withLock { state -> Bool in
                    guard !state.didFinish else { return true }
                    state.requestID = requestID
                    return false
                }
                if shouldCancelImmediately, requestID != PHInvalidImageRequestID {
                    PHImageManager.default().cancelImageRequest(requestID)
                }
            }
        }, onCancel: {
            Task { @MainActor in
                let cancellation = state.withLock { state -> (PHImageRequestID, CheckedContinuation<PHLivePhoto?, Never>?) in
                    guard !state.didFinish else { return (PHInvalidImageRequestID, nil) }
                    state.didFinish = true
                    let requestID = state.requestID
                    state.requestID = PHInvalidImageRequestID
                    let continuation = state.continuation
                    state.continuation = nil
                    return (requestID, continuation)
                }
                if cancellation.0 != PHInvalidImageRequestID {
                    PHImageManager.default().cancelImageRequest(cancellation.0)
                }
                cancellation.1?.resume(returning: nil)
            }
        })
    }
}
