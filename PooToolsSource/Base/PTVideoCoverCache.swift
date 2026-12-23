//
//  PTVideoCoverCache.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 26/1/2026.
//  Copyright © 2026 crazypoo. All rights reserved.
//

import UIKit
import AVFoundation
import CryptoKit
#if canImport(PToolsCore)
import PToolsCore
#endif
#if canImport(PToolsTransferCore)
import PToolsTransferCore
#endif

// Serializes thumbnail file I/O so image decoding and disk access never block MainActor.
// Serializa el acceso a los archivos para que la decodificación y el disco no bloqueen MainActor.
// 串行化缩略图文件 I/O，避免图片解码和磁盘访问阻塞 MainActor。
private actor PTVideoCoverDiskStore {
    func readData(for key: String) async -> Data? {
        let cacheKey = PTMediaCacheKey(resourceIdentifier: key, variant: .videoThumbnail)
        return await PTMediaCache.shared.data(for: cacheKey)
    }

    func writeData(_ data: Data, for key: String) async {
        let cacheKey = PTMediaCacheKey(resourceIdentifier: key, variant: .videoThumbnail)
        await PTMediaCache.shared.insert(data, for: cacheKey)
    }
}

/// 统一的视频缓存数据对象
/// 符合 Sendable 协议，确保可在多线程间安全传递
@MainActor
public struct PTVideoCacheItem {
    /// 原始的远程视频 URL
    public let originalURLString: String
    
    /// 缓存的封面图
    public var coverImage: UIImage?
    
    /// 缓存的本地视频路径（如果还没有下载完，则为 nil）
    public var localVideoURL: URL?
    
    /// 便利属性：是否视频和封面都已经准备好了
    public var isFullyCached: Bool {
        return coverImage != nil && localVideoURL != nil
    }
}

/// 视频管理核心类
/// 标记为 Sendable，因为它是不可变的纯功能单例
public final class PTVideoManager: Sendable {
    
    public static let shared = PTVideoManager()
    private init() {}
    
    /// 核心方法：通过 URL 获取视频缓存对象
    /// - Parameters:
    ///   - urlString: 视频的原始 URL 字符串
    ///   - autoCacheVideo: 是否在获取封面的同时，顺便在后台下载视频？
    ///   - progress: 下载进度回调（需符合 @Sendable）
    ///   - coverReady: 封面就绪回调（主线程执行，需符合 @Sendable）
    ///   - videoReady: 视频就绪回调（主线程执行，可选，需符合 @Sendable）
    @MainActor public func getVideoItem(for urlString: String,
                             autoCacheVideo: Bool = false,
                             progress: FileDownloadProgress? = nil,
                             coverReady: @escaping @MainActor @Sendable (PTVideoCacheItem) -> Void,
                             videoReady: (@MainActor @Sendable (PTVideoCacheItem) -> Void)? = nil) {
        
        guard let url = URL(string: urlString) else { return }
        
        // 步骤 1：在最外层准备初始状态，并冻结为 let 常量
        var tempInitialItem = PTVideoCacheItem(originalURLString: urlString)
        tempInitialItem.localVideoURL = PTVideoFileCache.shared.cachedFileURL(for: url)
        let initialItem = tempInitialItem // 冻结为常量
        
        // 开始异步获取封面
        PTVideoCoverCache.getVideoFirstImage(videoUrl: urlString) { image in
            // 步骤 2：在外层闭包中创建一个局部的 var 进行修改
            var currentItem = initialItem
            currentItem.coverImage = image
            
            // 步骤 3：🌟 关键修复点 🌟
            // 在进入下一个并发闭包（prepareVideo）或返回主线程之前，
            // 将修改好的 currentItem 再次“冻结”成一个局部的 let 常量！
            let frozenItemAfterCover = currentItem
            
            // 现在捕获 frozenItemAfterCover 是绝对安全的
            coverReady(frozenItemAfterCover)
            
            // 检查是否需要下载
            if autoCacheVideo && frozenItemAfterCover.localVideoURL == nil {
                PTVideoFileCache.shared.prepareVideo(url: url, progress: progress) { localURL in
                    // 步骤 4：在内层闭包中，基于刚才冻结的 let 常量，再创建一个 var 用于最终修改
                    var finalItem = frozenItemAfterCover
                    if let localURL = localURL {
                        finalItem.localVideoURL = localURL
                    }
                    
                    // 最后一次回调
                    videoReady?(finalItem)
                }
            } else {
                // 如果不需要下载，直接返回冻结的状态
                videoReady?(frozenItemAfterCover)
            }
        }
    }
}

