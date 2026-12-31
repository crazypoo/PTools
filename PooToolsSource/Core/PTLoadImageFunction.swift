//
//  PTLoadImageFunction.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 21/10/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import UIKit
import AVFoundation
import Kingfisher
@preconcurrency import Photos
import ImageIO
import os


public enum PTImageType : Sendable {
    case jpeg
    case png
    case gif
    case other
    case unknown
}

public typealias PTLoadImageProgressBlock = (@MainActor @Sendable (_ receivedSize: Int64, _ totalSize: Int64) -> Void)

@MainActor
public enum PTImageSource {
    case image(UIImage)
    case data(Data)
    case asset(PHAsset)
    case color(UIColor)
    case url(URL)
    case named(String)
    /// Generates the requested one-based frame from a video URL.
    /// Genera el fotograma solicitado, empezando en uno, desde una URL de vídeo.
    /// 从视频 URL 生成指定的帧，帧号从 1 开始。
    case videoURL(URL, frameNumber: Int = 10, maximumSize: CGSize? = PTVideoThumbnailService.defaultMaximumSize)
    /// Generates the requested one-based frame from an AVAsset.
    /// Genera el fotograma solicitado, empezando en uno, desde un AVAsset.
    /// 从 AVAsset 生成指定的帧，帧号从 1 开始。
    case avAsset(AVAsset, frameNumber: Int = 10, maximumSize: CGSize? = PTVideoThumbnailService.defaultMaximumSize)
}

// English: Sendable media descriptors cross actor boundaries without carrying UIKit, PhotoKit, or AVFoundation instances.
// Español: Los descriptores Sendable cruzan límites de actor sin transportar instancias de UIKit, PhotoKit o AVFoundation.
// 中文：Sendable 媒体描述符跨 actor 传递时不携带 UIKit、PhotoKit 或 AVFoundation 实例。
public enum PTImageSourceDescriptor: Sendable {
    case data(Data)
    case url(URL)
    case named(String)
    case photoAsset(identifier: String)
}

// English: Sendable media descriptors keep PhotoKit identity separate from UI-bound asset instances.
// Español: Los descriptores multimedia Sendable separan la identidad de PhotoKit de las instancias ligadas a UI.
// 中文：Sendable 媒体描述符将 PhotoKit 资源标识与 UI 绑定对象分离。
public enum PTMediaResourceDescriptor: Sendable {
    case imageData(Data)
    case localURL(URL)
    case remoteURL(URL)
    case photoAsset(identifier: String)
}

/// Stable, payload-free identity for one image request. The key is shared by
/// the loader and cache adapters so a reused cell cannot accidentally commit a
/// result decoded for a different size or animation mode.
public struct PTImageRequestKey: Hashable, Sendable {
    public let source: String
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let scaleMilli: Int
    public let animated: Bool

    public init(url: URL,
                targetSize: CGSize? = nil,
                displayScale: CGFloat = 1,
                animated: Bool = false) {
        let scale = displayScale.isFinite && displayScale > 0
            ? min(displayScale, 1_000)
            : 1
        let maximumPixelSize = CGFloat(PTImageDownsampler.defaultMaximumPixelSize)
        func pixelComponent(_ value: CGFloat?) -> Int {
            guard let value, value.isFinite, value > 0 else { return 0 }
            let scaledValue = min(value * scale, maximumPixelSize)
            guard scaledValue.isFinite, scaledValue > 0 else { return 0 }
            return max(0, Int(scaledValue.rounded(.up)))
        }
        self.source = url.absoluteString
        self.pixelWidth = pixelComponent(targetSize?.width)
        self.pixelHeight = pixelComponent(targetSize?.height)
        self.scaleMilli = max(1, Int((scale * 1000).rounded(.up)))
        self.animated = animated
    }

    public var cacheKey: String {
        "pt-image|\(source)|\(pixelWidth)x\(pixelHeight)|s\(scaleMilli)|animated-\(animated ? 1 : 0)"
    }
}

public enum PTImageLoadingError: Error, LocalizedError, Sendable {
    case unsupportedSource
    case invalidResponse
    case resourceTooLarge

    public var errorDescription: String? {
        switch self {
        case .unsupportedSource: return "不支持的图片来源"
        case .invalidResponse: return "图片响应无效"
        case .resourceTooLarge: return "图片资源过大"
        }
    }
}

// English: Typed image loading contract for adapters such as URLSession, Kingfisher, and PhotoKit.
// Español: Contrato tipado de carga de imágenes para adaptadores como URLSession, Kingfisher y PhotoKit.
// 中文：为 URLSession、Kingfisher 和 PhotoKit 等适配器提供类型化图片加载契约。
public protocol PTImageLoading: Sendable {
    func load(_ source: PTImageSourceDescriptor) async throws -> Data
}

// English: The URLSession adapter is dependency-light and can be replaced by a Kingfisher or PhotoKit adapter.
// Español: El adaptador URLSession tiene pocas dependencias y puede sustituirse por uno de Kingfisher o PhotoKit.
// 中文：URLSession 适配器依赖最少，可以按需替换为 Kingfisher 或 PhotoKit 适配器。
public struct PTURLSessionImageLoader: PTImageLoading {
    public init() {}

    private func checkedFileData(at url: URL) throws -> Data {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let fileSize = attributes[.size] as? NSNumber,
              fileSize.int64Value >= 0,
              fileSize.int64Value <= Int64(PTLoadImageFunction.maximumImageDataBytes) else {
            throw PTImageLoadingError.resourceTooLarge
        }
        return try Data(contentsOf: url, options: .mappedIfSafe)
    }

    private func checkedData(_ data: Data) throws -> Data {
        guard data.count <= PTLoadImageFunction.maximumImageDataBytes else {
            throw PTImageLoadingError.resourceTooLarge
        }
        return data
    }

    public func load(_ source: PTImageSourceDescriptor) async throws -> Data {
        switch source {
        case .data(let data):
            return try checkedData(data)
        case .url(let url):
            if url.isFileURL {
                return try checkedFileData(at: url)
            }
            return try await PTLoadImageFunction.downloadData(from: url,
                                                              progressHandle: nil)
        case .named, .photoAsset:
            throw PTImageLoadingError.unsupportedSource
        }
    }
}

/// Shared rendering options used by image views and the image-loading core.
/// Opciones compartidas de renderizado para vistas de imagen y el núcleo de carga.
/// 图片视图和图片加载核心共用的渲染配置。
public struct PTImageLoadConfiguration {
    public var iCloudDocumentName: String
    public var radius: CGFloat
    public var topLeft: CGFloat
    public var topRight: CGFloat
    public var bottomLeft: CGFloat
    public var bottomRight: CGFloat
    public var corner: UIRectCorner
    public var capsule: Bool
    public var borderWidth: CGFloat?
    public var borderColor: UIColor?
    public var showValueLabel: Bool?
    public var valueLabelFont: UIFont?
    public var valueLabelColor: UIColor?
    public var uniCount: Int?
    public var emptyImage: UIImage?
    /// English: Optional maximum display size used for image downsampling.
    /// Español: Tamaño máximo opcional para reducir la imagen al decodificarla.
    /// 中文：可选的最大显示尺寸，用于图片解码时降采样。
    public var targetSize: CGSize?
    /// English: Display scale used to convert point sizes into decode pixels.
    /// Español: Escala de pantalla usada para convertir puntos en píxeles de decodificación.
    /// 中文：用于把点尺寸转换为解码像素的显示比例。
    public var displayScale: CGFloat?

