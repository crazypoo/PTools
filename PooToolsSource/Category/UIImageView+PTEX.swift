//
//  UIImageView+PTEX.swift
//  PooTools_Example
//
//  Created by jax on 2022/10/4.
//  Copyright © 2022 crazypoo. All rights reserved.
//

#if !os(macOS)

import UIKit
import SnapKit
import Kingfisher
import ImageIO
import Photos
import ObjectiveC
import AVFoundation // 补充导入以支持 AVAsset

@MainActor
private final class PTGIFLoaderOwner {
    weak var view: UIView?

    init(view: UIView?) {
        self.view = view
    }

    func remove() {
        view?.removeFromSuperview()
        view = nil
    }
}

public extension UIImageView {
    //MARK: 獲取圖片的某像素點的顏色
    @objc func getImagePointColor(point:CGPoint) -> UIColor {
        if let currentImage = image {
            let thumbSize = currentImage.size
            guard bounds.width > 0, bounds.height > 0 else { return .clear }

            // 当前点在图片中的相对位置 (优化：移除 CGPointMake，使用原生 CGPoint)
            let pInImage = CGPoint(x: point.x * thumbSize.width / self.bounds.width,
                                   y: point.y * thumbSize.height / self.bounds.height)
            return currentImage.getImagePointColor(point: pInImage)
        } else {
            return .clear
        }
    }
    
    // Canonical name: the implementation uses Kingfisher, not SDWebImage.
    @objc func pt_setWebImage(imageString: String,
                              placeholder: UIImage? = nil,
                              loadedHandler: PTImageLoadHandler? = nil) {
        let requestID = UUID()
        objc_setAssociatedObject(self, &AssociatedKeys.webImageRequestID, requestID, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        let empty = placeholder ?? PTAppBaseConfig.share.defaultPlaceholderImage
        guard let url = URL(string: imageString) else {
            loadedHandler?(PTImageLoadingError.unsupportedSource, nil, nil)
            return
        }
        kf.setImage(with: url, placeholder: empty, options: PTAppBaseConfig.share.webImageLoadOptions()) { [weak self] result in
            guard let self,
                  let currentID = objc_getAssociatedObject(self, &AssociatedKeys.webImageRequestID) as? UUID,
                  currentID == requestID else { return }
            switch result {
            case .success(let result):
                loadedHandler?(nil,result.originalSource.url,result.image)
            case .failure(let error):
                loadedHandler?(error,nil,nil)
            }
        }
    }
    
    // MARK: - Runtime
    func loadImage(contentData: Any,
                   iCloudDocumentName: String = "",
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
                   /// English: Optional decode size for image views whose own bounds are not ready yet.
                   /// Español: Tamaño de decodificación opcional para vistas de imagen cuyos límites aún no están listos.
                   /// 中文：当图片视图自身尺寸尚未完成布局时，用于图片解码的可选目标尺寸。
                   targetSize: CGSize? = nil,
                   progressHandle: (@MainActor @Sendable (_ receivedSize: Int64, _ totalSize: Int64) -> Void)? = nil,
                   preserveCurrentImage: Bool = false,
                   loadFinish: (@MainActor @Sendable (PTLoadImageResult) -> Void)? = nil) {
        // English: Reuse the current view bounds as a safe downsampling hint when layout is ready.
        // Español: Usa los límites actuales de la vista como sugerencia segura cuando el diseño está listo.
        // 中文：布局完成时使用当前视图尺寸作为安全的降采样提示。
        let resolvedTargetSize = targetSize ?? (bounds.size.width > 0 && bounds.size.height > 0 ? bounds.size : nil)
        let configuration = PTImageLoadConfiguration(iCloudDocumentName: iCloudDocumentName,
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
                                                     targetSize: resolvedTargetSize,
                                                     displayScale: window?.screen.scale ?? PTSceneContext.activeWindow()?.screen.scale ?? 1)
        pt_loadCoreImage(
            contentData: contentData,
            configuration: configuration,
            progressHandle: progressHandle,
            setImageBlock: { [weak self] image in
                self?.image = image // UIImageView 特有的渲染方式
            },
            preserveCurrentImage: preserveCurrentImage,
            loadFinish: loadFinish
        )
    }
    
    //MARK: 視頻剪輯
    var frameForImageInImageViewAspectFit: CGRect {
        if let img = self.image {
            let imageRatio = img.size.width / img.size.height
            let viewRatio = self.frame.size.width / self.frame.size.height
            if (imageRatio < viewRatio) {
                let scale = self.frame.size.height / img.size.height
                let width = scale * img.size.width
                let topLeftX = (self.frame.size.width - width) * 0.5
                return CGRect(x: topLeftX, y: 0, width: width, height: self.frame.size.height)
            } else {
                let scale = self.frame.size.width / img.size.width
                let height = scale * img.size.height
                let topLeftY = (self.frame.size.height - height) * 0.5
                return CGRect(x: 0, y: topLeftY, width: self.frame.size.width, height: height)
            }
        }
        return .zero
    }
    
    var imageFrame: CGRect {
        // 与 frameForImageInImageViewAspectFit 逻辑一致，保留以作兼容
        return frameForImageInImageViewAspectFit
    }
    
    func hdrSet(hdrModel:UIImage.DynamicRange = .constrainedHigh) {
        self.preferredImageDynamicRange = hdrModel
    }
}

/*
 GIF 播放逻辑
 */
public typealias PTGIFImageTask = (UIImageView) -> Void
public typealias PTGIFImageFailTask = (UIImageView,URL,Error?) -> Void

private enum PTUIImageViewGIFAdvanceResult {
    case advanced
    case terminal
    case interrupted
}

public extension UIImageView {
    /// Set an image and a manager to an existing UIImageView. If the image is not an GIF image, set it in normal way and remove self form PTGifManager
    /// WARNING : this overwrite any previous gif.
    /// - Parameter gifImage: The UIImage containing the gif backing data
    /// - Parameter manager: The manager to handle the gif display
    /// - Parameter loopCount: The number of loops we want for this gif. -1 means infinite.
    func setImage(_ image: UIImage, manager: PTGifManager? = nil, loopCount: Int = -1) {
        let manager_new = manager ?? PTGifManager.defaultManager
        if let _ = image.imageData {
            setGifImage(image, manager: manager_new, loopCount: loopCount)
        } else {
            cancelGifDownload()
            guard resetGIFBinding(notifyStop: true) else { return }
            self.image = image
        }
    }
}

public extension UIImageView {
    
