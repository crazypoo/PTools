//
//  NSImageView+PTEX.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 2024/1/3.
//  Copyright © 2024 crazypoo. All rights reserved.
//

#if os(macOS)

import ImageIO
import AppKit
import SnapKit

@MainActor
private final class PTGIFLoaderOwner {
    weak var view: NSView?

    init(view: NSView?) {
        self.view = view
    }

    func remove() {
        view?.removeFromSuperview()
        view = nil
    }
}

public typealias PTGIFImageTask = (NSImageView) -> Void
public typealias PTGIFImageFailTask = (NSImageView,URL,Error?) -> Void

private enum PTNSImageViewGIFAdvanceResult {
    case advanced
    case terminal
    case interrupted
}

public extension NSImageView {
    /// Set an image and a manager to an existing NSImageView. If the image is not an GIF image, set it in normal way and remove self form SwiftyGifManager
    ///
    /// WARNING : this overwrite any previous gif.
    /// - Parameter gifImage: The NSImage containing the gif backing data
    /// - Parameter manager: The manager to handle the gif display
    /// - Parameter loopCount: The number of loops we want for this gif. -1 means infinite.
    func setImage(_ image: NSImage, manager: PTGifManager = .defaultManager, loopCount: Int = -1) {
        if let _ = image.imageData {
            setGifImage(image, manager: manager, loopCount: loopCount)
        } else {
            cancelGifDownload()
            guard resetGIFBinding(notifyStop: true) else { return }
            self.image = image
        }
    }
}

public extension NSImageView {
    
    // MARK: - Inits
    
    /// Convenience initializer. Creates a gif holder (defaulted to infinite loop).
    ///
    /// - Parameter gifImage: The NSImage containing the gif backing data
    /// - Parameter manager: The manager to handle the gif display
    convenience init(gifImage: NSImage, manager: PTGifManager = .defaultManager, loopCount: Int = -1) {
        self.init()
        setGifImage(gifImage,manager: manager, loopCount: loopCount)
    }
    
    /// Convenience initializer. Creates a gif holder (defaulted to infinite loop).
    ///
    /// - Parameter gifImage: The NSImage containing the gif backing data
    /// - Parameter manager: The manager to handle the gif display
    convenience init(gifURL: URL, manager: PTGifManager = .defaultManager, loopCount: Int = -1) {
        self.init()
        setGifFromURL(gifURL, manager: manager, loopCount: loopCount)
    }
    
    /// Set a gif image and a manager to an existing NSImageView.
    ///
    /// WARNING : this overwrite any previous gif.
    /// - Parameter gifImage: The NSImage containing the gif backing data
    /// - Parameter manager: The manager to handle the gif display
    /// - Parameter loopCount: The number of loops we want for this gif. -1 means infinite.
    func setGifImage(_ gifImage: NSImage, manager: PTGifManager = .defaultManager, loopCount: Int = -1) {
        _ = applyGIFImage(gifImage,
                          manager: manager,
                          loopCount: loopCount,
                          bindingID: UUID())
    }

    @discardableResult
    private func applyGIFImage(_ gifImage: NSImage,
                               manager: PTGifManager,
                               loopCount: Int,
                               bindingID: UUID) -> UUID? {
        cancelGifDownload()
        guard resetGIFBinding(notifyStop: true) else { return nil }
        gifBindingID = bindingID
        if let imageData = gifImage.imageData, (gifImage.imageCount ?? 0) < 1 {
            image = NSImage(data: imageData)
            return gifBindingID == bindingID ? bindingID : nil
        }
        
        self.loopCount = loopCount < 0 ? -1 : loopCount
        self.gifImage = gifImage
        animationManager = manager
        syncFactor = 0
        displayOrderIndex = 0
        frameDurations = makeFrameDurations(for: gifImage)
        lastFrameTimestamp = 0
        let frameCache = NSCache<AnyObject, AnyObject>()
        frameCache.countLimit = 4
        cache = frameCache
        haveCache = false
        
        if let source = gifImage.imageSource,
           let firstFrameIndex = gifImage.displayOrder?.first,
           let cgImage = boundedGIFFrame(source: source, at: firstFrameIndex) {
            currentImage = NSImage(cgImage: cgImage, size: .zero)
            image = currentImage
            
            if self.loopCount != 0, manager.addImageView(self) {
                startDisplay()
                startAnimatingGif()
            }
        }
        guard gifBindingID == bindingID else { return nil }
        return bindingID
    }

