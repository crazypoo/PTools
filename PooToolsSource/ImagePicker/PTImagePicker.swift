//
//  PTImagePicker.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 5/1/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import UIKit
import UniformTypeIdentifiers
@preconcurrency import PhotosUI
import ObjectiveC

#if SWIFT_PACKAGE
import ptools
import PTCameraPermission
#endif

// English: The system picker exposes one explicit media policy instead of dynamic picker settings.
// Español: El selector del sistema expone una política multimedia explícita en lugar de ajustes dinámicos.
// 中文：系统选择器通过明确的媒体策略替代动态类型配置。
public enum PTSystemMediaPickerKind: Sendable {
    case image
    case video
    case imageOrVideo
}

// English: Sendable results cross the async boundary as immutable data or a caller-owned file URL.
// Español: Los resultados Sendable cruzan el límite async como datos inmutables o una URL de archivo propiedad del llamador.
// 中文：Sendable 结果以不可变数据或由调用方持有的文件 URL 跨越异步边界。
public enum PTSystemMediaPickerResult: Sendable {
    case image(data: Data, assetIdentifier: String?)
    case video(fileURL: URL, assetIdentifier: String?)

    public var assetIdentifier: String? {
        switch self {
        case .image(_, let assetIdentifier), .video(_, let assetIdentifier):
            return assetIdentifier
        }
    }

    public var imageData: Data? {
        guard case .image(let data, _) = self else { return nil }
        return data
    }

    public var videoURL: URL? {
        guard case .video(let url, _) = self else { return nil }
        return url
    }
}

// English: Typed failures distinguish cancellation, permissions, presentation, and provider errors.
// Español: Los fallos tipados distinguen cancelación, permisos, presentación y errores del proveedor.
// 中文：类型化错误明确区分取消、权限、展示和 provider 读取失败。
public enum PTSystemMediaPickerError: Error, LocalizedError, Sendable {
    case cameraUnavailable
    case presentationUnavailable
    case permissionDenied
    case cancelled
    case unsupportedResult
    case invalidConfiguration
    case loadFailed(String)
    case temporaryFileCopyFailed(String)

    public var errorDescription: String? {
        switch self {
        case .cameraUnavailable:
            return "当前设备不支持相机"
        case .presentationUnavailable:
            return "找不到可用于展示选择器的页面"
        case .permissionDenied:
            return "相机权限未开启"
        case .cancelled:
            return "用户取消了媒体选择"
        case .unsupportedResult:
            return "选择的媒体类型不受支持"
        case .invalidConfiguration:
            return "媒体选择器配置无效"
        case .loadFailed(let message):
            return message
        case .temporaryFileCopyFailed(let message):
            return "媒体临时文件复制失败：\(message)"
        }
    }
}

// English: This MainActor-only payload keeps UIKit camera metadata at the delegate boundary.
// Español: Este contenido restringido a MainActor mantiene los metadatos UIKit en el límite del delegate.
// 中文：这个仅限 MainActor 的结果载体把 UIKit 相机 metadata 限制在 delegate 边界内。
@MainActor
public enum PTCameraCapturePayload {
    case image(UIImage)
    case video(URL)

    public static func parse(_ info: [UIImagePickerController.InfoKey: Any]) throws -> Self {
        let mediaType = info[.mediaType] as? String
        let image = info[.originalImage] as? UIImage
        let imageURL = info[.imageURL] as? URL
        let videoURL = info[.mediaURL] as? URL

        if let videoURL,
           mediaType != UTType.image.identifier,
           mediaType != UTType.livePhoto.identifier {
            return .video(videoURL)
        }

        if let image {
            return .image(image)
        }

        if let imageURL,
           let image = UIImage(contentsOfFile: imageURL.path) {
            return .image(image)
        }

        if let videoURL {
            return .video(videoURL)
        }

        throw PTSystemMediaPickerError.unsupportedResult
    }
}

