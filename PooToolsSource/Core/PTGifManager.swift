//
//  PTGifManager.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 2024/1/2.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import ImageIO

#if os(macOS)
import AppKit
import CoreVideo
#else
import UIKit
#endif

#if os(macOS)
public typealias PlatformImageView = NSImageView
#else
public typealias PlatformImageView = UIImageView
#endif

private final class PTGifWeakImageViewBox {
    weak var value: PlatformImageView?

    init(_ value: PlatformImageView) {
        self.value = value
    }
}

@MainActor
private final class PTGifRemoteDataCache {
    private let maximumBytes: Int
    private let maximumEntries: Int
    private var values: [URL: Data] = [:]
    private var order: [URL] = []
    private var totalBytes = 0

    init(maximumBytes: Int, maximumEntries: Int) {
        self.maximumBytes = max(1, maximumBytes)
        self.maximumEntries = max(1, maximumEntries)
    }

    func value(for url: URL) -> Data? {
        guard let data = values[url] else { return nil }
        touch(url)
        return data
    }

    func insert(_ data: Data, for url: URL) {
        removeValue(for: url)
        guard data.count <= maximumBytes else { return }
        values[url] = data
        order.append(url)
        totalBytes += data.count
        trimToBudget()
    }

    func removeAll() {
        values.removeAll(keepingCapacity: false)
        order.removeAll(keepingCapacity: false)
        totalBytes = 0
    }

    func snapshot() -> [URL: Data] {
        values
    }

    func replace(with newValues: [URL: Data]) {
        removeAll()
        for (url, data) in newValues {
            insert(data, for: url)
        }
    }

    private func touch(_ url: URL) {
        if let index = order.firstIndex(of: url) {
            order.remove(at: index)
        }
        order.append(url)
    }

    private func removeValue(for url: URL) {
        if let data = values.removeValue(forKey: url) {
            totalBytes -= data.count
        }
        if let index = order.firstIndex(of: url) {
            order.remove(at: index)
        }
    }

    private func trimToBudget() {
        while totalBytes > maximumBytes || values.count > maximumEntries {
            guard let oldest = order.first else { break }
            order.removeFirst()
            if let data = values.removeValue(forKey: oldest) {
                totalBytes -= data.count
            }
        }
    }
}

public typealias PTGifLevelOfIntegrity = Float

#if !os(macOS)
@MainActor
private final class PTGifDisplayLinkProxy: NSObject {
    weak var manager: PTGifManager?
    private let generation: UInt64

    init(manager: PTGifManager, generation: UInt64) {
        self.manager = manager
        self.generation = generation
        super.init()
    }

    @objc func tick(_ displayLink: CADisplayLink) {
        guard let manager, manager.isTimerGenerationCurrent(generation) else { return }
        manager.updateImageView(timestamp: displayLink.timestamp)
    }
}
#else
private final class PTGifDisplayLinkContext: @unchecked Sendable {
    weak var manager: PTGifManager?
    let generation: UInt64
    private let lock = NSLock()
    private var updatePending = false

    init(manager: PTGifManager, generation: UInt64) {
        self.manager = manager
        self.generation = generation
    }

    func enqueueUpdate(timestamp: TimeInterval) {
        lock.lock()
        guard !updatePending else {
            lock.unlock()
            return
        }
        updatePending = true
        lock.unlock()

        Task { @MainActor [weak self] in
            guard let self else { return }
            self.lock.lock()
            self.updatePending = false
            self.lock.unlock()
            guard let manager = self.manager,
                  manager.isTimerGenerationCurrent(self.generation) else { return }
            manager.updateImageView(timestamp: timestamp)
        }
    }
}
#endif

public extension PTGifLevelOfIntegrity {
#if os(macOS)
    public static let highestNoFrameSkipping: PTGifLevelOfIntegrity = 1
    public static let `default`: PTGifLevelOfIntegrity = 1
    public static let lowForManyGifs: PTGifLevelOfIntegrity = 0.5
    public static let lowForTooManyGifs: PTGifLevelOfIntegrity = 0.2
    public static let superLowForSlideShow: PTGifLevelOfIntegrity = 0.1
#else
    static let highestNoFrameSkipping: PTGifLevelOfIntegrity = 1
    static let `default`: PTGifLevelOfIntegrity = 0.8
    static let lowForManyGifs: PTGifLevelOfIntegrity = 0.5
    static let lowForTooManyGifs: PTGifLevelOfIntegrity = 0.2
    static let superLowForSlideShow: PTGifLevelOfIntegrity = 0.1
#endif
}

public enum PTGifParseError: Error,Sendable {
    case invalidFilename
    case noImages
    case noProperties
    case noGifDictionary
    case noTimingInfo
    case resourceTooLarge
    case invalidDimensions
}

extension PTGifParseError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .invalidFilename:
            return "Invalid file name"
        case .noImages,.noProperties, .noGifDictionary,.noTimingInfo:
            return "Invalid gif file "
        case .resourceTooLarge:
            return "GIF resource is too large"
        case .invalidDimensions:
            return "GIF dimensions are invalid"
        }
    }
}