    /// Tears down only this view's playback state. Shared NSImage backing data
    /// is never cleared here.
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

public extension NSImageView {
    
    /// Download gif image and sets it.
    ///
    /// - Parameters:
    ///     - url: The URL pointing to the gif data
    ///     - manager: The manager to handle the gif display
    ///     - loopCount: The number of loops we want for this gif. -1 means infinite.
    ///     - showLoader: Show UIActivityIndicatorView or not
    /// - Returns: An URL session task. Note: You can cancel the downloading task if it needed.
    @discardableResult
    func setGifFromURL(_ url: URL,
                       manager: PTGifManager = .defaultManager,
                       loopCount: Int = -1,
                       levelOfIntegrity: PTGifLevelOfIntegrity = .default,
                       session: URLSession = URLSession.shared,
                       showLoader: Bool = true,
                       customLoader: NSView? = nil) -> URLSessionDataTask? {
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
        
        if usesSharedCache, let data = manager.cachedRemoteData(for: url) {
            guard finishGifDownloadOwnership(loadToken: loadToken,
                                             ownerID: ownerID,
                                             loaderOwner: nil) else {
                return nil
            }
            self.parseDownloadedGif(url: url,
                    data: data,
                    error: nil,
                    manager: manager,
                    loopCount: loopCount,
                    levelOfIntegrity: levelOfIntegrity,
                    loadToken: nil,
                    cacheRemoteData: false)
            return nil
        }
        
        let loader: NSView? = showLoader ? createLoader(from: customLoader) : nil
        gifDownloadLoader = loader
        let loaderOwner = PTGIFLoaderOwner(view: loader)

        let delegate = PTBoundedGIFDownloadDelegate(
            maximumBytes: PTLoadImageFunction.maximumImageDataBytes) { [weak self] data, failure in
                PTGCDManager.shared.runOnMain {
                    guard let self else { return }
                    guard self.finishGifDownloadOwnership(loadToken: loadToken,
                                                          ownerID: ownerID,
                                                          loaderOwner: loaderOwner) else {
                        return
                    }
                    self.parseDownloadedGif(url: url,
                                            data: data,
                                            error: failure,
                                            manager: manager,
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
    
    private func createLoader(from view: NSView? = nil) -> NSView {
        let loader = view ?? {
            let indicator = NSProgressIndicator()
            indicator.style = .spinning
            return indicator
        }()
        
        addSubview(loader)
        loader.snp.makeConstraints { make in
            make.center.equalToSuperview()
        }
        
        (loader as? NSProgressIndicator)?.startAnimation(nil)
        
        return loader
    }
    
    private func parseDownloadedGif(url: URL,
                                    data: Data?,
                                    error: Error?,
                                    manager: PTGifManager,
                                    loopCount: Int,
                                    levelOfIntegrity: PTGifLevelOfIntegrity,
                                    loadToken: UUID? = nil,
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
            let image = try NSImage(gifData: data, levelOfIntegrity: levelOfIntegrity)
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
        gifDownloadTask?.cancel()
        gifDownloadSession?.invalidateAndCancel()
        gifDownloadTask = nil
        gifDownloadSession = nil
        gifDownloadDelegate = nil
        gifDownloadOwnerID = nil
        gifDownloadLoader?.removeFromSuperview()
        gifDownloadLoader = nil
        gifDownloadToken = nil
    }
}

// MARK: - Logic

public extension NSImageView {
    
    /// Start displaying the gif for this NSImageView.
    private func startDisplay() {
        displaying = true
        lastFrameTimestamp = 0
        updateCache()
    }
    
    /// Stop displaying the gif for this NSImageView.
    private func stopDisplay() {
        displaying = false
        lastFrameTimestamp = 0
        updateCache()
    }
    
    /// Start displaying the gif for this NSImageView.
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
    
    /// Stop displaying the gif for this NSImageView.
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
    ///
    /// - Returns wether the gif is currently playing
    func isAnimatingGif() -> Bool{
        return isPlaying
    }
    
    /// Show a specific frame based on a delta from current frame
    ///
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
    ///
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
        if haveCache, let image = cache?.object(forKey: displayOrderIndex as AnyObject) as? NSImage {
            currentImage = image
        } else {
            let image = frameAtIndex(index: currentFrameIndex())
            currentImage = image
            if haveCache, let cache {
                cache.setObject(image, forKey: displayOrderIndex as AnyObject)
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
    
    /// Get current frame index
    func currentFrameIndex() -> Int{
        return displayOrderIndex
    }
    
    /// Get frame at specific index
    func frameAtIndex(index: Int) -> NSImage {
        guard let gifImage = gifImage,
            let imageSource = gifImage.imageSource,
            let displayOrder = gifImage.displayOrder,
            index >= 0,
            index < displayOrder.count,
            let cgImage = boundedGIFFrame(source: imageSource,
                                          at: displayOrder[index]) else {
                return NSImage()
        }
        
        return NSImage(cgImage: cgImage, size: .zero)
    }
    
    /// Check if the imageView has been discarded and is not in the view hierarchy anymore.
    ///
    /// - Returns : A boolean for weather the imageView was discarded
    func isDiscarded(_ imageView: NSView?) -> Bool {
        return imageView?.superview == nil
    }
    
    /// Check if the imageView is displayed.
    ///
    /// - Returns : A boolean for weather the imageView is displayed
    func isDisplayedInScreen(_ imageView: NSView?) -> Bool {
        guard !isHidden, window != nil, let imageView = imageView else  {
            return false
        }

        for screen in NSScreen.screens {
          let screenRect = screen.visibleFrame
          let viewRect = imageView.convert(bounds, to: nil)
          let intersectionRect = viewRect.intersection(screenRect)

          if !intersectionRect.isEmpty && !intersectionRect.isNull {
            // The image view is visible on a screen
            return true
          }
        }

        return false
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
    private func advanceFrame() -> PTNSImageViewGIFAdvanceResult {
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

    private func makeFrameDurations(for gifImage: NSImage) -> [TimeInterval] {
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
    
    /// Warm only a small rolling window instead of decoding the whole GIF.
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
            cache.setObject(NSImage(cgImage: cgImage, size: .zero), forKey: index as AnyObject)
        }
    }
}

// MARK: - Dynamic properties
public extension NSImageView {
    
    private struct AssociatedKeys {
        static var NSImageViewGIFDidStartKey = malloc(4)
        static var NSImageViewGIFDidLoopKey = malloc(4)
        static var NSImageViewGIFDidStopKey = malloc(4)
        static var NSImageViewGIFURLDidFinishKey = malloc(4)
        static var NSImageViewGIFURLDidFailKey = malloc(4)
        static var NSImageViewGIFImageKey = malloc(4)
        static var NSImageViewGIFCacheKey = malloc(4)
        static var NSImageViewGIFCurrentImageKey = malloc(4)
        static var NSImageViewGIFDisplayOrderIndexKey = malloc(4)
        static var NSImageViewGIFSyncFactorKey = malloc(4)
        static var NSImageViewGIFHaveCacheKey = malloc(4)
        static var NSImageViewGIFLoopCountKey = malloc(4)
        static var NSImageViewGIFDisplayingKey = malloc(4)
        static var NSImageViewGIFIsPlayingKey = malloc(4)
        static var NSImageViewGIFAnimationManagerKey = malloc(4)
        static var NSImageViewGIFFrameDurationsKey = malloc(4)
        static var NSImageViewGIFLastFrameTimestampKey = malloc(4)
        static var NSImageViewGIFDownloadTokenKey = malloc(4)
        static var NSImageViewGIFDownloadOwnerIDKey = malloc(4)
        static var NSImageViewGIFDownloadTaskKey = malloc(4)
        static var NSImageViewGIFDownloadLoaderKey = malloc(4)
        static var NSImageViewGIFDownloadSessionKey = malloc(4)
        static var NSImageViewGIFDownloadDelegateKey = malloc(4)
        static var NSImageViewGIFPlaybackGenerationKey = malloc(4)
        static var NSImageViewGIFBindingIDKey = malloc(4)
    }

    var gifImage: NSImage? {
        get { return possiblyNil(AssociatedKeys.NSImageViewGIFImageKey) }
        set { objc_setAssociatedObject(self, AssociatedKeys.NSImageViewGIFImageKey!, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }
    
    var currentImage: NSImage? {
        get { return possiblyNil(AssociatedKeys.NSImageViewGIFCurrentImageKey) }
        set { objc_setAssociatedObject(self, AssociatedKeys.NSImageViewGIFCurrentImageKey!, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }
    
    private var displayOrderIndex: Int {
        get { return value(AssociatedKeys.NSImageViewGIFDisplayOrderIndexKey, 0) }
        set { objc_setAssociatedObject(self, AssociatedKeys.NSImageViewGIFDisplayOrderIndexKey!, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }
    
    private var syncFactor: Int {
        get { return value(AssociatedKeys.NSImageViewGIFSyncFactorKey, 0) }
        set { objc_setAssociatedObject(self, AssociatedKeys.NSImageViewGIFSyncFactorKey!, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }

    private var frameDurations: [TimeInterval] {
        get { return (objc_getAssociatedObject(self, AssociatedKeys.NSImageViewGIFFrameDurationsKey!) as? [TimeInterval]) ?? [] }
        set { objc_setAssociatedObject(self, AssociatedKeys.NSImageViewGIFFrameDurationsKey!, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }

    private var lastFrameTimestamp: TimeInterval {
        get { return (objc_getAssociatedObject(self, AssociatedKeys.NSImageViewGIFLastFrameTimestampKey!) as? NSNumber)?.doubleValue ?? 0 }
        set { objc_setAssociatedObject(self, AssociatedKeys.NSImageViewGIFLastFrameTimestampKey!, NSNumber(value: newValue), .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }

    private var gifPlaybackGeneration: UInt64 {
        get { return (objc_getAssociatedObject(self, AssociatedKeys.NSImageViewGIFPlaybackGenerationKey!) as? NSNumber)?.uint64Value ?? 0 }
        set { objc_setAssociatedObject(self, AssociatedKeys.NSImageViewGIFPlaybackGenerationKey!, NSNumber(value: newValue), .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }

    private var gifBindingID: UUID? {
        get { return objc_getAssociatedObject(self, AssociatedKeys.NSImageViewGIFBindingIDKey!) as? UUID }
        set { objc_setAssociatedObject(self, AssociatedKeys.NSImageViewGIFBindingIDKey!, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }
    
    var loopCount: Int {
        get { return value(AssociatedKeys.NSImageViewGIFLoopCountKey, 0) }
        set { objc_setAssociatedObject(self, AssociatedKeys.NSImageViewGIFLoopCountKey!, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }
    
    var animationManager: PTGifManager? {
        get { return (objc_getAssociatedObject(self, AssociatedKeys.NSImageViewGIFAnimationManagerKey!) as? PTGifManager) }
        set { objc_setAssociatedObject(self, AssociatedKeys.NSImageViewGIFAnimationManagerKey!, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }
        
    private var haveCache: Bool {
        get { return value(AssociatedKeys.NSImageViewGIFHaveCacheKey, false) }
        set { objc_setAssociatedObject(self, AssociatedKeys.NSImageViewGIFHaveCacheKey!, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }
    
    var displaying: Bool {
        get { return value(AssociatedKeys.NSImageViewGIFDisplayingKey, false) }
        set { objc_setAssociatedObject(self, AssociatedKeys.NSImageViewGIFDisplayingKey!, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }
    
    var gifDidStart:PTGIFImageTask? {
        get { return (objc_getAssociatedObject(self, AssociatedKeys.NSImageViewGIFDidStartKey!) as? PTGIFImageTask) }
        set { objc_setAssociatedObject(self, AssociatedKeys.NSImageViewGIFDidStartKey!, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)}
    }
    
    var gifDidLoop:PTGIFImageTask? {
        get { return (objc_getAssociatedObject(self, AssociatedKeys.NSImageViewGIFDidLoopKey!) as? PTGIFImageTask) }
        set { objc_setAssociatedObject(self, AssociatedKeys.NSImageViewGIFDidLoopKey!, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)}
    }
    
    var gifDidStop:PTGIFImageTask? {
        get { return (objc_getAssociatedObject(self, AssociatedKeys.NSImageViewGIFDidStopKey!) as? PTGIFImageTask) }
        set { objc_setAssociatedObject(self, AssociatedKeys.NSImageViewGIFDidStopKey!, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)}
    }
    
    var gifURLDidFinish:PTGIFImageTask? {
        get { return (objc_getAssociatedObject(self, AssociatedKeys.NSImageViewGIFURLDidFinishKey!) as? PTGIFImageTask) }
        set { objc_setAssociatedObject(self, AssociatedKeys.NSImageViewGIFURLDidFinishKey!, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)}
    }
    
    var gifURLDidFail:PTGIFImageFailTask? {
        get { return (objc_getAssociatedObject(self, AssociatedKeys.NSImageViewGIFURLDidFailKey!) as? PTGIFImageFailTask) }
        set { objc_setAssociatedObject(self, AssociatedKeys.NSImageViewGIFURLDidFailKey!, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)}
    }

    private var isPlaying: Bool {
        get {
            return value(AssociatedKeys.NSImageViewGIFIsPlayingKey, false)
        }
        set { setPlaybackState(newValue) }
    }

    private func setPlaybackState(_ newValue: Bool, notify: Bool = true) {
        let oldValue = value(AssociatedKeys.NSImageViewGIFIsPlayingKey, false)
        guard oldValue != newValue else { return }
        objc_setAssociatedObject(self,
                                 AssociatedKeys.NSImageViewGIFIsPlayingKey!,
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
        get { return (objc_getAssociatedObject(self, AssociatedKeys.NSImageViewGIFCacheKey!) as? NSCache) }
        set { objc_setAssociatedObject(self, AssociatedKeys.NSImageViewGIFCacheKey!, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }

    private var gifDownloadToken: UUID? {
        get { return objc_getAssociatedObject(self, AssociatedKeys.NSImageViewGIFDownloadTokenKey!) as? UUID }
        set { objc_setAssociatedObject(self, AssociatedKeys.NSImageViewGIFDownloadTokenKey!, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }

    private var gifDownloadOwnerID: UUID? {
        get { return objc_getAssociatedObject(self, AssociatedKeys.NSImageViewGIFDownloadOwnerIDKey!) as? UUID }
        set { objc_setAssociatedObject(self, AssociatedKeys.NSImageViewGIFDownloadOwnerIDKey!, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }

    private var gifDownloadTask: URLSessionDataTask? {
        get { return objc_getAssociatedObject(self, AssociatedKeys.NSImageViewGIFDownloadTaskKey!) as? URLSessionDataTask }
        set { objc_setAssociatedObject(self, AssociatedKeys.NSImageViewGIFDownloadTaskKey!, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }

    private var gifDownloadLoader: NSView? {
        get { return objc_getAssociatedObject(self, AssociatedKeys.NSImageViewGIFDownloadLoaderKey!) as? NSView }
        set { objc_setAssociatedObject(self, AssociatedKeys.NSImageViewGIFDownloadLoaderKey!, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }

    private var gifDownloadSession: URLSession? {
        get { return objc_getAssociatedObject(self, AssociatedKeys.NSImageViewGIFDownloadSessionKey!) as? URLSession }
        set { objc_setAssociatedObject(self, AssociatedKeys.NSImageViewGIFDownloadSessionKey!, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }

    private var gifDownloadDelegate: PTBoundedGIFDownloadDelegate? {
        get { return objc_getAssociatedObject(self, AssociatedKeys.NSImageViewGIFDownloadDelegateKey!) as? PTBoundedGIFDownloadDelegate }
        set { objc_setAssociatedObject(self, AssociatedKeys.NSImageViewGIFDownloadDelegateKey!, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }
    
    private func value<T>(_ key:UnsafeMutableRawPointer?, _ defaultValue:T) -> T {
        return (objc_getAssociatedObject(self, key!) as? T) ?? defaultValue
    }
    
    private func possiblyNil<T>(_ key:UnsafeMutableRawPointer?) -> T? {
        let result = objc_getAssociatedObject(self, key!)
        
        if result == nil {
            return nil
        }
        
        return (result as? T)
    }
}
#endif