    // English: Keep the pre-5.65 initializer signature source-compatible; callers that need the new scale pass it explicitly below.
    // Español: Conserva la firma anterior a 5.65; quien necesite la nueva escala la pasa explícitamente en el inicializador siguiente.
    // 中文：保留 5.65 之前的初始化器签名；需要新的显示比例时显式调用下面的初始化器。
    public init(iCloudDocumentName: String = "",
                radius: CGFloat = 0,
                topLeft: CGFloat = 0,
                topRight: CGFloat = 0,
                bottomLeft: CGFloat = 0,
                bottomRight: CGFloat = 0,
                corner: UIRectCorner = .allCorners,
                capsule: Bool = false,
                borderWidth: CGFloat? = nil,
                borderColor: UIColor? = nil,
                showValueLabel: Bool? = nil,
                valueLabelFont: UIFont? = nil,
                valueLabelColor: UIColor? = nil,
                uniCount: Int? = nil,
                emptyImage: UIImage? = nil,
                targetSize: CGSize? = nil) {
        self.init(iCloudDocumentName: iCloudDocumentName,
                  radius: radius,
                  topLeft: topLeft,
                  topRight: topRight,
                  bottomLeft: bottomLeft,
                  bottomRight: bottomRight,
                  corner: corner,
                  capsule: capsule,
                  borderWidth: borderWidth,
                  borderColor: borderColor,
                  showValueLabel: showValueLabel,
                  valueLabelFont: valueLabelFont,
                  valueLabelColor: valueLabelColor,
                  uniCount: uniCount,
                  emptyImage: emptyImage,
                  targetSize: targetSize,
                  displayScale: nil)
    }

    // English: Require the new display scale only on the additive overload so existing callers keep the exact old API.
    // Español: Exige la nueva escala solo en la sobrecarga aditiva para que los callers existentes conserven la API exacta.
    // 中文：仅在新增重载中要求显示比例，保证现有调用继续保留原始 API。
    public init(iCloudDocumentName: String = "",
                radius: CGFloat = 0,
                topLeft: CGFloat = 0,
                topRight: CGFloat = 0,
                bottomLeft: CGFloat = 0,
                bottomRight: CGFloat = 0,
                corner: UIRectCorner = .allCorners,
                capsule: Bool = false,
                borderWidth: CGFloat? = nil,
                borderColor: UIColor? = nil,
                showValueLabel: Bool? = nil,
                valueLabelFont: UIFont? = nil,
                valueLabelColor: UIColor? = nil,
                uniCount: Int? = nil,
                emptyImage: UIImage? = nil,
                targetSize: CGSize? = nil,
                displayScale: CGFloat?) {
        self.iCloudDocumentName = iCloudDocumentName
        self.radius = radius
        self.topLeft = topLeft
        self.topRight = topRight
        self.bottomLeft = bottomLeft
        self.bottomRight = bottomRight
        self.corner = corner
        self.capsule = capsule
        self.borderWidth = borderWidth
        self.borderColor = borderColor
        self.showValueLabel = showValueLabel
        self.valueLabelFont = valueLabelFont
        self.valueLabelColor = valueLabelColor
        self.uniCount = uniCount
        self.emptyImage = emptyImage
        self.targetSize = targetSize
        self.displayScale = displayScale
    }
}

@MainActor
public struct PTLoadImageResult {
    public let allImages: [UIImage]?
    public let firstImage: UIImage?
    public let loadTime: TimeInterval
    public let imageType: PTImageType

    public init(allImages: [UIImage]?, firstImage: UIImage?, loadTime: TimeInterval, imageType: PTImageType = .unknown) {
        self.allImages = allImages
        self.firstImage = firstImage
        self.loadTime = loadTime
        self.imageType = imageType
    }
}

private struct PTLoadImageRequestState: Sendable {
    var requestID: PHImageRequestID = PHInvalidImageRequestID
    var continuation: CheckedContinuation<PTLoadImageResult, Never>?
    var cancellationRequested = false
    var finished = false
}

// English: A shared MainActor lease prevents duplicate URL decodes while
// allowing each view to keep its own cancellation/token boundary.
// Español: Un lease compartido en MainActor evita decodificaciones URL
// duplicadas y conserva el límite de cancelación/token de cada vista.
// 中文：共享的 MainActor lease 防止同一 URL 重复解码，同时保留每个视图自己的取消/token 边界。
@MainActor
private final class PTImageInFlightLease {
    private struct Subscriber {
        let continuation: CheckedContinuation<PTLoadImageResult, Never>
        let progressHandle: PTLoadImageProgressBlock?
    }

    let key: String
    var task: Task<PTLoadImageResult, Never>?
    private var subscribers: [UUID: Subscriber] = [:]
    private var lastProgress: (receivedSize: Int64, totalSize: Int64)?
    private var finishedResult: PTLoadImageResult?

    init(key: String) {
        self.key = key
    }

    @discardableResult
    func addSubscriber(id: UUID,
                       progressHandle: PTLoadImageProgressBlock?,
                       continuation: CheckedContinuation<PTLoadImageResult, Never>) -> Bool {
        if let finishedResult {
            continuation.resume(returning: finishedResult)
            return false
        }

        let shouldStartPhysicalRequest = subscribers.isEmpty && task == nil
        subscribers[id] = Subscriber(continuation: continuation,
                                     progressHandle: progressHandle)
        if let lastProgress {
            progressHandle?(lastProgress.receivedSize, lastProgress.totalSize)
        }
        return shouldStartPhysicalRequest
    }

    func publishProgress(receivedSize: Int64, totalSize: Int64) {
        lastProgress = (receivedSize, totalSize)
        let progressHandles = subscribers.values.compactMap(\.progressHandle)
        for progressHandle in progressHandles {
            progressHandle(receivedSize, totalSize)
        }
    }

    func finish(with result: PTLoadImageResult) {
        guard finishedResult == nil else { return }
        finishedResult = result
        let currentSubscribers = Array(subscribers.values)
        subscribers.removeAll(keepingCapacity: false)
        for subscriber in currentSubscribers {
            subscriber.continuation.resume(returning: result)
        }
    }

    /// Removes only this caller. The return value tells the owner whether the
    /// shared physical request has become orphaned and may be cancelled.
    @discardableResult
    func cancelSubscriber(id: UUID) -> Bool {
        guard let subscriber = subscribers.removeValue(forKey: id) else {
            return false
        }
        subscriber.continuation.resume(returning: PTLoadImageResult(allImages: nil,
                                                                     firstImage: nil,
                                                                     loadTime: 0))
        return subscribers.isEmpty && finishedResult == nil
    }
}

@MainActor
@objcMembers
public class PTLoadImageFunction: NSObject {

    /// Hard upper bound before any image decoder is allowed to materialize
    /// bytes. The bound is intentionally independent from the view size.
    public nonisolated static let maximumImageDataBytes = 64 * 1024 * 1024
    private nonisolated static let maximumGIFFrameCount = 200
    private nonisolated static let maximumDecodedPixelCount: Int64 = 16_777_216
    private static var imageInFlightLeases: [String: PTImageInFlightLease] = [:]

    private enum PTImageCacheFormat: Equatable {
        case staticImage
        case gif
    }

    private struct PTImageCacheMetadata {
        let format: PTImageCacheFormat
        let frameCount: Int
        let pixelWidth: Int
        let pixelHeight: Int
    }

    // Metadata is deliberately bounded and only accelerates validation. A
    // cache entry without metadata still has to pass the same image budget
    // checks before it can be returned.
    private static let maximumImageCacheMetadataEntries = 512
    private static var imageCacheMetadata: [String: PTImageCacheMetadata] = [:]
    private static var imageCacheMetadataOrder: [String] = []

    nonisolated private static func detectImageType(from data: Data) -> PTImageType {
        let imageType = data.detectImageType()
        switch imageType {
        case .GIF: return .gif
        case .PNG: return .png
        case .JPEG: return .jpeg
        default: return .other
        }
    }

    private static func rememberImageCacheMetadata(for key: String,
                                                   image: UIImage,
                                                   format: PTImageCacheFormat? = nil) {
        guard let cgImage = image.cgImage else { return }
        let resolvedFormat = format ?? imageCacheFormat(for: image)
        let frameCount = max(1, image.images?.count ?? image.kf.imageFrameCount ?? 1)
        imageCacheMetadata[key] = PTImageCacheMetadata(format: resolvedFormat,
                                                       frameCount: frameCount,
                                                       pixelWidth: cgImage.width,
                                                       pixelHeight: cgImage.height)
        imageCacheMetadataOrder.removeAll { $0 == key }
        imageCacheMetadataOrder.append(key)
        let overflow = imageCacheMetadataOrder.count - maximumImageCacheMetadataEntries
        guard overflow > 0 else { return }
        for evictedKey in imageCacheMetadataOrder.prefix(overflow) {
            imageCacheMetadata.removeValue(forKey: evictedKey)
        }
        imageCacheMetadataOrder.removeFirst(overflow)
    }