// English: Video file quota maintenance uses metadata only and never decodes a cached movie.
// Español: El mantenimiento de cuota usa solo metadatos y nunca decodifica una película en caché.
// 中文：视频文件容量维护只读取文件元数据，不解码缓存视频。
private actor PTVideoFileDiskMaintenance {
    private let directory: URL
    private let maximumSize: Int64
    private let targetSize: Int64

    init(directory: URL, policy: PTCachePolicy) {
        self.directory = directory
        self.maximumSize = policy.diskLimit ?? 512 * 1024 * 1024
        self.targetSize = policy.diskTarget ?? 384 * 1024 * 1024
    }

    func trimIfNeeded() {
        guard let files = try? FileManager.default.contentsOfDirectory(at: directory,
                                                                        includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey],
                                                                        options: [.skipsHiddenFiles]) else { return }
        var totalSize: Int64 = 0
        var entries: [(url: URL, size: Int64, date: Date)] = []
        for url in files where url.pathExtension != "part" {
            autoreleasepool {
                guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]),
                      let fileSize = values.fileSize,
                      fileSize > 0 else { return }
                let size = Int64(fileSize)
                totalSize += size
                entries.append((url, size, values.contentModificationDate ?? .distantPast))
            }
        }
        guard totalSize > maximumSize else { return }
        entries.sort { $0.date < $1.date }
        for entry in entries {
            try? FileManager.default.removeItem(at: entry.url)
            totalSize -= entry.size
            if totalSize <= targetSize { break }
        }
    }
}

// English: Keep video-file consumers behind one explicit coordinator while the
// transfer service owns the shared in-flight request and subscriber lifecycle.
// Español: Mantiene a los consumidores de archivos de vídeo detrás de un
// coordinador explícito mientras el servicio de transferencia posee la
// solicitud en vuelo compartida y el ciclo de vida de sus suscriptores.
// 中文：视频文件消费者统一经过显式协调器；实际的请求去重和订阅者生命周期
// 由传输服务统一负责。
private actor PTVideoFileDownloadCoordinator {
    static let shared = PTVideoFileDownloadCoordinator()

    func download(from sourceURL: URL,
                  to destinationURL: URL,
                  progress: PTTransferProgressHandler?) async throws -> URL {
        try await PTTransferFileDownloadService.shared.download(
            from: sourceURL,
            to: destinationURL,
            allowsResume: true,
            progress: progress
        )
    }
}

/// Video file cache manager.
/// Gestor de caché de archivos de vídeo.
/// 视频文件沙盒缓存管理类。
public final class PTVideoFileCache: Sendable {

    public static let shared = PTVideoFileCache()
    
    private let directoryName = "PTVideoFileCache"
    
    // 🌟 Swift 6 改进：摒弃 lazy var，改为通过 init 初始化的 let 常量，彻底消除并发读写隐患
    // English: The policy is immutable and shared with the maintenance actor.
    // Español: La política es inmutable y se comparte con el actor de mantenimiento.
    // 中文：策略不可变，并与维护 Actor 共享。
    private let cachePolicy = PTCachePolicy(namespace: "media.video-file",
                                             diskLimit: 512 * 1024 * 1024,
                                             diskTarget: 384 * 1024 * 1024)
    private let cacheDirectory: URL
    private let diskMaintenance: PTVideoFileDiskMaintenance

