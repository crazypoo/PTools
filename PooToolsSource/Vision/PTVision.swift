//
//  PTVision.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 23/4/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import UIKit
import Vision
import VisionKit
import ObjectiveC
#if SWIFT_PACKAGE
import ptools
#endif

@MainActor
public struct PTVisionTextResult {
    public let text: String
    public let observations: [VNRecognizedTextObservation]
    
    public init(text: String, observations: [VNRecognizedTextObservation]) {
        self.text = text
        self.observations = observations
    }
}

// English: Vision observations are system-owned references kept in a narrow callback bridge.
// Español: Las observaciones de Vision son referencias del sistema conservadas en un puente de callback estrecho.
// 中文：Vision observation 是系统管理的引用对象，仅在窄范围回调桥接中传递。
private struct PTObservationBox: @unchecked Sendable {
    let items: [VNRecognizedTextObservation]
}

private struct PTVisionTextPayload: @unchecked Sendable {
    let text: String
    let observations: PTObservationBox
}

private final class PTVisionOnce<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var didFinish = false
    private let handler: @Sendable (Value) -> Void

    init(handler: @escaping @Sendable (Value) -> Void) {
        self.handler = handler
    }

    func finish(_ value: Value) {
        lock.lock()
        guard !didFinish else {
            lock.unlock()
            return
        }
        didFinish = true
        lock.unlock()
        handler(value)
    }
}

private enum PTVisionRecognitionError: Error {
    case invalidImage
}

private final class PTVisionImageViewState: NSObject {
    var generation: UInt = 0
    var task: Task<Void, Never>?
}

private final class PTVisionRequestCancellationBox: @unchecked Sendable {
    private let lock = NSLock()
    private var request: VNRecognizeTextRequest?
    private var isCancelled = false
    private var cancellationHandler: (() -> Void)?

    func install(request: VNRecognizeTextRequest) {
        lock.lock()
        if isCancelled {
            lock.unlock()
            request.cancel()
            return
        }
        self.request = request
        lock.unlock()
    }

    func installCancellationHandler(_ handler: @escaping () -> Void) {
        lock.lock()
        if isCancelled {
            lock.unlock()
            handler()
            return
        }
        cancellationHandler = handler
        lock.unlock()
    }

    func cancel() {
        lock.lock()
        isCancelled = true
        let request = self.request
        let handler = cancellationHandler
        self.request = nil
        cancellationHandler = nil
        lock.unlock()
        request?.cancel()
        handler?()
    }
}

// The associated-object key is only accessed from the UIImageView APIs, which
// are MainActor-isolated. Keeping the key on that same actor avoids exposing a
// mutable global address to Swift 6's strict-concurrency checker.
@MainActor
private enum PTVisionAssociatedKeys {
    static var imageViewState: UInt8 = 0
}

public final class PTVision: NSObject {
    
    // English: Keep the legacy entry point without storing a non-Sendable global singleton.
    // Español: Conserva la entrada heredada sin almacenar un singleton global no Sendable.
    // 中文：保留旧入口，但不再存储不可 Sendable 的全局单例。
    public static var share: PTVision {
        PTVision()
    }
    
    // 私有化初始化方法，确保单例的纯粹性
    private override init() {
        super.init()
    }

    // MARK: - 识别二维码
    // 为跨线程回调添加 @Sendable 标记
    public static func funcQRCode(withImage image: UIImage,
                                  type: VNBarcodeSymbology = .qr,
                                  callback: @escaping @Sendable (String) -> Void) {
        guard let cgImage = image.cgImage else {
            PTNSLogConsole("Failed to extract CGImage from UIImage")
            callback("")
            return
        }

        let completion = PTVisionOnce<String>(handler: callback)
        Task.detached(priority: .userInitiated) {
            let barcodeRequest = VNDetectBarcodesRequest { request, error in
                if let error {
                    PTNSLogConsole("Barcode detection failed: \(error)")
                    completion.finish("")
                    return
                }
                guard let results = request.results as? [VNBarcodeObservation] else {
                    PTNSLogConsole("No barcodes detected")
                    completion.finish("")
                    return
                }

                for barcode in results {
                    if barcode.symbology == type {
                        let payload = barcode.payloadStringValue ?? ""
                        completion.finish(payload)
                        return
                    }
                }
                completion.finish("")
            }

            let requestHandler = VNImageRequestHandler(cgImage: cgImage, options: [:])

            do {
                try requestHandler.perform([barcodeRequest])
            } catch {
                PTNSLogConsole("Failed to perform barcode detection request: \(error)")
                completion.finish("")
            }
        }
    }
        