    // MARK: - Inits
    /// Convenience initializer. Creates a gif holder (defaulted to infinite loop).
    /// - Parameter gifImage: The UIImage containing the gif backing data
    /// - Parameter manager: The manager to handle the gif display
    convenience init(gifImage: UIImage, manager: PTGifManager? = nil, loopCount: Int = -1) {
        let manager_new = manager ?? PTGifManager.defaultManager
        self.init()
        setGifImage(gifImage,manager: manager_new, loopCount: loopCount)
    }
    
    /// Convenience initializer. Creates a gif holder (defaulted to infinite loop).
    ///
    /// - Parameter gifImage: The UIImage containing the gif backing data
    /// - Parameter manager: The manager to handle the gif display
    convenience init(gifURL: URL, manager: PTGifManager? = nil, loopCount: Int = -1) {
        let manager_new = manager ?? PTGifManager.defaultManager
        self.init()
        setGifFromURL(gifURL, manager: manager_new, loopCount: loopCount)
    }
    
    /// Set a gif image and a manager to an existing UIImageView.
    /// WARNING : this overwrite any previous gif.
    /// - Parameter gifImage: The UIImage containing the gif backing data
    /// - Parameter manager: The manager to handle the gif display
    /// - Parameter loopCount: The number of loops we want for this gif. -1 means infinite.
    func setGifImage(_ gifImage: UIImage, manager: PTGifManager? = nil, loopCount: Int = -1) {
        _ = applyGIFImage(gifImage,
                          manager: manager ?? PTGifManager.defaultManager,
                          loopCount: loopCount,
                          bindingID: UUID())
    }

    @discardableResult
    private func applyGIFImage(_ gifImage: UIImage,
                               manager manager_new: PTGifManager,
                               loopCount: Int,
                               bindingID: UUID) -> UUID? {
        cancelGifDownload()
        guard resetGIFBinding(notifyStop: true) else { return nil }
        gifBindingID = bindingID
        if let imageData = gifImage.imageData, (gifImage.imageCount ?? 0) < 1 {
            image = UIImage(data: imageData)
            return gifBindingID == bindingID ? bindingID : nil
        }
        
        self.loopCount = loopCount < 0 ? -1 : loopCount
        self.gifImage = gifImage
        animationManager = manager_new
        syncFactor = 0
        displayOrderIndex = 0
        frameDurations = makeFrameDurations(for: gifImage)
        lastFrameTimestamp = 0
        let frameCache = NSCache<AnyObject, AnyObject>()
        frameCache.countLimit = 4
        frameCache.totalCostLimit = 32 * 1024 * 1024
        cache = frameCache
        haveCache = false
        
        if let source = gifImage.imageSource,
           let firstFrameIndex = gifImage.displayOrder?.first,
           let cgImage = boundedGIFFrame(source: source, at: firstFrameIndex) {
            currentImage = UIImage(cgImage: cgImage)
            image = currentImage
            
            if self.loopCount != 0, manager_new.addImageView(self) {
                startDisplay()
                startAnimatingGif()
            }
        }
        guard gifBindingID == bindingID else { return nil }
        return bindingID
    }