    private static func imageCacheFormat(for key: String, image: UIImage) -> PTImageCacheFormat {
        let resolvedFormat = imageCacheFormat(for: image)
        if let metadata = imageCacheMetadata[key], metadata.format != resolvedFormat {
            // Metadata is only a bounded hint. If the cache payload no longer
            // agrees with it, discard the hint instead of turning a static
            // payload into a GIF (or vice versa).
            imageCacheMetadata.removeValue(forKey: key)
            imageCacheMetadataOrder.removeAll { $0 == key }
        }
        return resolvedFormat
    }

    private static func imageCacheFormat(for image: UIImage) -> PTImageCacheFormat {
        if let data = image.kf.gifRepresentation(),
           detectImageType(from: data) == .gif {
            return .gif
        }
        if image.images != nil || (image.kf.imageFrameCount ?? 0) > 0 {
            return .gif
        }
        return .staticImage
    }

    private static func imageCacheKeys(for url: URL,
                                      targetSize: CGSize?,
                                      displayScale: CGFloat) -> [String] {
        let keys = [
            PTImageRequestKey(url: url,
                              targetSize: targetSize,
                              displayScale: displayScale,
                              animated: false).cacheKey,
            PTImageRequestKey(url: url,
                              targetSize: targetSize,
                              displayScale: displayScale,
                              animated: true).cacheKey
        ] + (targetSize == nil ? [url.cacheKey] : [])
        var uniqueKeys: [String] = []
        uniqueKeys.reserveCapacity(keys.count)
        for key in keys where !uniqueKeys.contains(key) {
            uniqueKeys.append(key)
        }
        return uniqueKeys
    }

    private static func imageResult(_ image: UIImage,
                                    imageType: PTImageType = .other) -> PTLoadImageResult {
        PTLoadImageResult(allImages: [image],
                          firstImage: image,
                          loadTime: 0,
                          imageType: imageType)
    }

    private static func emptyResult(imageType: PTImageType = .unknown) -> PTLoadImageResult {
        PTLoadImageResult(allImages: nil,
                          firstImage: nil,
                          loadTime: 0,
                          imageType: imageType)
    }

    private static func imageInFlightKey(url: URL,
                                         iCloudDocumentName: String,
                                         targetSize: CGSize?,
                                         displayScale: CGFloat) -> String {
        let requestKey = PTImageRequestKey(url: url,
                                           targetSize: targetSize,
                                           displayScale: displayScale,
                                           animated: false)
        let fields = [requestKey.cacheKey, iCloudDocumentName]
        return fields.reduce(into: "pt-image-inflight-v1") { key, field in
            key.append(":")
            key.append(String(field.utf8.count))
            key.append(":")
            key.append(field)
        }
    }

    private static func loadURLWithInFlightLease(_ url: URL,
                                                 iCloudDocumentName: String,
                                                 progressHandle: PTLoadImageProgressBlock?,
                                                 targetSize: CGSize?,
                                                 displayScale: CGFloat) async -> PTLoadImageResult {
        let key = imageInFlightKey(url: url,
                                   iCloudDocumentName: iCloudDocumentName,
                                   targetSize: targetSize,
                                   displayScale: displayScale)
        let subscriberID = UUID()
        return await withTaskCancellationHandler(operation: {
            await withCheckedContinuation { continuation in
                guard !Task.isCancelled else {
                    continuation.resume(returning: emptyResult())
                    return
                }
                let lease: PTImageInFlightLease
                if let existing = imageInFlightLeases[key] {
                    lease = existing
                } else {
                    let created = PTImageInFlightLease(key: key)
                    imageInFlightLeases[key] = created
                    lease = created
                }

                let shouldStartPhysicalRequest = lease.addSubscriber(
                    id: subscriberID,
                    progressHandle: progressHandle,
                    continuation: continuation)
                guard shouldStartPhysicalRequest else { return }

                lease.task = Task { @MainActor [weak lease] in
                    let result = await handleURL(url,
                                                 iCloudDocumentName,
                                                 { [weak lease] receivedSize, totalSize in
                                                     lease?.publishProgress(receivedSize: receivedSize,
                                                                            totalSize: totalSize)
                                                 },
                                                 targetSize,
                                                 displayScale)
                    lease?.finish(with: result)
                    removeInFlightLease(key: key, lease: lease)
                    return result
                }
            }
        }, onCancel: {
            Task { @MainActor in
                guard let lease = imageInFlightLeases[key],
                      lease.cancelSubscriber(id: subscriberID) else { return }
                lease.task?.cancel()
                removeInFlightLease(key: key, lease: lease)
            }
        })
    }

    @MainActor
    private static func removeInFlightLease(key: String, lease: PTImageInFlightLease?) {
        guard let lease,
              imageInFlightLeases[key] === lease else { return }
        imageInFlightLeases[key] = nil
    }

    @MainActor public static func loadImage(source: PTImageSource,
                                            iCloudDocumentName: String = "",
                                            progressHandle: PTLoadImageProgressBlock? = nil,
                                            targetSize: CGSize? = nil,
                                            displayScale: CGFloat = 1) async -> PTLoadImageResult {
        switch source {
        case .image(let image):
            return imageResult(image)
        case .data(let data):
            return await loadImageFromData(data, targetSize: targetSize, displayScale: displayScale)
        case .asset(let asset):
            return await handleAssetContent(asset: asset, targetSize: targetSize, displayScale: displayScale)
        case .color(let color):
            return imageResult(color.createImageWithColor())
        case .url(let url):
            return await loadURLWithInFlightLease(url,
                                                  iCloudDocumentName: iCloudDocumentName,
                                                  progressHandle: progressHandle,
                                                  targetSize: targetSize,
                                                  displayScale: displayScale)
        case .named(let name):
            return await handleStringContent(name, iCloudDocumentName, progressHandle, targetSize, displayScale)
        case .videoURL(let url, let frameNumber, let maximumSize):
            return await loadVideo(url: url,
                                   frameNumber: frameNumber,
                                   maximumSize: maximumSize ?? pixelTargetSize(targetSize, scale: displayScale))
        case .avAsset(let asset, let frameNumber, let maximumSize):
            return await loadVideo(asset: asset,
                                   frameNumber: frameNumber,
                                   maximumSize: maximumSize ?? pixelTargetSize(targetSize, scale: displayScale))
        }
    }

    /// Compatibility wrapper for dynamic callers; all supported values use the typed source pipeline.
    /// Adaptador de compatibilidad para llamadas dinámicas; todos los valores admitidos usan el canal tipado.
    /// 动态调用方的兼容包装器；所有支持的值统一进入类型化 source 管线。
    @MainActor public static func loadImage(contentData: Any,
                                            iCloudDocumentName: String = "",
                                            progressHandle: PTLoadImageProgressBlock? = nil,
                                            targetSize: CGSize? = nil,
                                            displayScale: CGFloat = 1) async -> PTLoadImageResult {
        let source: PTImageSource
        switch contentData {
        case let typedSource as PTImageSource:
            source = typedSource
        case let image as UIImage:
            source = .image(image)
        case let dataString as String:
            let normalizedString = dataString.trimmingCharacters(in: .whitespacesAndNewlines)
            if let url = URL(string: normalizedString),
               let scheme = url.scheme,
               !scheme.isEmpty {
                // English: Route valid URL strings through the URL loader instead of treating them as image names.
                // Español: Envía las cadenas URL válidas al cargador URL en lugar de tratarlas como nombres de imagen.
                // 中文：将有效的 URL 字符串交给 URL 加载器，避免被误判为图片名称。
                source = .url(url)
            } else {
                source = .named(dataString)
            }
        case let data as Data:
            source = .data(data)
        case let asset as PHAsset:
            source = .asset(asset)
        case let asset as AVAsset:
            source = .avAsset(asset)
        case let color as UIColor:
            source = .color(color)
        case let url as URL:
            source = .url(url)
        default:
            return emptyResult()
        }
        return await loadImage(source: source,
                               iCloudDocumentName: iCloudDocumentName,
                               progressHandle: progressHandle,
                               targetSize: targetSize,
                               displayScale: displayScale)
    }