    private init() {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        let dir = base.appendingPathComponent(directoryName, isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        self.cacheDirectory = dir
        self.diskMaintenance = PTVideoFileDiskMaintenance(directory: dir, policy: cachePolicy)
    }

    /// 同一个 URL → 同一个文件路径
    public func cacheURL(for videoURL: URL) -> URL {
        let key = PTVideoCoverCache.cacheKeyForVideo(videoURL.absoluteString)
        let ext = videoURL.pathExtension.isEmpty ? "mp4" : videoURL.pathExtension
        return cacheDirectory.appendingPathComponent("\(key).\(ext)")
    }

    /// 获取已缓存的本地文件 URL（若文件不存在或损坏则返回 nil）
    public func cachedFileURL(for url: URL) -> URL? {
        guard !url.isFileURL else {
            return FileManager.default.fileExists(atPath: url.path) ? url : nil
        }

        let localURL = cacheURL(for: url)

        guard FileManager.default.fileExists(atPath: localURL.path) else {
            return nil
        }

        // 防止 0 字节 / 下载未完成的脏文件
        if let attr = try? FileManager.default.attributesOfItem(atPath: localURL.path),
           let fileSize = attr[.size] as? NSNumber,
           fileSize.int64Value > 0 {
            return localURL
        }
        return nil
    }
    
    /// 核心：获取可用的视频文件（本地已有则直接返回，没有则调用网络库下载）
    public func prepareVideo(url: URL,
                             progress: FileDownloadProgress? = nil,
                             completion: @escaping @MainActor @Sendable (URL?) -> Void) {
        _ = prepareVideoTask(url: url, progress: progress, completion: completion)
    }

    /// Cancel only this subscriber; the transfer service keeps other subscribers alive.
    @discardableResult public func prepareVideoTask(url: URL,
                             progress: FileDownloadProgress? = nil,
                             completion: @escaping @MainActor @Sendable (URL?) -> Void) -> Task<Void, Never> {
        let progressHandler: PTTransferProgressHandler?
        if let progress {
            progressHandler = { snapshot in
                await progress(snapshot.completed,
                               snapshot.total ?? 0,
                               snapshot.fraction)
            }
        } else {
            progressHandler = nil
        }

        return Task { @MainActor in
            guard !Task.isCancelled else { completion(nil); return }
            // 本地文件直接返回
            if let cached = cachedFileURL(for: url) {
                completion(cached)
                return
            }

            let localURL = cacheURL(for: url)
            do {
                _ = try await PTVideoFileDownloadCoordinator.shared.download(from: url,
                                                                               to: localURL,
                                                                               progress: progressHandler)
                await diskMaintenance.trimIfNeeded()
                completion(Task.isCancelled ? nil : localURL)
            } catch {
                completion(nil)
            }
        }
    }
}

/// Video cover cache and thumbnail request coordinator.
/// Caché de portadas de vídeo y coordinador de solicitudes de miniaturas.
/// 视频封面缓存与缩略图请求协调器。
@MainActor
private final class PTVideoCoverPendingTask {
    private let task: Task<UIImage?, Never>
    // English: Remove the entry only after the shared generation task really finishes.
    // Español: Elimina la entrada solo cuando termina realmente la tarea compartida.
    // 中文：只有共享生成任务真正结束后才移除字典中的记录。
    private let onFinish: @MainActor (PTVideoCoverPendingTask) -> Void
    private var waiters: [UUID: CheckedContinuation<UIImage?, Never>] = [:]
    private var cancelledBeforeRegistration = Set<UUID>()
    private var didFinish = false
    private var result: UIImage?

    init(operation: @escaping @MainActor @Sendable () async -> UIImage?,
         onFinish: @escaping @MainActor (PTVideoCoverPendingTask) -> Void) {
        self.onFinish = onFinish
        let task = Task { @MainActor in
            await operation()
        }
        self.task = task

        Task { @MainActor [weak self] in
            let image = await task.value
            self?.finish(with: image)
            if let self {
                self.onFinish(self)
            }
        }
    }

    // English: Cancel pending thumbnail work before releasing decoded images during memory pressure.
    // Español: Cancela las miniaturas pendientes antes de liberar imágenes decodificadas bajo presión de memoria.
    // 中文：内存紧张时先取消待处理缩略图任务，再释放已经解码的图片。
    func cancel() {
        task.cancel()
    }

    func wait() async -> UIImage? {
        let waiterID = UUID()
        return await withTaskCancellationHandler(operation: {
            await withCheckedContinuation { continuation in
                register(waiterID: waiterID, continuation: continuation)
            }
        }, onCancel: {
            Task { @MainActor [weak self] in
                self?.cancel(waiterID: waiterID)
            }
        })
    }

    var isFinished: Bool {
        didFinish
    }

    private func register(waiterID: UUID,
                          continuation: CheckedContinuation<UIImage?, Never>) {
        guard !didFinish else {
            continuation.resume(returning: result)
            return
        }

        if cancelledBeforeRegistration.remove(waiterID) != nil {
            continuation.resume(returning: nil)
            cancelTaskIfUnobserved()
            return
        }

        waiters[waiterID] = continuation
    }

    private func cancel(waiterID: UUID) {
        guard !didFinish else { return }

        if let continuation = waiters.removeValue(forKey: waiterID) {
            continuation.resume(returning: nil)
        } else {
            cancelledBeforeRegistration.insert(waiterID)
        }
        cancelTaskIfUnobserved()
    }

    private func cancelTaskIfUnobserved() {
        guard !didFinish, waiters.isEmpty else { return }
        task.cancel()
    }