    private func boundedGIFFrame(source: CGImageSource, at index: Int) -> CGImage? {
        let options: CFDictionary = [
            kCGImageSourceCreateThumbnailFromImageAlways as String: true,
            kCGImageSourceCreateThumbnailWithTransform as String: true,
            kCGImageSourceThumbnailMaxPixelSize as String: 4_096,
            kCGImageSourceShouldCache as String: false,
            kCGImageSourceShouldCacheImmediately as String: false
        ] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source, index, options)
    }
}

// MARK: - Download gif

public extension UIImageView {
    
    /// Download gif image and sets it.
    /// - Parameters:
    ///     - url: The URL pointing to the gif data
    ///     - manager: The manager to handle the gif display
    ///     - loopCount: The number of loops we want for this gif. -1 means infinite.
    ///     - showLoader: Show UIActivityIndicatorView or not
    /// - Returns: An URL session task. Note: You can cancel the downloading task if it needed.
    @discardableResult
    func setGifFromURL(_ url: URL,
                       manager: PTGifManager? = nil,
                       loopCount: Int = -1,
                       levelOfIntegrity: PTGifLevelOfIntegrity = .default,
                       session: URLSession = URLSession.shared,
                       showLoader: Bool = true,
                       customLoader: UIView? = nil) -> URLSessionDataTask? {
        let manager_new = manager ?? PTGifManager.defaultManager
        guard session.delegate == nil else {
            report(url: url, error: PTGIFDownloadFailure.customSessionDelegateUnsupported)
            return nil
        }
        let usesSharedCache = session === URLSession.shared
        cancelGifDownload()
        guard prepareForGIFDownload() else { return nil }
        let loadToken = UUID()
        let ownerID = UUID()
        gifDownloadToken = loadToken
        gifDownloadOwnerID = ownerID

        if usesSharedCache, let data = manager_new.cachedRemoteData(for: url) {
            guard finishGifDownloadOwnership(loadToken: loadToken,
                                             ownerID: ownerID,
                                             loaderOwner: nil) else {
                return nil
            }
            self.parseDownloadedGif(url: url,
                    data: data,
                    error: nil,
                    manager: manager_new,
                    loopCount: loopCount,
                    levelOfIntegrity: levelOfIntegrity,
                    loadToken: nil,
                    cacheRemoteData: false)
            return nil
        }
        
        let loader: UIView? = showLoader ? createLoader(from: customLoader) : nil
        gifDownloadLoader = loader
        let loaderOwner = PTGIFLoaderOwner(view: loader)

        let delegate = PTBoundedGIFDownloadDelegate(
            maximumBytes: PTLoadImageFunction.maximumImageDataBytes) { [weak self] data, failure in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    guard self.finishGifDownloadOwnership(loadToken: loadToken,
                                                          ownerID: ownerID,
                                                          loaderOwner: loaderOwner) else {
                        return
                    }
                    self.parseDownloadedGif(url: url,
                                            data: data,
                                            error: failure,
                                            manager: manager_new,
                                            loopCount: loopCount,
                                            levelOfIntegrity: levelOfIntegrity,
                                            loadToken: nil,
                                            cacheRemoteData: usesSharedCache)
                }
            }
        gifDownloadDelegate = delegate
        let boundedSession = URLSession(configuration: session.configuration,
                                        delegate: delegate,
                                        delegateQueue: session.delegateQueue)
        gifDownloadSession = boundedSession
        let task = boundedSession.dataTask(with: url)
        gifDownloadTask = task
        task.resume()
        return task
    }
    
    // English: Keep the loader centered through the shared SnapKit layout contract.
    // Español: Mantiene el loader centrado mediante el contrato de layout compartido de SnapKit.
    // 中文：通过共享的 SnapKit 布局契约保持加载器居中。
    private func createLoader(from view: UIView? = nil) -> UIView {
        let loader = view ?? UIActivityIndicatorView()
        addSubview(loader)
        loader.snp.makeConstraints { make in
            make.center.equalToSuperview()
        }
        
        (loader as? UIActivityIndicatorView)?.startAnimating()
        
        return loader
    }
    
    private func parseDownloadedGif(url: URL,
                                    data: Data?,
                                    error: Error?,
                                    manager: PTGifManager,
                                    loopCount: Int,
                                    levelOfIntegrity: PTGifLevelOfIntegrity,
                                    loadToken: UUID?,
                                    cacheRemoteData: Bool) {
        if let loadToken, gifDownloadToken != loadToken { return }
        guard let data = data else {
            report(url: url, error: error)
            return
        }
        guard data.count <= PTLoadImageFunction.maximumImageDataBytes else {
            report(url: url, error: PTImageLoadingError.resourceTooLarge)
            return
        }
        
        do {
            let image = try UIImage(gifData: data, levelOfIntegrity: levelOfIntegrity)
            let bindingID = UUID()
            guard applyGIFImage(image,
                                manager: manager,
                                loopCount: loopCount,
                                bindingID: bindingID) != nil,
                  gifBindingID == bindingID else { return }
            if cacheRemoteData {
                manager.cacheRemoteData(data, for: url)
            }
            gifURLDidFinish?(self)
        } catch {
            report(url: url, error: error)
        }
    }

    @discardableResult
    private func finishGifDownloadOwnership(loadToken: UUID,
                                            ownerID: UUID,
                                            loaderOwner: PTGIFLoaderOwner?) -> Bool {
        guard gifDownloadToken == loadToken,
              gifDownloadOwnerID == ownerID else {
            return false
        }
        loaderOwner?.remove()
        gifDownloadLoader = nil
        gifDownloadOwnerID = nil
        gifDownloadToken = nil
        gifDownloadTask = nil
        gifDownloadSession = nil
        gifDownloadDelegate = nil
        return true
    }
    
    private func report(url: URL, error: Error?) {
        gifURLDidFail?(self,url,error)
    }

    private func prepareForGIFDownload() -> Bool {
        let wasPlaying = isPlaying
        gifPlaybackGeneration &+= 1
        setPlaybackState(false, notify: false)
        displaying = false
        lastFrameTimestamp = 0
        updateCache()

        guard wasPlaying else { return true }
        let expectedGeneration = gifPlaybackGeneration
        gifDidStop?(self)
        return gifPlaybackGeneration == expectedGeneration
    }

    func cancelGifDownload() {
        // The URLSession task itself is returned to the caller, but the view
        // also owns the latest task so reuse can cancel stale work internally.
        gifDownloadTask?.cancel()
        gifDownloadSession?.invalidateAndCancel()
        gifDownloadTask = nil
        gifDownloadSession = nil
        gifDownloadDelegate = nil
        gifDownloadOwnerID = nil
        gifDownloadToken = nil
        gifDownloadLoader?.removeFromSuperview()
        gifDownloadLoader = nil
    }
}