    public static func handleStringContent(_ dataUrlString: String,
                                           _ iCloudDocumentName: String,
                                           _ progressHandle: PTLoadImageProgressBlock? = nil,
                                           _ targetSize: CGSize? = nil,
                                           _ displayScale: CGFloat = 1) async -> PTLoadImageResult {

        if FileManager.pt.judgeFileOrFolderExists(filePath: dataUrlString) {
            return await loadLocal(url: URL(fileURLWithPath: dataUrlString),
                                   iCloudDocumentName: iCloudDocumentName,
                                   targetSize: targetSize,
                                   displayScale: displayScale)
        }

        let normalizedString = dataUrlString.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: normalizedString),
           let scheme = url.scheme,
           !scheme.isEmpty {
            return await loadURLWithInFlightLease(url,
                                                  iCloudDocumentName: iCloudDocumentName,
                                                  progressHandle: progressHandle,
                                                  targetSize: targetSize,
                                                  displayScale: displayScale)
        }

        if dataUrlString.isSingleEmoji {
            let emojiImage = dataUrlString.emojiToImage()
            return imageResult(emojiImage)
        }

        if let image = UIImage(named: dataUrlString) ?? UIImage(systemName: dataUrlString) {
            return imageResult(image)
        }

        return emptyResult()
    }

    public static func handleAssetContent(asset: PHAsset,
                                          targetSize: CGSize? = nil,
                                          displayScale: CGFloat = 1) async -> PTLoadImageResult {
        guard !asset.localIdentifier.isEmpty else { return emptyResult() }

        let manager = PHImageManager.default()
        let options = PHImageRequestOptions()
        options.isSynchronous = false
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .exact
        options.isNetworkAccessAllowed = true
        let requestState = OSAllocatedUnfairLock<PTLoadImageRequestState>(initialState: PTLoadImageRequestState())

        func finish(_ result: PTLoadImageResult) {
            let continuation = requestState.withLock { state -> CheckedContinuation<PTLoadImageResult, Never>? in
                guard !state.finished, let continuation = state.continuation else { return nil }
                state.finished = true
                state.continuation = nil
                return continuation
            }
            continuation?.resume(returning: result)
        }

        return await withTaskCancellationHandler(operation: {
            await withCheckedContinuation { continuation in
                let shouldFinishImmediately = requestState.withLock { state -> Bool in
                    guard !state.cancellationRequested, !state.finished else { return true }
                    state.continuation = continuation
                    return false
                }
                if shouldFinishImmediately {
                    continuation.resume(returning: emptyResult())
                    return
                }

                let requestID = manager.requestImage(for: asset,
                                                      targetSize: pixelTargetSize(targetSize,
                                                                                  scale: displayScale) ?? CGSize(width: 1024, height: 1024),
                                                      contentMode: .aspectFill,
                                                      options: options) { image, info in
                    let isCancelled = info?[PHImageCancelledKey] as? Bool ?? false
                    let isDegraded = info?[PHImageResultIsDegradedKey] as? Bool ?? false
                    guard !isDegraded || isCancelled else { return }

                    let imageSnapshot = image
                    Task { @MainActor in
                        finish(isCancelled ? emptyResult() : imageSnapshot.map { imageResult($0) } ?? emptyResult())
                    }
                }

                let shouldCancel = requestState.withLock { state -> Bool in
                    guard !state.cancellationRequested, !state.finished else { return true }
                    state.requestID = requestID
                    return false
                }
                if shouldCancel {
                    manager.cancelImageRequest(requestID)
                }
            }
        }, onCancel: {
            let (requestID, continuation) = requestState.withLock { state -> (PHImageRequestID, CheckedContinuation<PTLoadImageResult, Never>?) in
                state.cancellationRequested = true
                let continuation = state.continuation
                state.finished = true
                state.continuation = nil
                return (state.requestID, continuation)
            }
            if requestID != PHInvalidImageRequestID {
                manager.cancelImageRequest(requestID)
            }
            if let continuation {
                Task { @MainActor in
                    continuation.resume(returning: emptyResult())
                }
            }
        })
    }

    private static func loadImageFromData(_ data: Data,
                                          targetSize: CGSize? = nil,
                                          displayScale: CGFloat = 1) async -> PTLoadImageResult {
        guard data.count <= maximumImageDataBytes else {
            return emptyResult()
        }
        let imageType = detectImageType(from: data)
        let maximumPixelSize = maximumPixelSize(for: targetSize, displayScale: displayScale)
        let maximumPixelBounds = imagePixelBounds(targetSize, scale: displayScale)

        if imageType == .gif {
            let decodeTask = Task.detached(priority: .userInitiated) {
                PTLoadImageFunction.decodeGIF(data: data,
                                              targetSize: targetSize,
                                              maximumPixelSize: maximumPixelSize,
                                              maximumPixelBounds: maximumPixelBounds,
                                              displayScale: displayScale)
            }
            let gifResult = await withTaskCancellationHandler(operation: {
                await decodeTask.value
            }, onCancel: {
                decodeTask.cancel()
            })
            guard let gifResult, !gifResult.images.isEmpty else {
                return emptyResult(imageType: .gif)
            }
            return PTLoadImageResult(allImages: gifResult.images,
                                     firstImage: gifResult.images.first,
                                     loadTime: gifResult.duration,
                                     imageType: .gif)
        }

        let decodeTask = Task.detached(priority: .userInitiated) {
            PTLoadImageFunction.decodeImage(data: data,
                                            targetSize: targetSize,
                                            maximumPixelBounds: maximumPixelBounds,
                                            displayScale: displayScale)
        }
        let image = await withTaskCancellationHandler(operation: {
            await decodeTask.value
        }, onCancel: {
            decodeTask.cancel()
        })
        guard let image else { return emptyResult(imageType: .unknown) }
        return imageResult(image, imageType: imageType)
    }

    private static func loadFromLocalFileAsync(path: String,
                                               targetSize: CGSize? = nil,
                                               displayScale: CGFloat = 1) async -> PTLoadImageResult {
        let maximumPixelBounds = imagePixelBounds(targetSize, scale: displayScale)
        let maximumDataBytes = maximumImageDataBytes
        let decodeTask = Task.detached(priority: .userInitiated) {
            guard !Task.isCancelled,
                  let attributes = try? FileManager.default.attributesOfItem(atPath: path),
                  let fileSize = attributes[.size] as? NSNumber,
                  fileSize.int64Value >= 0,
                  fileSize.int64Value <= Int64(maximumDataBytes) else {
                return nil as UIImage?
            }
            guard PTLoadImageFunction.canDecodeImage(at: URL(fileURLWithPath: path),
                                                     targetSize: targetSize,
                                                     displayScale: displayScale) else {
                return nil
            }
            let image = PTImageDownsampler.decode(url: URL(fileURLWithPath: path),
                                                  targetSize: targetSize,
                                                  scale: displayScale)
            guard !Task.isCancelled,
                  let image,
                  imageFitsPixelBudget(image, maximumPixelBounds: maximumPixelBounds) else {
                return nil
            }
            return image
        }
        let image = await withTaskCancellationHandler(operation: {
            await decodeTask.value
        }, onCancel: {
            decodeTask.cancel()
        })
        return image.map { imageResult($0) } ?? emptyResult()
    }

    public static func handleURLContent(_ dataUrlString: String,
                                        _ iCloudDocumentName: String,
                                        _ progressHandle: PTLoadImageProgressBlock? = nil,
                                        _ targetSize: CGSize? = nil,
                                        _ displayScale: CGFloat = 1) async -> PTLoadImageResult {

        let normalizedString = dataUrlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: normalizedString),
              let scheme = url.scheme,
              !scheme.isEmpty else {
            return emptyResult()
        }
        return await loadURLWithInFlightLease(url,
                                              iCloudDocumentName: iCloudDocumentName,
                                              progressHandle: progressHandle,
                                              targetSize: targetSize,
                                              displayScale: displayScale)
    }

    private static func handleURL(_ url: URL,
                                  _ iCloudDocumentName: String,
                                  _ progressHandle: PTLoadImageProgressBlock? = nil,
                                  _ targetSize: CGSize? = nil,
                                  _ displayScale: CGFloat = 1) async -> PTLoadImageResult {
        if url.isFileURL {
            return await handleFileURLAsync(url, iCloudDocumentName, targetSize, displayScale)
        }
        if url.pt_isVideoResource {
            return await loadVideo(url: url,
                                   frameNumber: 10,
                                   maximumSize: pixelTargetSize(targetSize, scale: displayScale) ?? PTVideoThumbnailService.defaultMaximumSize)
        }
        return await downloadURLImage(from: url,
                                      progressHandle,
                                      targetSize: targetSize,
                                      displayScale: displayScale)
    }

    private static func loadLocal(url: URL,
                                  iCloudDocumentName: String,
                                  targetSize: CGSize? = nil,
                                  displayScale: CGFloat = 1) async -> PTLoadImageResult {
        if url.pt_isVideoResource {
            return await loadVideo(url: url,
                                   frameNumber: 10,
                                   maximumSize: pixelTargetSize(targetSize, scale: displayScale) ?? PTVideoThumbnailService.defaultMaximumSize)
        }
        return await loadFromLocalFileAsync(path: url.path,
                                            targetSize: targetSize,
                                            displayScale: displayScale)
    }

    private static func handleFileURLAsync(_ url: URL,
                                           _ iCloudDocumentName: String,
                                           _ targetSize: CGSize? = nil,
                                           _ displayScale: CGFloat = 1) async -> PTLoadImageResult {
        guard !iCloudDocumentName.isEmpty else {
            return await loadLocal(url: url,
                                   iCloudDocumentName: "",
                                   targetSize: targetSize,
                                   displayScale: displayScale)
        }

        guard let ubiquityURL = FileManager.default.url(forUbiquityContainerIdentifier: nil) else {
            return emptyResult()
        }
        let resolvedURL = ubiquityURL
            .appendingPathComponent(iCloudDocumentName, isDirectory: true)
            .appendingPathComponent(url.lastPathComponent)
        return await loadLocal(url: resolvedURL,
                               iCloudDocumentName: "",
                               targetSize: targetSize,
                               displayScale: displayScale)
    }

    private static func loadVideo(url: URL,
                                  frameNumber: Int,
                                  maximumSize: CGSize?) async -> PTLoadImageResult {
        guard let image = await PTVideoCoverCache.image(for: url,
                                                        frameNumber: frameNumber,
                                                        maximumSize: maximumSize ?? PTVideoThumbnailService.defaultMaximumSize) else {
            return emptyResult()
        }
        return imageResult(image)
    }

    private static func loadVideo(asset: AVAsset,
                                  frameNumber: Int,
                                  maximumSize: CGSize?) async -> PTLoadImageResult {
        guard let image = await PTVideoThumbnailService.image(for: asset,
                                                              frameNumber: frameNumber,
                                                              maximumSize: maximumSize) else {
            return emptyResult()
        }
        return imageResult(image)
    }
    
    public static func cachedImage(from url: URL,
                                   options: KingfisherOptionsInfo = [],
                                   targetSize: CGSize? = nil,
                                   displayScale: CGFloat = 1) async -> PTLoadImageResult? {
        // Do not ask Kingfisher to materialize every animation frame before
        // the shared ImageIO budget has inspected the original payload.
        let cacheOptions = options.filter {
            if case .preloadAllAnimationData = $0 { return false }
            return true
        }
        let maximumPixelBounds = imagePixelBounds(targetSize, scale: displayScale)
        for key in imageCacheKeys(for: url,
                                  targetSize: targetSize,
                                  displayScale: displayScale) {
            do {
                let result = try await ImageCache.default.retrieveImage(forKey: key, options: cacheOptions)
                guard let image = result.image else { continue }
                switch imageCacheFormat(for: key, image: image) {
                case .gif:
                    guard let animatedResult = await animatedResult(
                        from: result,
                        allowDataFallback: true,
                        targetSize: targetSize,
                        maximumPixelSize: maximumPixelSize(for: targetSize,
                                                          displayScale: displayScale),
                        maximumPixelBounds: maximumPixelBounds,
                        cacheFormat: .gif,
                        displayScale: displayScale) else {
                        continue
                    }
                    return animatedResult
                case .staticImage:
                    guard imageFitsPixelBudget(image,
                                               maximumPixelBounds: maximumPixelBounds) else {
                        continue
                    }
                    rememberImageCacheMetadata(for: key, image: image, format: .staticImage)
                    return imageResult(image)
                }
            } catch {
                continue
            }
        }
        return nil
    }

    public static func downloadImage(from url: URL,
                                     _ progressHandle: PTLoadImageProgressBlock? = nil,
                                     targetSize: CGSize? = nil,
                                     displayScale: CGFloat = 1) async -> PTLoadImageResult {
        await loadURLWithInFlightLease(url,
                                       iCloudDocumentName: "",
                                       progressHandle: progressHandle,
                                       targetSize: targetSize,
                                       displayScale: displayScale)
    }

    private static func downloadURLImage(from url: URL,
                                         _ progressHandle: PTLoadImageProgressBlock? = nil,
                                         targetSize: CGSize? = nil,
                                         displayScale: CGFloat = 1) async -> PTLoadImageResult {
        guard !Task.isCancelled else { return emptyResult() }

        do {
            if let cachedResult = await cachedImage(from: url,
                                                    targetSize: targetSize,
                                                    displayScale: displayScale) {
                return cachedResult
            }

            let data = try await downloadData(from: url,
                                              progressHandle: progressHandle)
            try Task.checkCancellation()
            let result = await loadImageFromData(data,
                                                 targetSize: targetSize,
                                                 displayScale: displayScale)
            if let image = result.firstImage {
                let animated = result.imageType == .gif
                let cacheKey = PTImageRequestKey(url: url,
                                                 targetSize: targetSize,
                                                 displayScale: displayScale,
                                                 animated: animated).cacheKey
                let cacheImage: UIImage
                if animated,
                   let frames = result.allImages,
                   !frames.isEmpty,
                   let animatedImage = UIImage.animatedImage(with: frames,
                                                             duration: result.loadTime) {
                    // Store the animation payload, not only its first frame.
                    cacheImage = animatedImage
                } else {
                    cacheImage = image
                }
                do {
                    try await ImageCache.default.store(cacheImage,
                                                       original: data,
                                                       forKey: cacheKey)
                    rememberImageCacheMetadata(for: cacheKey,
                                               image: cacheImage,
                                               format: animated ? .gif : .staticImage)
                } catch {
                    // A cache write failure must not discard a valid decoded
                    // result or turn a successful network request into an
                    // empty image.
                }
            }
            return result
        } catch {
            return emptyResult()
        }
    }

    /// Restores animated GIF frames from Kingfisher's downloaded data only when needed.
    /// Recupera los fotogramas GIF animados desde los datos descargados de Kingfisher solo cuando hace falta.
    /// 仅在需要时从 Kingfisher 的下载数据恢复 GIF 动画帧。
    private static func animatedResult(from value: ImageCacheResult,
                                       allowDataFallback: Bool,
                                       targetSize: CGSize? = nil,
                                       maximumPixelSize: Int? = nil,
                                       maximumPixelBounds: CGSize? = nil,
                                       cacheFormat: PTImageCacheFormat? = nil,
                                       displayScale: CGFloat = 1) async -> PTLoadImageResult? {
        guard let image = value.image else { return nil }
        guard (cacheFormat ?? imageCacheFormat(for: image)) == .gif else { return nil }

        if let frames = image.images, !frames.isEmpty {
            guard frames.count <= maximumGIFFrameCount,
                  animatedFramesFitPixelBudget(frames,
                                               maximumPixelBounds: maximumPixelBounds) else {
                return nil
            }
            return PTLoadImageResult(allImages: frames,
                                     firstImage: frames.first,
                                     loadTime: image.duration,
                                     imageType: .gif)
        }

        guard allowDataFallback else { return nil }
        // ImageCacheResult has no RetrieveImageResult.data provider. Use the
        // cached image's GIF representation as the cache-local fallback.
        // ImageCacheResult 不提供 RetrieveImageResult.data 闭包，因此只从
        // 缓存图片本身提取 GIF 原始数据。
        let data = image.kf.gifRepresentation()
        guard let data,
              data.count <= maximumImageDataBytes,
              detectImageType(from: data) == .gif else {
            return nil
        }

        let decodeTask = Task.detached(priority: .userInitiated, operation: {
            PTLoadImageFunction.decodeGIF(data: data,
                                          targetSize: targetSize,
                                          maximumPixelSize: maximumPixelSize,
                                          maximumPixelBounds: maximumPixelBounds,
                                          displayScale: displayScale)
        })
        let gifResult = await withTaskCancellationHandler(operation: {
            await decodeTask.value
        }, onCancel: {
            decodeTask.cancel()
        })
        guard let gifResult,
              !gifResult.images.isEmpty,
              animatedFramesFitPixelBudget(gifResult.images,
                                           maximumPixelBounds: maximumPixelBounds) else {
            return nil
        }

        return PTLoadImageResult(allImages: gifResult.images,
                                 firstImage: gifResult.images.first,
                                 loadTime: gifResult.duration,
                                 imageType: .gif)
    }

    fileprivate nonisolated static func downloadData(from url: URL,
                                                     progressHandle: PTLoadImageProgressBlock?) async throws -> Data {
        let request = URLRequest(url: url,
                                 cachePolicy: .useProtocolCachePolicy,
                                 timeoutInterval: 60)
        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              (200..<400).contains(httpResponse.statusCode) else {
            throw PTImageLoadingError.invalidResponse
        }
        if httpResponse.expectedContentLength > Int64(maximumImageDataBytes) {
            throw PTImageLoadingError.resourceTooLarge
        }

        var data = Data()
        if httpResponse.expectedContentLength > 0 {
            data.reserveCapacity(min(Int(httpResponse.expectedContentLength), maximumImageDataBytes))
        }
        var receivedSize: Int64 = 0
        let totalSize = max(0, httpResponse.expectedContentLength)
        let progressStride: Int64 = 64 * 1024
        var lastReportedSize: Int64 = 0
        let transportChunkSize = 64 * 1024
        var transportChunk = Data()
        transportChunk.reserveCapacity(transportChunkSize)
        for try await byte in bytes {
            guard receivedSize < Int64(maximumImageDataBytes) else {
                throw PTImageLoadingError.resourceTooLarge
            }
            transportChunk.append(byte)
            receivedSize += 1
            if transportChunk.count >= transportChunkSize {
                data.append(transportChunk)
                transportChunk.removeAll(keepingCapacity: true)
            }
            let shouldReport = receivedSize - lastReportedSize >= progressStride
                || (totalSize > 0 && receivedSize >= totalSize)
            if shouldReport, let progressHandle {
                lastReportedSize = receivedSize
                let reportedSize = receivedSize
                await MainActor.run {
                    progressHandle(reportedSize, totalSize)
                }
            }
        }
        if !transportChunk.isEmpty {
            data.append(transportChunk)
        }
        if let progressHandle, lastReportedSize != receivedSize {
            await MainActor.run {
                progressHandle(receivedSize, totalSize)
            }
        }
        guard data.count <= maximumImageDataBytes else {
            throw PTImageLoadingError.resourceTooLarge
        }
        return data
    }

    /// Converts GIF data into frames without isolating the operation to MainActor.
    /// Convierte datos GIF en un conjunto de fotogramas sin aislarlo al MainActor.
    /// 将 GIF 数据转换为帧数组，并避免绑定到 MainActor。
    public nonisolated static func handleGIFData(_ data: Data) -> [UIImage] {
        decodeGIF(data: data, maximumPixelSize: nil)?.images ?? []
    }
    
    /// Converts GIF data into images and duration without blocking MainActor.
    /// Convierte datos GIF en imágenes y duración sin bloquear el MainActor.
    /// 将 GIF 数据转换为图片和总时长，避免阻塞 MainActor。
    public nonisolated static func imagesAndDurationFromGif(data: Data) -> (images: [UIImage], duration: TimeInterval)? {
        decodeGIF(data: data, maximumPixelSize: nil)
    }

    /// Decodes GIF frames with optional downsampling and releases temporary Core Graphics objects per frame.
    /// Decodifica fotogramas GIF con reducción opcional y libera los objetos temporales por fotograma.
    /// 解码 GIF 帧，可选按目标像素降采样，并在每帧结束后释放临时对象。
    private nonisolated static func decodeGIF(data: Data,
                                              targetSize: CGSize? = nil,
                                              maximumPixelSize: Int?,
                                              maximumPixelBounds: CGSize? = nil,
                                              displayScale: CGFloat = 1) -> (images: [UIImage], duration: TimeInterval)? {
        guard data.count <= maximumImageDataBytes else {
            return nil
        }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }
        let effectivePixelBounds = maximumPixelBounds
            ?? PTImageDownsampler.pixelBounds(for: targetSize, scale: displayScale)

        let count = CGImageSourceGetCount(source)
        guard count > 0, count <= maximumGIFFrameCount,
              canDecodeImage(source: source,
                             frameCount: count,
                             targetSize: targetSize,
                             displayScale: displayScale) else { return nil }
        var images: [UIImage] = []
        images.reserveCapacity(count)
        var totalDuration: TimeInterval = 0
        var decodedPixelCount: Int64 = 0
        var decodeFailed = false

        for i in 0..<count {
            guard !Task.isCancelled else { return nil }
            autoreleasepool {
                let sourceMaximumPixelSize = PTImageDownsampler.maximumPixelSize(
                    for: source,
                    index: i,
                    targetSize: targetSize,
                    scale: displayScale)
                let frameMaximumPixelSize = min(maximumPixelSize ?? sourceMaximumPixelSize,
                                                sourceMaximumPixelSize)
                let options = imageDecodeOptions(maximumPixelSize: frameMaximumPixelSize)
                guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, i, options) else {
                    decodeFailed = true
                    return
                }
                let pixels = cgImage.width.multipliedReportingOverflow(by: cgImage.height)
                let accumulated = decodedPixelCount.addingReportingOverflow(Int64(pixels.partialValue))
                guard !pixels.overflow,
                      !accumulated.overflow,
                      accumulated.partialValue <= maximumDecodedPixelCount else {
                    decodeFailed = true
                    return
                }
                decodedPixelCount = accumulated.partialValue

                let frameDuration = PTLoadImageFunction.gifFrameDuration(source: source, index: i)
                totalDuration += frameDuration
                images.append(UIImage(cgImage: cgImage,
                                      scale: normalizedDisplayScale(displayScale),
                                      orientation: .up))
            }
        }

        guard !decodeFailed,
              images.count == count,
              animatedFramesFitPixelBudget(images,
                                           maximumPixelBounds: effectivePixelBounds) else {
            return nil
        }
        return (images, totalDuration)
    }

    private nonisolated static func canDecodeImage(at url: URL,
                                                   targetSize: CGSize?,
                                                   displayScale: CGFloat) -> Bool {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let fileSize = attributes[.size] as? NSNumber,
              fileSize.int64Value >= 0,
              fileSize.int64Value <= Int64(maximumImageDataBytes) else {
            return false
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return false
        }
        return canDecodeImage(source: source,
                              frameCount: 1,
                              targetSize: targetSize,
                              displayScale: displayScale)
    }

    /// Reads only ImageIO metadata before any frame is materialized. This
    /// prevents a large source from being decoded first and rejected later.
    private nonisolated static func canDecodeImage(source: CGImageSource,
                                                   frameCount: Int,
                                                   targetSize: CGSize?,
                                                   displayScale: CGFloat) -> Bool {
        let safeFrameCount = max(1, frameCount)
        let bounds = PTImageDownsampler.pixelBounds(for: targetSize,
                                                    scale: displayScale)
        let widthLimit = bounds.width.rounded(.up)
        let heightLimit = bounds.height.rounded(.up)
        let pixelBudget = maximumDecodedPixelCount
        var totalPixels: Int64 = 0

        for index in 0..<safeFrameCount {
            guard let sourceSize = PTImageDownsampler.sourcePixelSize(for: source, index: index) else {
                return false
            }

            let maximumPixelSize = PTImageDownsampler.maximumPixelSize(
                for: source,
                index: index,
                targetSize: targetSize,
                scale: displayScale)
            let decodeScale = min(1,
                                  CGFloat(maximumPixelSize) / max(sourceSize.width,
                                                                    sourceSize.height))
            let scaledWidth = (sourceSize.width * decodeScale).rounded(.up)
            let scaledHeight = (sourceSize.height * decodeScale).rounded(.up)
            guard scaledWidth.isFinite,
                  scaledHeight.isFinite,
                  scaledWidth >= 1,
                  scaledHeight >= 1,
                  scaledWidth <= widthLimit,
                  scaledHeight <= heightLimit else {
                return false
            }
            let width = Int64(scaledWidth)
            let height = Int64(scaledHeight)
            let framePixels = width.multipliedReportingOverflow(by: height)
            guard !framePixels.overflow, framePixels.partialValue > 0 else {
                return false
            }
            let nextTotal = totalPixels.addingReportingOverflow(framePixels.partialValue)
            guard !nextTotal.overflow, nextTotal.partialValue <= pixelBudget else {
                return false
            }
            totalPixels = nextTotal.partialValue
        }
        return true
    }

    /// Creates ImageIO options that keep decoding lazy and constrain peak pixel memory.
    /// Crea opciones de ImageIO para decodificación diferida y memoria máxima de píxeles.
    /// 创建 ImageIO 选项，延迟解码并限制峰值像素内存。
    private nonisolated static func imageDecodeOptions(maximumPixelSize: Int?) -> CFDictionary? {
        let maximumPixelSize = maximumPixelSize ?? PTImageDownsampler.defaultMaximumPixelSize
        guard maximumPixelSize > 0 else { return nil }
        return [
            kCGImageSourceCreateThumbnailFromImageAlways as String: true,
            kCGImageSourceCreateThumbnailWithTransform as String: true,
            kCGImageSourceShouldCache as String: false,
            kCGImageSourceShouldCacheImmediately as String: false,
            kCGImageSourceThumbnailMaxPixelSize as String: maximumPixelSize
        ] as CFDictionary
    }

    /// Decodes a still image at the requested maximum pixel size.
    /// Decodifica una imagen estática con el tamaño máximo de píxel solicitado.
    /// 按请求的最大像素尺寸解码静态图片。
    private nonisolated static func decodeImage(data: Data,
                                                targetSize: CGSize?,
                                                maximumPixelBounds: CGSize? = nil,
                                                displayScale: CGFloat) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              canDecodeImage(source: source,
                             frameCount: 1,
                             targetSize: targetSize,
                             displayScale: displayScale) else {
            return nil
        }
        guard let image = PTImageDownsampler.decode(data: data,
                                                    targetSize: targetSize,
                                                    scale: displayScale) else {
            return nil
        }
        let effectivePixelBounds = maximumPixelBounds
            ?? PTImageDownsampler.pixelBounds(for: targetSize, scale: displayScale)
        return imageFitsPixelBudget(image,
                                   maximumPixelBounds: effectivePixelBounds) ? image : nil
    }

    private nonisolated static func imageFitsPixelBudget(_ image: UIImage,
                                                         maximumPixelBounds: CGSize? = nil) -> Bool {
        guard let cgImage = image.cgImage else { return false }
        let pixels = cgImage.width.multipliedReportingOverflow(by: cgImage.height)
        guard !pixels.overflow,
              Int64(pixels.partialValue) <= maximumDecodedPixelCount else {
            return false
        }
        return imageFitsPixelBounds(cgImage,
                                    maximumPixelBounds: maximumPixelBounds)
    }

    private nonisolated static func animatedFramesFitPixelBudget(_ frames: [UIImage],
                                                                 maximumPixelBounds: CGSize? = nil) -> Bool {
        guard !frames.isEmpty,
              frames.count <= maximumGIFFrameCount else { return false }
        var totalPixels: Int64 = 0
        for frame in frames {
            guard let cgImage = frame.cgImage else { return false }
            guard imageFitsPixelBounds(cgImage,
                                       maximumPixelBounds: maximumPixelBounds) else {
                return false
            }
            let pixels = cgImage.width.multipliedReportingOverflow(by: cgImage.height)
            guard !pixels.overflow else { return false }
            let nextTotal = totalPixels.addingReportingOverflow(Int64(pixels.partialValue))
            guard !nextTotal.overflow,
                  nextTotal.partialValue <= maximumDecodedPixelCount else {
                return false
            }
            totalPixels = nextTotal.partialValue
        }
        return true
    }

    private nonisolated static func imageFitsPixelBounds(_ image: CGImage,
                                                         maximumPixelBounds: CGSize?) -> Bool {
        guard let maximumPixelBounds else { return true }
        guard maximumPixelBounds.width.isFinite,
              maximumPixelBounds.height.isFinite,
              maximumPixelBounds.width > 0,
              maximumPixelBounds.height > 0 else {
            return false
        }
        return CGFloat(image.width) <= maximumPixelBounds.width.rounded(.up)
            && CGFloat(image.height) <= maximumPixelBounds.height.rounded(.up)
    }

    private nonisolated static func validatedTargetSize(_ size: CGSize) -> CGSize? {
        guard size.width.isFinite, size.height.isFinite,
              size.width > 0, size.height > 0 else { return nil }
        return size
    }

    private nonisolated static func normalizedDisplayScale(_ scale: CGFloat) -> CGFloat {
        scale.isFinite && scale > 0 ? scale : 1
    }

    private nonisolated static func pixelTargetSize(_ size: CGSize?, scale: CGFloat) -> CGSize? {
        guard let size, let validSize = validatedTargetSize(size) else { return nil }
        return PTImageDownsampler.pixelBounds(for: validSize,
                                              scale: normalizedDisplayScale(scale))
    }

    private nonisolated static func imagePixelBounds(_ size: CGSize?, scale: CGFloat) -> CGSize {
        PTImageDownsampler.pixelBounds(for: size,
                                       scale: normalizedDisplayScale(scale))
    }

    private nonisolated static func maximumPixelSize(for size: CGSize?, displayScale: CGFloat = 1) -> Int? {
        let bounds = imagePixelBounds(size, scale: displayScale)
        let edge = max(bounds.width, bounds.height)
        guard edge.isFinite, edge > 0 else { return nil }
        return max(1, Int(edge.rounded(.up)))
    }

    private nonisolated static func gifFrameDuration(source: CGImageSource, index: Int) -> TimeInterval {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as NSDictionary?,
              let gifInfo = properties[kCGImagePropertyGIFDictionary] as? NSDictionary else {
            return 0.1
        }

        let unclampedDelay = (gifInfo[kCGImagePropertyGIFUnclampedDelayTime] as? NSNumber)?.doubleValue
        let clampedDelay = (gifInfo[kCGImagePropertyGIFDelayTime] as? NSNumber)?.doubleValue

        let delay = unclampedDelay ?? clampedDelay ?? 0.1
        guard delay.isFinite, delay > 0 else { return 0.1 }
        return delay < 0.011 ? 0.1 : delay
    }

    // English: Download both Live Photo resources concurrently and clean temporary files after the request.
    // Español: Descarga los dos recursos de Live Photo en paralelo y limpia los archivos temporales después.
    // 中文：并发下载 Live Photo 的两个资源，并在请求完成后清理临时文件。
    public static func downloadLivePhoto(photoURL: URL,
                                         videoURL: URL,
                                         contentMode: PHImageContentMode = .aspectFit,
                                         completion: @escaping @Sendable (PHLivePhoto?) -> Void) {

        Task {
            async let photoTask = downloadFileAsync(from: photoURL)
            async let videoTask = downloadFileAsync(from: videoURL)

            let downloadedPhotoURL = await photoTask
            let downloadedVideoURL = await videoTask

            guard let photo = downloadedPhotoURL,
                  let video = downloadedVideoURL else {
                removeTemporaryFiles([downloadedPhotoURL, downloadedVideoURL])
                completion(nil)
                return
            }

            let placeholderImage = UIImage(contentsOfFile: photo.path)
            PHLivePhoto.request(withResourceFileURLs: [photo, video],
                                placeholderImage: placeholderImage,
                                targetSize: placeholderImage?.size ?? .zero,
                                contentMode: contentMode) { livePhoto, _ in
                completion(livePhoto)
                removeTemporaryFiles([photo, video])
            }
        }
    }

    private static func downloadFileAsync(from url: URL) async -> URL? {
        return await withCheckedContinuation { continuation in
            downloadFile(from: url) { localURL in
                continuation.resume(returning: localURL)
            }
        }
    }

    // English: Use a unique temporary destination so concurrent downloads cannot overwrite one another.
    // Español: Usa un destino temporal único para que las descargas concurrentes no se sobrescriban.
    // 中文：使用唯一临时路径，避免并发下载相互覆盖文件。
    fileprivate static func downloadFile(from url: URL, completion: @escaping @Sendable (URL?) -> Void) {
        let task = URLSession.shared.downloadTask(with: url) { localURL, _, _ in
            guard let localURL = localURL else {
                completion(nil)
                return
            }

            let tempDirectory = FileManager.default.temporaryDirectory
            let fileExtension = url.pathExtension.isEmpty ? "tmp" : url.pathExtension
            let destinationURL = tempDirectory.appendingPathComponent("pt-livephoto-\(UUID().uuidString).\(fileExtension)")

            do {
                try FileManager.default.moveItem(at: localURL, to: destinationURL)
                completion(destinationURL)
            } catch {
                completion(nil)
            }
        }
        task.resume()
    }

    // English: Remove only the temporary resources created by the Live Photo download flow.
    // Español: Elimina solo los recursos temporales creados por la descarga de Live Photo.
    // 中文：只清理 Live Photo 下载流程创建的临时资源。
    private nonisolated static func removeTemporaryFiles(_ urls: [URL?]) {
        for url in urls.compactMap({ $0 }) {
            try? FileManager.default.removeItem(at: url)
        }
    }
}