    private func finish(with image: UIImage?) {
        guard !didFinish else { return }
        didFinish = true
        result = image
        let continuations = Array(waiters.values)
        waiters.removeAll(keepingCapacity: false)
        cancelledBeforeRegistration.removeAll(keepingCapacity: false)
        for continuation in continuations {
            continuation.resume(returning: image)
        }
    }
}

public enum PTVideoCoverCache {
    // English: Keep thumbnail limits aligned with the shared cache contract.
    // Español: Mantiene los límites de miniaturas alineados con el contrato común.
    // 中文：让缩略图限制与统一缓存契约保持一致。
    @MainActor private static let cachePolicy = PTCachePolicy(countLimit: 100,
                                                               costLimit: 50 * 1024 * 1024,
                                                               namespace: "media.video-thumbnail")

    @MainActor private static let memoryCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = cachePolicy.countLimit
        cache.totalCostLimit = cachePolicy.costLimit
        return cache
    }()

    @MainActor private static var pendingTasks: [String: PTVideoCoverPendingTask] = [:]
    @MainActor private static let memoryWarningRegistration: UUID = PTMemoryWarningCoordinator.shared.register {
        PTVideoCoverCache.memoryCache.removeAllObjects()
        PTVideoCoverCache.pendingTasks.values.forEach { $0.cancel() }
        PTVideoCoverCache.pendingTasks.removeAll(keepingCapacity: false)
    }
    private static let diskStore = PTVideoCoverDiskStore()

    /// Loads a cached thumbnail or generates the requested one-based frame.
    /// Carga una miniatura en caché o genera el fotograma solicitado, empezando en uno.
    /// 读取缓存缩略图，或生成从 1 开始计数的指定帧。
    @MainActor
    public static func image(for videoURL: URL,
                             frameNumber: Int = 10,
                             maximumSize: CGSize = PTVideoThumbnailService.defaultMaximumSize,
                             appliesPreferredTrackTransform: Bool = true) async -> UIImage? {
        _ = memoryWarningRegistration
        let key = thumbnailCacheKey(for: videoURL,
                                    frameNumber: frameNumber,
                                    maximumSize: maximumSize,
                                    appliesPreferredTrackTransform: appliesPreferredTrackTransform)

        if let image = memoryCache.object(forKey: key as NSString) {
            return image
        }

        let pendingTask: PTVideoCoverPendingTask
        if let existingTask = pendingTasks[key] {
            pendingTask = existingTask
        } else {
            pendingTask = PTVideoCoverPendingTask(
                operation: { @MainActor in
                    if let data = await diskStore.readData(for: key),
                       let image = await decodeImage(from: data) {
                        return image
                    }

                    guard !Task.isCancelled else { return nil }
                    let image = await PTVideoThumbnailService.image(for: videoURL,
                                                                    frameNumber: frameNumber,
                                                                    maximumSize: maximumSize,
                                                                    appliesPreferredTrackTransform: appliesPreferredTrackTransform)
                    guard !Task.isCancelled, let image else { return nil }
                    if let data = await encodeJPEG(image) {
                        await diskStore.writeData(data, for: key)
                    }
                    return image
                },
                onFinish: { finishedTask in
                    if pendingTasks[key] === finishedTask {
                        pendingTasks[key] = nil
                    }
                }
            )
            pendingTasks[key] = pendingTask
        }

        let image = await pendingTask.wait()
        if pendingTask.isFinished, pendingTasks[key] === pendingTask {
            pendingTasks[key] = nil
        }

        if let image {
            memoryCache.setObject(image,
                                  forKey: key as NSString,
                                  cost: imageMemoryCost(image))
        }
        return image
    }

    /// Keeps the legacy first-frame callback API and delegates to the canonical service.
    /// Mantiene la API heredada de callback del primer fotograma y delega en el servicio canónico.
    /// 保留旧的首帧回调 API，并代理到统一服务。
    @MainActor
    public static func getVideoFirstImage(videoUrl: String,
                                          maximumSize: CGSize = PTVideoThumbnailService.defaultMaximumSize,
                                          closure: @escaping @MainActor (UIImage?) -> Void) {
        guard let url = URL(string: videoUrl) else {
            closure(nil)
            return
        }

        Task { @MainActor in
            let image = await image(for: url,
                                    frameNumber: 1,
                                    maximumSize: maximumSize)
            closure(image)
        }
    }