// MARK: - Logic
public extension UIImageView {
    
    /// Start displaying the gif for this UIImageView.
    private func startDisplay() {
        displaying = true
        lastFrameTimestamp = 0
        updateCache()
    }
    
    /// Stop displaying the gif for this UIImageView.
    private func stopDisplay() {
        displaying = false
        lastFrameTimestamp = 0
        updateCache()
    }
    
    /// Start displaying the gif for this UIImageView.
    func startAnimatingGif() {
        let wasPlaying = isPlaying
        let generationBefore = gifPlaybackGeneration
        let bindingBefore = gifBindingID
        guard loopCount != 0 else {
            isPlaying = false
            let expectedGeneration = wasPlaying ? generationBefore &+ 1 : generationBefore
            guard gifPlaybackGeneration == expectedGeneration,
                  gifBindingID == bindingBefore else { return }
            stopDisplay()
            return
        }
        if !wasPlaying {
            isPlaying = true
        }
        let expectedGeneration = wasPlaying ? generationBefore : generationBefore &+ 1
        guard gifPlaybackGeneration == expectedGeneration,
              gifBindingID == bindingBefore,
              isPlaying,
              loopCount != 0 else { return }
        if loopCount != 0 && isDisplayedInScreen(self) {
            startDisplay()
        }
        guard gifPlaybackGeneration == expectedGeneration,
              gifBindingID == bindingBefore,
              isPlaying,
              loopCount != 0 else { return }
        animationManager?.startTimerIfNeeded()
    }
    
    /// Stop displaying the gif for this UIImageView.
    func stopAnimatingGif() {
        let wasPlaying = isPlaying
        let generationBefore = gifPlaybackGeneration
        let bindingBefore = gifBindingID
        isPlaying = false
        let expectedGeneration = wasPlaying ? generationBefore &+ 1 : generationBefore
        guard gifPlaybackGeneration == expectedGeneration,
              gifBindingID == bindingBefore else { return }
        stopDisplay()
    }
    
    /// Check if this imageView is currently playing a gif
    /// - Returns wether the gif is currently playing
    func isAnimatingGif() -> Bool { return isPlaying }
    
    /// Show a specific frame based on a delta from current frame
    /// - Parameter delta: The delsta from current frame we want
    func showFrameForIndexDelta(_ delta: Int) {
        guard let gifImage = gifImage else { return }
        let frameCount = gifImage.framesCount()
        guard frameCount > 0 else { return }
        let currentIndex = ((displayOrderIndex % frameCount) + frameCount) % frameCount
        let normalizedDelta = delta % frameCount
        let nextIndex = ((currentIndex + normalizedDelta) % frameCount + frameCount) % frameCount
        showFrameAtIndex(nextIndex)
    }
    