// English: Bridge PTRichText remote attachments to the canonical Core image loader.
// Español: Conecta los adjuntos remotos de PTRichText con el cargador de imágenes canónico de Core.
// 中文：将 PTRichText 远程附件接入 Core 的统一图片加载入口。
@MainActor
public extension PTLoadImageFunction {
    // English: Keep dynamic rich-text sources on the existing typed image pipeline.
    // Español: Mantiene las fuentes dinámicas de texto enriquecido en el canal de imágenes tipado existente.
    // 中文：让富文本动态来源统一进入现有的类型化图片加载管线。
    static func loadImage(source: Any,
                          iCloudDocumentName: String = "",
                          progressHandle: PTLoadImageProgressBlock? = nil,
                          targetSize: CGSize? = nil,
                          displayScale: CGFloat = 1) async -> PTLoadImageResult {
        await loadImage(contentData: source,
                        iCloudDocumentName: iCloudDocumentName,
                        progressHandle: progressHandle,
                        targetSize: targetSize,
                        displayScale: displayScale)
    }

    // English: Resolve only the video source forms supported by the rich-text adapter.
    // Español: Resuelve únicamente las fuentes de vídeo admitidas por el adaptador de texto enriquecido.
    // 中文：只解析富文本适配器明确支持的视频来源。
    static func videoAsset(for source: Any) -> AVAsset? {
        switch source {
        case let asset as AVAsset:
            return asset
        case let typedSource as PTImageSource:
            switch typedSource {
            case .avAsset(let asset, _, _): return asset
            case .videoURL(let url, _, _): return AVURLAsset(url: url)
            default: return nil
            }
        case let url as URL:
            return AVURLAsset(url: url)
        case let string as String:
            if let url = URL(string: string), url.scheme != nil {
                return AVURLAsset(url: url)
            }
            let url = URL(fileURLWithPath: string)
            return FileManager.default.fileExists(atPath: url.path) ? AVURLAsset(url: url) : nil
        default:
            return nil
        }
    }