    // MARK: - OCR查找文字方法(UIImage) (Async/Await)
    @MainActor
    public static func findText(withImage image: UIImage,
                                revision: Int = VNRecognizeTextRequestRevision2,
                                recognitionLanguages: [String] = ["zh-cn","zh-Hant","zh-Hans","en","es"]) async throws -> PTVisionTextResult {
        let payload = try await performTextRecognition(image: image,
                                                       revision: revision,
                                                       recognitionLanguages: recognitionLanguages)
        return PTVisionTextResult(text: payload.text, observations: payload.observations.items)
    }
    
    // MARK: - OCR查找文字方法(UIImage) (Closure)
    public func findText(withImage image: UIImage,
                         revision: Int = VNRecognizeTextRequestRevision2,
                         recognitionLanguages: [String] = ["zh-cn","zh-Hant","zh-Hans","en","es"],
                         resultBlock: (@MainActor @Sendable (_ resultText: String, _ textObservations: [VNRecognizedTextObservation]) -> Void)?) {
        
        Task { @MainActor in
            do {
                let payload = try await Self.performTextRecognition(image: image,
                                                                     revision: revision,
                                                                     recognitionLanguages: recognitionLanguages)
                resultBlock?(payload.text, payload.observations.items)
            } catch {
                PTNSLogConsole("Failed to perform text detection request: \(error)", levelType: .error, loggerType: .vision)
                resultBlock?("", [])
            }
        }
    }
    
    // MARK: - OCR查找文字方法(UIImageView) (Async/Await)
    // 4. 涉及 UIImageView 的 API 必须强制 @MainActor 隔离
    @MainActor
    public static func findText(withImageView image: UIImageView,
                                revision: Int = VNRecognizeTextRequestRevision2,
                                recognitionLanguages: [String] = ["zh-cn","zh-Hant","zh-Hans","en","es"]) async throws -> String {
        guard let source = image.image else { throw PTVisionRecognitionError.invalidImage }
        let result = try await findText(withImage: source,
                                        revision: revision,
                                        recognitionLanguages: recognitionLanguages)
        return result.text
    }
    
    // MARK: - OCR查找文字方法(UIImageView) (Closure)
    @MainActor
    public func findText(withImageView imageView: UIImageView,
                         revision: Int = VNRecognizeTextRequestRevision2,
                         resultBlock: (@Sendable (_ resultText: String) -> Void)?) {
        findText(withImageView: imageView,
                 revision: revision,
                 recognitionLanguages: ["zh-cn", "zh-Hant", "zh-Hans", "en", "es"],
                 resultBlock: resultBlock)
    }