    /// Show a specific frame
    /// - Parameter index: The index of frame to show
    func showFrameAtIndex(_ index: Int) {
        guard let frameCount = gifImage?.framesCount(),
              frameCount > 0,
              (0..<frameCount).contains(index) else { return }
        displayOrderIndex = index
        updateFrame()
        image = currentImage
    }
    
    /// Update cache for the current imageView.
    func updateCache() {
        guard let animationManager = animationManager else { return }
        
        if animationManager.hasCache(self) && !haveCache {
            prepareCache()
            haveCache = true
        } else if !animationManager.hasCache(self) && haveCache {
            cache?.removeAllObjects()
            haveCache = false
        }
    }
    
    /// Update current image displayed. This method is called by the manager.
    /// The timestamp-based clock keeps frame pacing independent from the
    /// device refresh rate and allows a paused off-screen view to recover.
    @discardableResult
    func updateCurrentImage(timestamp: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Bool {
        guard isPlaying, loopCount != 0 else {
            stopDisplay()
            return false
        }
        guard !isDiscarded(self) else {
            animationManager?.deleteImageView(self)
            return false
        }
        guard isDisplayedInScreen(self) else {
            stopDisplay()
            return false
        }
        if !displaying {
            startDisplay()
        }

        let currentTimestamp = timestamp.isFinite && timestamp > 0
            ? timestamp
            : ProcessInfo.processInfo.systemUptime
        guard let frameCount = gifImage?.framesCount(), frameCount > 0 else {
            stopDisplay()
            return false
        }
        let playbackGeneration = gifPlaybackGeneration
        guard lastFrameTimestamp > 0 else {
            lastFrameTimestamp = currentTimestamp
            return false
        }

        var elapsed = max(0, currentTimestamp - lastFrameTimestamp)
        var advanced = false
        var advanceCount = 0
        let maximumAdvances = max(frameCount * 2, 8)
        while advanceCount < maximumAdvances {
            let duration = currentFrameDuration()
            guard elapsed >= duration else { break }
            elapsed -= duration
            advanceCount += 1
            switch advanceFrame() {
            case .terminal:
                let terminalGeneration = gifPlaybackGeneration
                guard commitFrame(expectedGeneration: terminalGeneration,
                                  bindingID: gifBindingID) else { return false }
                lastFrameTimestamp = currentTimestamp
                guard gifPlaybackGeneration == terminalGeneration else { return false }
                let callbackBinding = gifBindingID
                gifDidStop?(self)
                return gifPlaybackGeneration == terminalGeneration
                    && gifBindingID == callbackBinding
            case .interrupted:
                return false
            case .advanced:
                guard gifPlaybackGeneration == playbackGeneration else { return false }
                advanced = true
            }
        }
        lastFrameTimestamp = currentTimestamp - elapsed
        if advanced {
            guard commitFrame(expectedGeneration: playbackGeneration,
                              bindingID: gifBindingID) else { return false }
        }
        return advanced
    }
    
    /// Force update frame
    private func updateFrame(expectedGeneration: UInt64? = nil) {
        if let expectedGeneration,
           expectedGeneration != gifPlaybackGeneration {
            return
        }
        if haveCache, let image = cache?.object(forKey: displayOrderIndex as AnyObject) as? UIImage {
            currentImage = image
        } else {
            let image = frameAtIndex(index: currentFrameIndex())
            currentImage = image
            if haveCache, let cache {
                let cost = max(1, Int(image.size.width * image.scale) * Int(image.size.height * image.scale) * 4)
                cache.setObject(image, forKey: displayOrderIndex as AnyObject, cost: cost)
                if let frameCount = gifImage?.framesCount(), frameCount > 4 {
                    let staleIndex = (displayOrderIndex + frameCount - 4) % frameCount
                    cache.removeObject(forKey: staleIndex as AnyObject)
                }
            }
        }
    }

    @discardableResult
    private func commitFrame(expectedGeneration: UInt64,
                             bindingID: UUID?) -> Bool {
        guard gifPlaybackGeneration == expectedGeneration,
              gifBindingID == bindingID else { return false }
        updateFrame(expectedGeneration: expectedGeneration)
        guard gifPlaybackGeneration == expectedGeneration,
              gifBindingID == bindingID,
              let currentImage else { return false }
        image = currentImage
        return gifPlaybackGeneration == expectedGeneration && gifBindingID == bindingID
    }

    /// Tears down only this view's playback state. The backing UIImage is
    /// intentionally not cleared because another view may share it.
    @discardableResult
    private func resetGIFBinding(notifyStop: Bool) -> Bool {
        let wasPlaying = isPlaying
        gifPlaybackGeneration &+= 1
        animationManager?.deleteImageView(self)
        setPlaybackState(false, notify: false)
        displaying = false
        lastFrameTimestamp = 0
        cache?.removeAllObjects()
        haveCache = false
        gifImage = nil
        currentImage = nil
        frameDurations = []
        loopCount = 0
        animationManager = nil
        gifBindingID = nil

        guard notifyStop, wasPlaying else { return true }
        let expectedGeneration = gifPlaybackGeneration
        gifDidStop?(self)
        return gifPlaybackGeneration == expectedGeneration
    }
    
    /// Get current frame index
    func currentFrameIndex() -> Int { return displayOrderIndex }
    
    /// Get frame at specific index
    func frameAtIndex(index: Int) -> UIImage {
        guard let gifImage = gifImage,
            let imageSource = gifImage.imageSource,
            let displayOrder = gifImage.displayOrder,
            index >= 0,
            index < displayOrder.count,
            let cgImage = boundedGIFFrame(source: imageSource,
                                          at: displayOrder[index]) else {
                return UIImage()
        }
        
        return UIImage(cgImage: cgImage)
    }
    
    /// Check if the imageView has been discarded and is not in the view hierarchy anymore.
    ///
    /// - Returns : A boolean for weather the imageView was discarded
    func isDiscarded(_ imageView: UIView?) -> Bool {
        return imageView?.superview == nil
    }
    
    /// Check if the imageView is displayed.
    ///
    /// - Returns : A boolean for weather the imageView is displayed
    func isDisplayedInScreen(_ imageView: UIView?) -> Bool {
        guard !isHidden,
              let imageView = imageView,
              !imageView.isHidden,
              let imageWindow = imageView.window else {
            return false
        }

        // English: Keep every rectangle in the image view's own window coordinate space.
        // Español: Mantiene todos los rectángulos en el sistema de coordenadas de la ventana de la imagen.
        // 中文：所有矩形都使用图片所在 Window 的局部坐标，避免误用主屏幕坐标。
        let imageRect = imageView.convert(imageView.bounds, to: imageWindow)
        var visibleRect = imageRect.intersection(imageWindow.bounds)
        var ancestor = imageView.superview
        while let view = ancestor {
            if view.isHidden { return false }
            if view.clipsToBounds {
                visibleRect = visibleRect.intersection(view.convert(view.bounds, to: imageWindow))
            }
            ancestor = view.superview
        }

        guard !visibleRect.isEmpty, !visibleRect.isNull else { return false }
        let region = PTAdaptiveVisibleRegionResolver.region(for: imageWindow)
        let panes = region.availablePanes.isEmpty ? [region.visibleRect] : region.availablePanes
        return panes.contains { $0.intersects(visibleRect) }
    }
    
    func clear() {
        cancelGifDownload()
        guard resetGIFBinding(notifyStop: true) else { return }
        image = nil
    }
    
    private func currentFrameDuration() -> TimeInterval {
        guard frameDurations.indices.contains(displayOrderIndex) else {
            return 1.0 / 60.0
        }
        return max(0.01, frameDurations[displayOrderIndex])
    }

    @discardableResult
    private func advanceFrame() -> PTUIImageViewGIFAdvanceResult {
        guard let frameCount = gifImage?.framesCount(), frameCount > 0 else {
            loopCount = 0
            setPlaybackState(false, notify: false)
            stopDisplay()
            return .terminal
        }
        let nextIndex = displayOrderIndex + 1
        guard nextIndex >= frameCount else {
            displayOrderIndex = nextIndex
            return .advanced
        }

        if loopCount == -1 {
            displayOrderIndex = 0
            let callbackGeneration = gifPlaybackGeneration
            gifDidLoop?(self)
            return gifPlaybackGeneration == callbackGeneration ? .advanced : .interrupted
        }
        if loopCount > 1 {
            loopCount -= 1
            displayOrderIndex = 0
            let callbackGeneration = gifPlaybackGeneration
            gifDidLoop?(self)
            return gifPlaybackGeneration == callbackGeneration ? .advanced : .interrupted
        }

        loopCount = 0
        setPlaybackState(false, notify: false)
        stopDisplay()
        return .terminal
    }

    private func makeFrameDurations(for gifImage: UIImage) -> [TimeInterval] {
        guard let imageSource = gifImage.imageSource,
              let displayOrder = gifImage.displayOrder else { return [] }
        return displayOrder.map { index in
            guard let properties = CGImageSourceCopyPropertiesAtIndex(imageSource, index, nil) as NSDictionary?,
                  let gifInfo = properties[kCGImagePropertyGIFDictionary] as? NSDictionary else {
                return 0.1
            }
            let unclamped = (gifInfo[kCGImagePropertyGIFUnclampedDelayTime] as? NSNumber)?.doubleValue
            let clamped = (gifInfo[kCGImagePropertyGIFDelayTime] as? NSNumber)?.doubleValue
            let duration = unclamped ?? clamped ?? 0.1
            guard duration.isFinite, duration > 0 else { return 0.1 }
            return duration < 0.011 ? 0.1 : duration
        }
    }
    
    /// Warm only a small rolling window. Decoding every GIF frame here creates
    /// a second full animation-sized memory spike on the first display tick.
    private func prepareCache() {
        guard let cache = self.cache else { return }
        cache.removeAllObjects()
        
        guard let gif = self.gifImage,
            let displayOrder = gif.displayOrder,
            let imageSource = gif.imageSource else { return }
        
        let frameCount = displayOrder.count
        guard frameCount > 0 else { return }
        let warmCount = min(4, frameCount)
        let startIndex = displayOrderIndex % frameCount
        for offset in 0..<warmCount {
            let index = (startIndex + offset) % frameCount
            let order = displayOrder[index]
            guard let cgImage = boundedGIFFrame(source: imageSource, at: order) else { continue }
            let image = UIImage(cgImage: cgImage)
            let cost = max(1, cgImage.width * cgImage.height * 4)
            cache.setObject(image, forKey: index as AnyObject, cost: cost)
        }
    }
}

// MARK: - Dynamic properties
public extension UIImageView {
    // 优化：彻底移除了极度危险的 malloc(4)，改用 Swift 标准的安全指针绑定方式
    @MainActor
    private struct AssociatedKeys {
        static var webImageRequestID: UInt8 = 0
        static var gifDidStart: UInt8 = 0
        static var gifDidLoop: UInt8 = 0
        static var gifDidStop: UInt8 = 0
        static var gifURLDidFinish: UInt8 = 0
        static var gifURLDidFail: UInt8 = 0
        static var gifImage: UInt8 = 0
        static var cache: UInt8 = 0
        static var currentImage: UInt8 = 0
        static var displayOrderIndex: UInt8 = 0
        static var syncFactor: UInt8 = 0
        static var haveCache: UInt8 = 0
        static var loopCount: UInt8 = 0
        static var displaying: UInt8 = 0
        static var isPlaying: UInt8 = 0
        static var animationManager: UInt8 = 0
        static var gifDownloadToken: UInt8 = 0
        static var gifDownloadOwnerID: UInt8 = 0
        static var gifDownloadTask: UInt8 = 0
        static var gifDownloadLoader: UInt8 = 0
        static var gifDownloadSession: UInt8 = 0
        static var gifDownloadDelegate: UInt8 = 0
        static var frameDurations: UInt8 = 0
        static var lastFrameTimestamp: UInt8 = 0
        static var gifPlaybackGeneration: UInt8 = 0
        static var gifBindingID: UInt8 = 0
    }
    