@MainActor
open class PTGifManager {
    
    // A convenient default manager if we only have one gif to display here and there
    public static var defaultManager = PTGifManager(memoryLimit: 50)
    
    #if os(macOS)
    fileprivate var timer: CVDisplayLink?
    private var displayLinkContext: PTGifDisplayLinkContext?
    #else
    fileprivate var timer: CADisplayLink?
    #endif
    
    fileprivate var displayViews: [PTGifWeakImageViewBox] = []
    fileprivate var totalGifSize: Int
    fileprivate var memoryLimit: Int
    open var haveCache: Bool
    private let remoteDataCache: PTGifRemoteDataCache
    private var timerGeneration: UInt64 = 0
    #if os(macOS)
    private var hiddenProbeTask: Task<Void, Never>?
    #endif

    /// Compatibility snapshot of the remote GIF cache. Writes are bounded by
    /// the manager's byte and entry budgets before they become visible here.
    open var remoteCache: [URL: Data] {
        get { remoteDataCache.snapshot() }
        set { remoteDataCache.replace(with: newValue) }
    }
    public var mode: RunLoop.Mode = .common
    
    /// Initialize a manager
    ///
    /// - Parameter memoryLimit: The number of Mb max for this manager
    public init(memoryLimit: Int) {
        self.memoryLimit = memoryLimit
        totalGifSize = 0
        haveCache = true
        let boundedMemoryLimit = max(8, min(memoryLimit, 512))
        remoteDataCache = PTGifRemoteDataCache(maximumBytes: boundedMemoryLimit * 1024 * 1024,
                                               maximumEntries: 32)
    }
    
    deinit {
        #if os(macOS)
        hiddenProbeTask?.cancel()
        #endif
        #if os(macOS)
        if let timer {
            CVDisplayLinkStop(timer)
        }
        #else
        timer?.invalidate()
        #endif
    }
    