    @MainActor
    public func findText(withImageView imageView: UIImageView,
                         revision: Int = VNRecognizeTextRequestRevision2,
                         recognitionLanguages: [String] = ["zh-cn","zh-Hant","zh-Hans","en","es"],
                         resultBlock: (@Sendable (_ resultText: String) -> Void)?) {
        let state: PTVisionImageViewState
        if let existing = objc_getAssociatedObject(imageView, &PTVisionAssociatedKeys.imageViewState) as? PTVisionImageViewState {
            state = existing
        } else {
            state = PTVisionImageViewState()
            objc_setAssociatedObject(imageView, &PTVisionAssociatedKeys.imageViewState, state, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
        state.task?.cancel()
        state.generation &+= 1
        let generation = state.generation
        imageView.layer.sublayers?.filter { $0.name == "PTVisionTextHighlight" }.forEach { $0.removeFromSuperlayer() }

        guard let image = imageView.image else {
            state.task = nil
            PTNSLogConsole("ImageView does not contain an image", levelType: .error, loggerType: .vision)
            resultBlock?("")
            return
        }

        state.task = Task { @MainActor [weak self, weak imageView] in
            guard let imageView else { return }
            do {
                let payload = try await Self.performTextRecognition(image: image,
                                                                     revision: revision,
                                                                     recognitionLanguages: recognitionLanguages)
                guard let currentState = objc_getAssociatedObject(imageView, &PTVisionAssociatedKeys.imageViewState) as? PTVisionImageViewState,
                      currentState.generation == generation,
                      imageView.image === image else { return }
                resultBlock?(payload.text)
                let textLayers = self?.addShapeToText(observations: payload.observations.items, textImageView: imageView) ?? []
                textLayers.forEach { imageView.layer.addSublayer($0) }
            } catch {
                guard let currentState = objc_getAssociatedObject(imageView, &PTVisionAssociatedKeys.imageViewState) as? PTVisionImageViewState,
                      currentState.generation == generation,
                      imageView.image === image else { return }
                resultBlock?("")
            }
            if let currentState = objc_getAssociatedObject(imageView, &PTVisionAssociatedKeys.imageViewState) as? PTVisionImageViewState,
               currentState.generation == generation {
                currentState.task = nil
            }
        }
    }

    private static func performTextRecognition(image: UIImage,
                                               revision: Int,
                                               recognitionLanguages: [String]) async throws -> PTVisionTextPayload {
        guard let cgImage = image.cgImage else { throw PTVisionRecognitionError.invalidImage }
        let cancellation = PTVisionRequestCancellationBox()
        return try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { continuation in
            let once = PTVisionOnce<Result<PTVisionTextPayload, Error>> { result in
                continuation.resume(with: result)
            }
            cancellation.installCancellationHandler {
                once.finish(.failure(CancellationError()))
            }
            Task.detached(priority: .userInitiated) {
                let request = VNRecognizeTextRequest { request, error in
                    if let error {
                        once.finish(.failure(error))
                        return
                    }
                    let observations = (request.results as? [VNRecognizedTextObservation]) ?? []
                    let text = observations.map { $0.topCandidates(1).first?.string ?? "" }
                        .filter { !$0.isEmpty }
                        .joined(separator: "\n")
                    once.finish(.success(PTVisionTextPayload(text: text,
                                                             observations: PTObservationBox(items: observations))))
                }
                request.recognitionLanguages = recognitionLanguages
                request.recognitionLevel = .accurate
                request.revision = revision
                cancellation.install(request: request)
                do {
                    try VNImageRequestHandler(cgImage: cgImage, options: [:]).perform([request])
                } catch {
                    once.finish(.failure(error))
                }
            }
            }
        }, onCancel: {
            cancellation.cancel()
        })
    }
    
    // 辅助 UI 绘制的方法，标记为 @MainActor
    @MainActor
    private func addShapeToText(observations: [VNRecognizedTextObservation], textImageView: UIImageView) -> [CAShapeLayer] {
        return observations.map { observation in
            let bounds = observation.boundingBox
            let layerFrame = CGRect(
                x: bounds.origin.x * textImageView.bounds.width,
                y: (1 - bounds.origin.y) * textImageView.bounds.height - bounds.height * textImageView.bounds.height,
                width: bounds.width * textImageView.bounds.width,
                height: bounds.height * textImageView.bounds.height
            )

            let layer = CAShapeLayer()
            layer.name = "PTVisionTextHighlight"
            layer.frame = layerFrame
            // English: Use the public randomColor API exported by the Core color extension.
            // Español: Usa la API pública randomColor exportada por la extensión de colores de Core.
            // 中文：使用 Core 颜色扩展导出的公开 randomColor API。
            layer.borderColor = UIColor.randomColor.cgColor
            layer.borderWidth = 1
            layer.cornerRadius = 2
            return layer
        }
    }
}