    var gifImage: UIImage? {
        get { objc_getAssociatedObject(self, &AssociatedKeys.gifImage) as? UIImage }
        set { objc_setAssociatedObject(self, &AssociatedKeys.gifImage, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }
    
    var currentImage: UIImage? {
        get { objc_getAssociatedObject(self, &AssociatedKeys.currentImage) as? UIImage }
        set { objc_setAssociatedObject(self, &AssociatedKeys.currentImage, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }
    
    private var displayOrderIndex: Int {
        get { (objc_getAssociatedObject(self, &AssociatedKeys.displayOrderIndex) as? Int) ?? 0 }
        set { objc_setAssociatedObject(self, &AssociatedKeys.displayOrderIndex, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }
    
    private var syncFactor: Int {
        get { (objc_getAssociatedObject(self, &AssociatedKeys.syncFactor) as? Int) ?? 0 }
        set { objc_setAssociatedObject(self, &AssociatedKeys.syncFactor, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }

    private var frameDurations: [TimeInterval] {
        get { (objc_getAssociatedObject(self, &AssociatedKeys.frameDurations) as? [TimeInterval]) ?? [] }
        set { objc_setAssociatedObject(self, &AssociatedKeys.frameDurations, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }

    private var lastFrameTimestamp: TimeInterval {
        get { (objc_getAssociatedObject(self, &AssociatedKeys.lastFrameTimestamp) as? NSNumber)?.doubleValue ?? 0 }
        set { objc_setAssociatedObject(self, &AssociatedKeys.lastFrameTimestamp, NSNumber(value: newValue), .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }

    private var gifPlaybackGeneration: UInt64 {
        get { (objc_getAssociatedObject(self, &AssociatedKeys.gifPlaybackGeneration) as? NSNumber)?.uint64Value ?? 0 }
        set { objc_setAssociatedObject(self, &AssociatedKeys.gifPlaybackGeneration, NSNumber(value: newValue), .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }

    private var gifBindingID: UUID? {
        get { objc_getAssociatedObject(self, &AssociatedKeys.gifBindingID) as? UUID }
        set { objc_setAssociatedObject(self, &AssociatedKeys.gifBindingID, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }
    
    var loopCount: Int {
        get { (objc_getAssociatedObject(self, &AssociatedKeys.loopCount) as? Int) ?? 0 }
        set { objc_setAssociatedObject(self, &AssociatedKeys.loopCount, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }

    var animationManager: PTGifManager? {
        get { objc_getAssociatedObject(self, &AssociatedKeys.animationManager) as? PTGifManager }
        set { objc_setAssociatedObject(self, &AssociatedKeys.animationManager, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }

    private var haveCache: Bool {
        get { (objc_getAssociatedObject(self, &AssociatedKeys.haveCache) as? Bool) ?? false }
        set { objc_setAssociatedObject(self, &AssociatedKeys.haveCache, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }
    
    var displaying: Bool {
        get { (objc_getAssociatedObject(self, &AssociatedKeys.displaying) as? Bool) ?? false }
        set { objc_setAssociatedObject(self, &AssociatedKeys.displaying, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }
    
    var gifDidStart: PTGIFImageTask? {
        get { objc_getAssociatedObject(self, &AssociatedKeys.gifDidStart) as? PTGIFImageTask }
        set { objc_setAssociatedObject(self, &AssociatedKeys.gifDidStart, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }
    
    var gifDidLoop: PTGIFImageTask? {
        get { objc_getAssociatedObject(self, &AssociatedKeys.gifDidLoop) as? PTGIFImageTask }
        set { objc_setAssociatedObject(self, &AssociatedKeys.gifDidLoop, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }
    
    var gifDidStop: PTGIFImageTask? {
        get { objc_getAssociatedObject(self, &AssociatedKeys.gifDidStop) as? PTGIFImageTask }
        set { objc_setAssociatedObject(self, &AssociatedKeys.gifDidStop, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }
    
    var gifURLDidFinish: PTGIFImageTask? {
        get { objc_getAssociatedObject(self, &AssociatedKeys.gifURLDidFinish) as? PTGIFImageTask }
        set { objc_setAssociatedObject(self, &AssociatedKeys.gifURLDidFinish, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }
    
    var gifURLDidFail: PTGIFImageFailTask? {
        get { objc_getAssociatedObject(self, &AssociatedKeys.gifURLDidFail) as? PTGIFImageFailTask }
        set { objc_setAssociatedObject(self, &AssociatedKeys.gifURLDidFail, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }
    
    private var isPlaying: Bool {
        get { (objc_getAssociatedObject(self, &AssociatedKeys.isPlaying) as? Bool) ?? false }
        set { setPlaybackState(newValue) }
    }

    private func setPlaybackState(_ newValue: Bool, notify: Bool = true) {
        let oldValue = (objc_getAssociatedObject(self, &AssociatedKeys.isPlaying) as? Bool) ?? false
        guard oldValue != newValue else { return }
        objc_setAssociatedObject(self,
                                 &AssociatedKeys.isPlaying,
                                 newValue,
                                 .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        gifPlaybackGeneration &+= 1
        guard notify else { return }
        if newValue {
            gifDidStart?(self)
        } else {
            gifDidStop?(self)
        }
    }
    
    private var cache: NSCache<AnyObject, AnyObject>? {
        get { objc_getAssociatedObject(self, &AssociatedKeys.cache) as? NSCache }
        set { objc_setAssociatedObject(self, &AssociatedKeys.cache, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }

    private var gifDownloadToken: UUID? {
        get { objc_getAssociatedObject(self, &AssociatedKeys.gifDownloadToken) as? UUID }
        set { objc_setAssociatedObject(self, &AssociatedKeys.gifDownloadToken, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }

    private var gifDownloadOwnerID: UUID? {
        get { objc_getAssociatedObject(self, &AssociatedKeys.gifDownloadOwnerID) as? UUID }
        set { objc_setAssociatedObject(self, &AssociatedKeys.gifDownloadOwnerID, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }

    private var gifDownloadTask: URLSessionDataTask? {
        get { objc_getAssociatedObject(self, &AssociatedKeys.gifDownloadTask) as? URLSessionDataTask }
        set { objc_setAssociatedObject(self, &AssociatedKeys.gifDownloadTask, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }

    private var gifDownloadLoader: UIView? {
        get { objc_getAssociatedObject(self, &AssociatedKeys.gifDownloadLoader) as? UIView }
        set { objc_setAssociatedObject(self, &AssociatedKeys.gifDownloadLoader, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }

    private var gifDownloadSession: URLSession? {
        get { objc_getAssociatedObject(self, &AssociatedKeys.gifDownloadSession) as? URLSession }
        set { objc_setAssociatedObject(self, &AssociatedKeys.gifDownloadSession, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }

    private var gifDownloadDelegate: PTBoundedGIFDownloadDelegate? {
        get { objc_getAssociatedObject(self, &AssociatedKeys.gifDownloadDelegate) as? PTBoundedGIFDownloadDelegate }
        set { objc_setAssociatedObject(self, &AssociatedKeys.gifDownloadDelegate, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }
}

#endif