// English: Use this facade for single-image, single-video, and camera selection on iOS 17+.
// Español: Usa esta fachada para seleccionar una imagen, un vídeo o la cámara en iOS 17+.
// 中文：iOS 17+ 的单图、单视频和相机选择统一使用这个门面。
@MainActor
public enum PTSystemMediaPicker {
    public static func pick(
        _ kind: PTSystemMediaPickerKind,
        from presenter: UIViewController? = nil
    ) async throws -> PTSystemMediaPickerResult {
        guard let presenter = presenter ?? PTSceneContext.currentViewController() else {
            throw PTSystemMediaPickerError.presentationUnavailable
        }

        let cancellationBox = PTSystemMediaPickerCancellationBox()
        return try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { continuation in
                let coordinator = PTSystemMediaPickerCoordinator(
                    kind: kind,
                    continuation: continuation
                )
                cancellationBox.coordinator = coordinator
                coordinator.start(from: presenter, source: .library)
                if Task.isCancelled { coordinator.cancel() }
            }
        }, onCancel: {
            PTMainActorBridge.perform { cancellationBox.cancel() }
        })
    }

    public static func capture(
        _ kind: PTSystemMediaPickerKind,
        from presenter: UIViewController? = nil
    ) async throws -> PTSystemMediaPickerResult {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            throw PTSystemMediaPickerError.cameraUnavailable
        }

        guard await requestCameraAccess() else {
            throw PTSystemMediaPickerError.permissionDenied
        }

        guard let presenter = presenter ?? PTSceneContext.currentViewController() else {
            throw PTSystemMediaPickerError.presentationUnavailable
        }

        let cancellationBox = PTSystemMediaPickerCancellationBox()
        return try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { continuation in
                let coordinator = PTSystemMediaPickerCoordinator(
                    kind: kind,
                    continuation: continuation
                )
                cancellationBox.coordinator = coordinator
                coordinator.start(from: presenter, source: .camera)
                if Task.isCancelled { coordinator.cancel() }
            }
        }, onCancel: {
            PTMainActorBridge.perform { cancellationBox.cancel() }
        })
    }

    // English: Share one camera authorization path with embedded PhotoPicker camera flows.
    // Español: Comparte una única ruta de autorización de cámara con los flujos de cámara embebidos de PhotoPicker.
    // 中文：让嵌入式 PhotoPicker 相机流程共用同一套相机授权路径。
    public static func requestCameraAccess() async -> Bool {
        switch PTPermission.camera.status {
        case .authorized:
            return true
        case .denied, .notSupported:
            return false
        case .notDetermined:
            return await withCheckedContinuation { continuation in
                PTPermission.camera.request {
                    Task { @MainActor in
                        continuation.resume(returning: PTPermission.camera.status == .authorized)
                    }
                }
            }
        }
    }
}