    // English: Build the Core-backed loader so PTRichText never creates a second download or thumbnail pipeline.
    // Español: Construye el cargador respaldado por Core para que PTRichText no cree otro canal de descarga o miniaturas.
    // 中文：创建由 Core 支持的加载器，避免 PTRichText 再造一套下载或缩略图管线。
    static func makeRichTextMediaLoader() -> PTRichTextMediaLoader {
        PTRichTextMediaLoader(imageLoader: { source, targetSize in
            let result = await Self.loadImage(source: source, targetSize: targetSize)
            guard let image = result.firstImage else {
                throw PTRichTextMediaError.imageLoadFailed
            }
            return image
        }, videoPosterLoader: { source, frameNumber, time, targetSize in
            let image: UIImage?
            if let time,
               time.isNumeric,
               let asset = Self.videoAsset(for: source) {
                image = await PTVideoThumbnailService.image(for: asset,
                                                            at: time,
                                                            maximumSize: targetSize)
            } else {
                image = await Self.loadImage(source: source, targetSize: targetSize).firstImage
            }
            guard let image else {
                throw PTRichTextMediaError.thumbnailGenerationFailed
            }

            let metadata = await Self.richTextVideoMetadata(for: source)
            return PTRichTextVideoLoadResult(image: image, metadata: metadata)
        }, videoMetadataLoader: { source in
            await Self.richTextVideoMetadata(for: source)
        })
    }