    public func startTimerIfNeeded() {
        guard timer == nil else {
            return
        }
        #if os(macOS)
        hiddenProbeTask?.cancel()
        hiddenProbeTask = nil
        #endif
        timerGeneration &+= 1
        let generation = timerGeneration
        
        #if os(macOS)
        
        func displayLinkOutputCallback(displayLink: CVDisplayLink,
                                       _ inNow: UnsafePointer<CVTimeStamp>,
                                       _ inOutputTime: UnsafePointer<CVTimeStamp>,
                                       _ flagsIn: CVOptionFlags,
                                       _ flagsOut: UnsafeMutablePointer<CVOptionFlags>,
                                       _ displayLinkContext: UnsafeMutableRawPointer?) -> CVReturn {
            guard let displayLinkContext else { return kCVReturnError }
            let context = Unmanaged<PTGifDisplayLinkContext>.fromOpaque(displayLinkContext).takeUnretainedValue()
            context.enqueueUpdate(timestamp: ProcessInfo.processInfo.systemUptime)
            return kCVReturnSuccess
        }

        var createdTimer: CVDisplayLink?
        guard CVDisplayLinkCreateWithActiveCGDisplays(&createdTimer) == kCVReturnSuccess,
              let createdTimer else {
            timer = nil
            return
        }
        let context = PTGifDisplayLinkContext(manager: self,
                                              generation: generation)
        displayLinkContext = context
        timer = createdTimer
        CVDisplayLinkSetOutputCallback(createdTimer,
                                       displayLinkOutputCallback,
                                       UnsafeMutableRawPointer(Unmanaged.passUnretained(context).toOpaque()))
        guard CVDisplayLinkStart(createdTimer) == kCVReturnSuccess else {
            CVDisplayLinkStop(createdTimer)
            timer = nil
            displayLinkContext = nil
            return
        }
        
        #else
        
        let proxy = PTGifDisplayLinkProxy(manager: self, generation: generation)
        timer = CADisplayLink(target: proxy, selector: #selector(PTGifDisplayLinkProxy.tick(_:)))
        
        timer?.add(to: .main, forMode: mode)
        
        #endif
    }
    
    public func stopTimer() {
        #if os(macOS)
        hiddenProbeTask?.cancel()
        hiddenProbeTask = nil
        #endif
        invalidateDisplayTimer()
    }

    private func invalidateDisplayTimer() {
        timerGeneration &+= 1
        #if os(macOS)
        if let timer {
            CVDisplayLinkStop(timer)
        }
        #else
        timer?.invalidate()
        #endif
        
        timer = nil
        #if os(macOS)
        displayLinkContext = nil
        #endif
    }

    fileprivate func isTimerGenerationCurrent(_ generation: UInt64) -> Bool {
        timerGeneration == generation
    }
    
    /// Add a new imageView to this manager if it doesn't exist
    /// - Parameter imageView: The image view we're adding to this manager
    open func addImageView(_ imageView: PlatformImageView) -> Bool {
        compactDisplayViews()
        if containsImageView(imageView) {
            startTimerIfNeeded()
            return false
        }
        
        displayViews.append(PTGifWeakImageViewBox(imageView))
        updateCacheSize(for: imageView, add: true)
        startTimerIfNeeded()
        
        return true
    }
    
    /// Delete an imageView from this manager if it exists
    /// - Parameter imageView: The image view we want to delete
    open func deleteImageView(_ imageView: PlatformImageView) {
        compactDisplayViews()
        guard let index = displayViews.firstIndex(where: { $0.value === imageView }) else {
            return
        }
        
        displayViews.remove(at: index)
        updateCacheSize(for: imageView, add: false)
        if displayViews.isEmpty {
            stopTimer()
        }
    }
    
    open func updateCacheSize(for imageView: PlatformImageView, add: Bool) {
        totalGifSize += (add ? 1 : -1) * (imageView.gifImage?.imageSize ?? 0)
        haveCache = totalGifSize <= memoryLimit
        
        for imageView in displayViews.compactMap(\.value) {
            imageView.updateCache()
        }
    }
    
    open func clear() {
        compactDisplayViews().forEach { $0.clear() }
        displayViews = []
        totalGifSize = 0
        remoteDataCache.removeAll()
        stopTimer()
    }
    
    /// Check if an imageView is already managed by this manager
    /// - Parameter imageView: The image view we're searching
    /// - Returns : a boolean for wether the imageView was found
    open func containsImageView(_ imageView: PlatformImageView) -> Bool{
        compactDisplayViews()
        return displayViews.contains { $0.value === imageView }
    }

    /// Returns a bounded cached GIF payload without exposing the cache's
    /// mutable storage to callers.
    public func cachedRemoteData(for url: URL) -> Data? {
        remoteDataCache.value(for: url)
    }

    /// Stores a remote GIF payload under the manager's bounded cache policy.
    public func cacheRemoteData(_ data: Data, for url: URL) {
        remoteDataCache.insert(data, for: url)
    }
    
    /// Check if this manager has cache for an imageView
    /// - Parameter imageView: The image view we're searching cache for
    /// - Returns : a boolean for wether we have cache for the imageView
    open func hasCache(_ imageView: PlatformImageView) -> Bool {
        return imageView.displaying && (imageView.loopCount == -1 || imageView.loopCount >= 5) ? haveCache : false
    }
    
    /// Update imageView current image. This method is called by the main loop.
    /// This is what create the animation.
    @objc func updateImageView() {
        updateImageView(timestamp: ProcessInfo.processInfo.systemUptime)
    }

    func updateImageView(timestamp: TimeInterval) {
        let liveViews = compactDisplayViews()
        liveViews.filter { $0.isDiscarded($0) }.forEach(deleteImageView)
        let managedViews = compactDisplayViews()
        guard !managedViews.isEmpty else {
            stopTimer()
            return
        }

        let activeViews = managedViews.filter {
            !$0.isDiscarded($0) &&
            $0.isAnimatingGif() &&
            $0.gifImage != nil
        }
        guard !activeViews.isEmpty else {
            stopTimer()
            return
        }

        let visibleViews = activeViews.filter { $0.isDisplayedInScreen($0) }
        #if !os(macOS)
        // Keep a low-frequency visibility probe while every active GIF is
        // off-screen. This avoids a permanent freeze after reattachment
        // without burning a full display-link rate in a hidden hierarchy.
        timer?.preferredFramesPerSecond = visibleViews.isEmpty ? 1 : 0
        #else
        if visibleViews.isEmpty {
            if timer != nil {
                invalidateDisplayTimer()
            }
            scheduleHiddenProbe()
        } else {
            hiddenProbeTask?.cancel()
            hiddenProbeTask = nil
            if timer == nil {
                startTimerIfNeeded()
            }
        }
        #endif
        // Let each active view observe visibility itself. Off-screen views need
        // one cheap pass to enter the paused state and release their warm frame
        // cache; skipping them entirely leaves `displaying` true forever and
        // creates a large catch-up jump when the cell reappears.
        for imageView in activeViews {
            if imageView.updateCurrentImage(timestamp: timestamp) {
                imageView.image = imageView.currentImage
            }
        }
    }

    #if os(macOS)
    private func scheduleHiddenProbe() {
        guard hiddenProbeTask == nil else { return }
        let generation = timerGeneration
        hiddenProbeTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled,
                  let self,
                  self.timerGeneration == generation else { return }
            self.hiddenProbeTask = nil
            self.updateImageView(timestamp: ProcessInfo.processInfo.systemUptime)
        }
    }
    #endif

    @discardableResult
    private func compactDisplayViews() -> [PlatformImageView] {
        displayViews.removeAll { $0.value == nil }
        let liveViews = displayViews.compactMap(\.value)
        totalGifSize = liveViews.reduce(into: 0) { total, imageView in
            total += imageView.gifImage?.imageSize ?? 0
        }
        haveCache = totalGifSize <= memoryLimit
        return liveViews
    }
}