@MainActor
private final class PTSystemMediaPickerCoordinator: NSObject, PHPickerViewControllerDelegate, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    fileprivate enum Source {
        case library
        case camera
    }

    private let kind: PTSystemMediaPickerKind
    private let continuation: CheckedContinuation<PTSystemMediaPickerResult, Error>
    private weak var presenter: UIViewController?
    private var presentedController: UIViewController?
    private var didFinish = false

    init(kind: PTSystemMediaPickerKind,
         continuation: CheckedContinuation<PTSystemMediaPickerResult, Error>) {
        self.kind = kind
        self.continuation = continuation
        super.init()
    }

    fileprivate func start(from presenter: UIViewController, source: Source) {
        self.presenter = presenter
        let targetPresenter = topPresenter(from: presenter)

        guard targetPresenter.viewIfLoaded?.window != nil,
              !targetPresenter.isBeingDismissed,
              !targetPresenter.isBeingPresented else {
            finish(.failure(.presentationUnavailable))
            return
        }

        switch source {
        case .library:
            var configuration = PHPickerConfiguration(photoLibrary: .shared())
            configuration.selectionLimit = 1
            configuration.filter = filter(for: kind)
            configuration.preferredAssetRepresentationMode = .current

            let picker = PHPickerViewController(configuration: configuration)
            picker.delegate = self
            presentedController = picker
            objc_setAssociatedObject(
                picker,
                &PTSystemMediaPickerAssociation.key,
                self,
                .OBJC_ASSOCIATION_RETAIN_NONATOMIC
            )
            targetPresenter.present(picker, animated: true)

        case .camera:
            let picker = UIImagePickerController()
            picker.sourceType = .camera
            picker.mediaTypes = mediaTypes(for: kind)
            picker.videoQuality = .typeHigh
            picker.delegate = self
            presentedController = picker
            objc_setAssociatedObject(
                picker,
                &PTSystemMediaPickerAssociation.key,
                self,
                .OBJC_ASSOCIATION_RETAIN_NONATOMIC
            )
            targetPresenter.present(picker, animated: true)
        }
    }

    fileprivate func cancel() {
        finish(.failure(.cancelled))
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        guard let result = results.first else {
            finish(.failure(.cancelled))
            return
        }

        let provider = result.itemProvider
        switch kind {
        case .image:
            loadImage(from: provider, assetIdentifier: result.assetIdentifier)
        case .video:
            loadVideo(from: provider, assetIdentifier: result.assetIdentifier)
        case .imageOrVideo:
            if hasImageRepresentation(provider) {
                loadImage(from: provider, assetIdentifier: result.assetIdentifier)
            } else {
                loadVideo(from: provider, assetIdentifier: result.assetIdentifier)
            }
        }
    }

    func imagePickerController(_ picker: UIImagePickerController,
                               didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        guard let payload = try? PTCameraCapturePayload.parse(info) else {
            finish(.failure(.unsupportedResult))
            return
        }

        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                switch payload {
                case .image(let image):
                    guard let data = await PTMediaSaveService.encodeImageData(image) else {
                        self.finish(.failure(.loadFailed("相机图片编码失败")))
                        return
                    }
                    self.finish(.success(.image(data: data, assetIdentifier: nil)))
                case .video(let url):
                    let copiedURL = try await PTMediaTemporaryFile.copyVideoToTemporaryURLAsync(url)
                    self.finish(.success(.video(fileURL: copiedURL, assetIdentifier: nil)))
                }
            } catch let error as PTSystemMediaPickerError {
                self.finish(.failure(error))
            } catch {
                self.finish(.failure(.loadFailed(String(describing: error))))
            }
        }
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        finish(.failure(.cancelled))
    }

    private func filter(for kind: PTSystemMediaPickerKind) -> PHPickerFilter {
        switch kind {
        case .image:
            return .images
        case .video:
            return .videos
        case .imageOrVideo:
            return .any(of: [.images, .videos])
        }
    }

    private func mediaTypes(for kind: PTSystemMediaPickerKind) -> [String] {
        switch kind {
        case .image:
            return [UTType.image.identifier]
        case .video:
            return [UTType.movie.identifier]
        case .imageOrVideo:
            return [UTType.image.identifier, UTType.movie.identifier]
        }
    }

    private func hasImageRepresentation(_ provider: NSItemProvider) -> Bool {
        provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) ||
        provider.hasItemConformingToTypeIdentifier(UTType.livePhoto.identifier)
    }

    private func imageTypeIdentifier(for provider: NSItemProvider) -> String? {
        if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            return UTType.image.identifier
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.livePhoto.identifier) {
            return UTType.livePhoto.identifier
        }
        return nil
    }

    private func videoTypeIdentifier(for provider: NSItemProvider) -> String? {
        if provider.hasItemConformingToTypeIdentifier(UTType.movie.identifier) {
            return UTType.movie.identifier
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.video.identifier) {
            return UTType.video.identifier
        }
        return nil
    }

    private func loadImage(from provider: NSItemProvider, assetIdentifier: String?) {
        guard let typeIdentifier = imageTypeIdentifier(for: provider) else {
            finish(.failure(.unsupportedResult))
            return
        }

        // English: Keep the MainActor delivery closure separate from the provider callback.
        // Español: Mantén separado el cierre de entrega en MainActor del callback del proveedor.
        // 中文：将 MainActor 投递闭包与 provider 回调分离，避免捕获非 Sendable provider。
        let deliver: @MainActor @Sendable (Result<PTSystemMediaPickerResult, PTSystemMediaPickerError>) -> Void = { [weak self] result in
            self?.finish(result)
        }

        provider.loadDataRepresentation(forTypeIdentifier: typeIdentifier) { data, error in
            guard let data, !data.isEmpty else {
                let message = error?.localizedDescription ?? "图片数据读取失败"
                PTMainActorBridge.perform {
                    deliver(.failure(.loadFailed(message)))
                }
                return
            }

            PTMainActorBridge.perform {
                deliver(.success(.image(data: data, assetIdentifier: assetIdentifier)))
            }
        }
    }

    private func loadVideo(from provider: NSItemProvider, assetIdentifier: String?) {
        guard let typeIdentifier = videoTypeIdentifier(for: provider) else {
            finish(.failure(.unsupportedResult))
            return
        }

        // English: Deliver provider results through a Sendable MainActor closure.
        // Español: Entrega los resultados del proveedor mediante un cierre Sendable en MainActor.
        // 中文：通过 Sendable 的 MainActor 闭包投递 provider 结果。
        let deliver: @MainActor @Sendable (Result<PTSystemMediaPickerResult, PTSystemMediaPickerError>) -> Void = { [weak self] result in
            self?.finish(result)
        }

        provider.loadFileRepresentation(forTypeIdentifier: typeIdentifier) { url, error in
            guard let url else {
                let message = error?.localizedDescription ?? "视频文件读取失败"
                PTMainActorBridge.perform {
                    deliver(.failure(.loadFailed(message)))
                }
                return
            }

            Task { @MainActor in
                do {
                    let copiedURL = try await PTMediaTemporaryFile.copyVideoToTemporaryURLAsync(url)
                    deliver(.success(.video(fileURL: copiedURL, assetIdentifier: assetIdentifier)))
                } catch let error as PTSystemMediaPickerError {
                    deliver(.failure(error))
                } catch {
                    deliver(.failure(.temporaryFileCopyFailed(String(describing: error))))
                }
            }
        }
    }

    private func topPresenter(from presenter: UIViewController) -> UIViewController {
        var current = presenter
        while let presented = current.presentedViewController,
              !presented.isBeingDismissed {
            current = presented
        }
        return current
    }

    private func finish(_ result: Result<PTSystemMediaPickerResult, PTSystemMediaPickerError>) {
        guard !didFinish else { return }
        didFinish = true

        let controller = presentedController
        let complete = { [weak self] in
            guard let self else { return }
            if let controller {
                objc_setAssociatedObject(
                    controller,
                    &PTSystemMediaPickerAssociation.key,
                    nil,
                    .OBJC_ASSOCIATION_RETAIN_NONATOMIC
                )
            }
            self.presentedController = nil
            self.presenter = nil

            switch result {
            case .success(let value):
                self.continuation.resume(returning: value)
            case .failure(let error):
                self.continuation.resume(throwing: error)
            }
        }

        if controller?.presentingViewController != nil {
            controller?.dismiss(animated: true, completion: complete)
        } else {
            complete()
        }
    }
}