    // English: Read only the small video metadata needed by the rich-text poster renderer.
    // Español: Lee solo los metadatos de vídeo necesarios para el renderizador de póster enriquecido.
    // 中文：只读取富文本封面渲染所需的少量视频元数据。
    private static func richTextVideoMetadata(for source: Any) async -> PTRichTextVideoMetadata {
        guard let asset = videoAsset(for: source) else { return .init() }

        let duration: TimeInterval?
        if let loadedDuration = try? await asset.load(.duration),
           loadedDuration.seconds.isFinite,
           loadedDuration.seconds >= 0 {
            duration = loadedDuration.seconds
        } else {
            duration = nil
        }

        let naturalSize: CGSize?
        if let track = try? await asset.loadTracks(withMediaType: .video).first {
            naturalSize = try? await track.load(.naturalSize)
        } else {
            naturalSize = nil
        }

        let isLocal = (asset as? AVURLAsset)?.url.isFileURL
        return PTRichTextVideoMetadata(duration: duration,
                                       naturalSize: naturalSize,
                                       isLocal: isLocal)
    }

    // English: Use PTLoadImageFunction for remote text images and keep UIKit work on MainActor.
    // Español: Usa PTLoadImageFunction para imágenes remotas de texto y mantiene UIKit en MainActor.
    // 中文：远程文本图片统一使用 PTLoadImageFunction，并保证 UIKit 工作在 MainActor。
    static func makeTextAttachmentCoordinator() -> PTTextAttachmentCoordinator {
        PTTextAttachmentCoordinator(imageLoader: { url, targetSize in
            let result = await PTLoadImageFunction.loadImage(source: .url(url),
                                                              targetSize: targetSize)
            guard let image = result.firstImage else {
                throw PTImageLoadingError.invalidResponse
            }
            return image
        })
    }
}