    /// Keeps the legacy first-frame generation callback API.
    /// Mantiene la API heredada de callback para generar el primer fotograma.
    /// 保留旧的首帧生成回调 API。
    @MainActor
    static func generateFirstFrame(videoUrl: String,
                                   maximumSize: CGSize,
                                   completion: @escaping @MainActor (UIImage?) -> Void) {
        guard let url = URL(string: videoUrl) else {
            completion(nil)
            return
        }
        PTVideoThumbnailService.image(for: url,
                                     maximumSize: maximumSize,
                                     completion: completion)
    }

    /// Preserves the URL-only key used by the video file cache.
    /// Conserva la clave basada únicamente en URL utilizada por la caché de archivos de vídeo.
    /// 保留视频文件缓存使用的 URL-only 键。
    static func cacheKeyForVideo(_ url: String) -> String {
        let data = Data(url.utf8)
        let hash = SHA256.hash(data: data)
        return hash.compactMap { String(format: "%02x", $0) }.joined()
    }

    /// Writes a JPEG cache entry atomically on a utility task.
    /// Escribe atómicamente una entrada JPEG de caché en una tarea de utilidad.
    /// 在 utility 任务中以原子方式写入 JPEG 缓存项。
    @MainActor
    static func saveImageToDisk(_ image: UIImage, key: String) {
        Task { @MainActor in
            guard let data = await encodeJPEG(image) else { return }
            await diskStore.writeData(data, for: key)
        }
    }
}

private extension PTVideoCoverCache {
    // English: Decode cached images on a utility executor instead of the MainActor.
    // Español: Decodifica las imágenes en caché en un ejecutor de utilidad y no en MainActor.
    // 中文：在 utility 执行器上解码缓存图片，避免阻塞 MainActor。
    static func decodeImage(from data: Data) async -> UIImage? {
        await Task.detached(priority: .userInitiated) {
            PTImageDownsampler.decode(data: data, targetSize: nil)
        }.value
    }

    // English: Encode generated thumbnails away from UI work before writing the disk cache.
    // Español: Codifica las miniaturas generadas dentro del actor UI para no cruzar UIImage entre actores.
    // 中文：在 UI actor 内编码生成的缩略图，避免 UIImage 跨 actor 传递。
    static func encodeJPEG(_ image: UIImage) async -> Data? {
        // English: The input is a UIKit object; keeping this small thumbnail encode actor-bound avoids a data race.
        // Español: La entrada es un objeto UIKit; mantener esta pequeña codificación en el actor evita una carrera.
        // 中文：输入是 UIKit 对象；小尺寸封面在当前 actor 内编码可避免数据竞争。
        image.jpegData(compressionQuality: 0.8)
    }

    static func thumbnailCacheKey(for url: URL,
                                  frameNumber: Int,
                                  maximumSize: CGSize,
                                  appliesPreferredTrackTransform: Bool) -> String {
        let safeFrameNumber = max(frameNumber, 1)
        // Keep invalid dimensions out of integer conversion and make the cache key deterministic.
        // Evita convertir dimensiones inválidas a enteros y mantiene determinista la clave de caché.
        // 避免将非法尺寸转换为整数，并保证缓存键稳定。
        let size = "\(sizeComponent(maximumSize.width))x\(sizeComponent(maximumSize.height))"
        let localVersion: String
        if url.isFileURL,
           let attributes = try? FileManager.default.attributesOfItem(atPath: url.path) {
            let byteCount = (attributes[.size] as? NSNumber)?.int64Value ?? 0
            let modified = (attributes[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
            localVersion = "|bytes:\(byteCount)|modified:\(modified)"
        } else {
            localVersion = ""
        }

        // English: Version the key because this cache now stores pixel-bounded covers.
        // Español: Versiona la clave porque esta caché ahora guarda portadas limitadas por píxeles.
        // 中文：由于缓存现在按像素限制封面尺寸，因此升级缓存键版本。
        let rawKey = "pt-video-cover-v3|unit:px|url:\(url.absoluteString)|frame:\(safeFrameNumber)|size:\(size)|transform:\(appliesPreferredTrackTransform)\(localVersion)"
        return cacheKeyForVideo(rawKey)
    }

    static func sizeComponent(_ value: CGFloat) -> String {
        guard value.isFinite else { return "invalid" }
        return String(describing: max(value, 0).rounded(.up))
    }

    static func imageMemoryCost(_ image: UIImage) -> Int {
        guard let cgImage = image.cgImage else { return 0 }
        let (pixelCount, pixelOverflow) = cgImage.width.multipliedReportingOverflow(by: cgImage.height)
        guard !pixelOverflow else { return Int.max }
        let (byteCount, byteOverflow) = pixelCount.multipliedReportingOverflow(by: 4)
        return byteOverflow ? Int.max : byteCount
    }
}