@MainActor
private final class PTSystemMediaPickerCancellationBox {
    weak var coordinator: PTSystemMediaPickerCoordinator?

    func cancel() {
        coordinator?.cancel()
    }
}

@MainActor
private enum PTSystemMediaPickerAssociation {
    static var key: UInt8 = 0
}

// English: Copy provider-owned video files before the provider callback returns.
// Español: Copia los vídeos propiedad del proveedor antes de que termine su callback.
// 中文：在 provider 回调结束前复制视频文件，避免继续使用失效的临时 URL。
// English: Own provider video files until PhotoKit finishes reading them.
// Español: Mantén la propiedad de los vídeos del proveedor hasta que PhotoKit termine de leerlos.
// 中文：在 PhotoKit 完成读取前，由框架持有 provider 返回的视频文件。
public enum PTMediaTemporaryFile {
    public static func copyVideoToTemporaryURL(_ sourceURL: URL) throws -> URL {
        let fileExtension = UTType(filenameExtension: sourceURL.pathExtension)?.preferredFilenameExtension ?? "mov"
        let destinationURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("PToolsImagePicker-\(UUID().uuidString)")
            .appendingPathExtension(fileExtension)

        do {
            try FileManager.default.copyItem(at: sourceURL, to: destinationURL)
            return destinationURL
        } catch {
            // English: Remove a partial owned copy but never touch the provider-owned source URL.
            // Español: Elimina una copia propia incompleta sin tocar nunca la URL propiedad del proveedor.
            // 中文：清理可能残留的自有半成品副本，但绝不删除 provider 持有的源 URL。
            try? FileManager.default.removeItem(at: destinationURL)
            throw PTSystemMediaPickerError.temporaryFileCopyFailed(String(describing: error))
        }
    }

    // English: File I/O runs off MainActor while the source URL remains provider-owned only for the call.
    // Español: La E/S de archivos se ejecuta fuera de MainActor y la URL sigue siendo propiedad del proveedor solo durante la llamada.
    // 中文：文件 I/O 在 MainActor 之外执行，源 URL 仅在调用期间由 provider 持有。
    public static func copyVideoToTemporaryURLAsync(_ sourceURL: URL) async throws -> URL {
        let copiedURL = try await Task.detached(priority: .userInitiated) {
            try copyVideoToTemporaryURL(sourceURL)
        }.value
        // English: Cancellation cannot interrupt FileManager.copyItem, so remove the completed owned copy before returning.
        // Español: La cancelación no interrumpe FileManager.copyItem; elimina la copia propia terminada antes de devolverla.
        // 中文：取消无法中断 FileManager.copyItem，因此返回前清理已完成但不再需要的自有副本。
        guard !Task.isCancelled else {
            try? FileManager.default.removeItem(at: copiedURL)
            throw CancellationError()
        }
        return copiedURL
    }
}
