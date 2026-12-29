//
//  C7CollectorVideo.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 30/11/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import Foundation
import AVFoundation
import Harbeth

@MainActor
private final class C7CollectorVideoDisplayLinkProxy: NSObject {
    weak var owner: C7CollectorVideo?

    @objc func tick(_ link: CADisplayLink) {
        guard let owner else {
            link.invalidate()
            return
        }
        owner.readBuffer(link)
    }
}

public final class C7CollectorVideo: C7Collector {
    public private(set) var player: AVPlayer?
    public private(set) var videoOutput: AVPlayerItemVideoOutput?
    
    private var displayLink: CADisplayLink?
    private lazy var displayLinkProxy: C7CollectorVideoDisplayLinkProxy = {
        let proxy = C7CollectorVideoDisplayLinkProxy()
        proxy.owner = self
        return proxy
    }()
    private weak var attachedItem: AVPlayerItem?
    
    public convenience init(player: AVPlayer, delegate: C7CollectorImageDelegate) {
        self.init(delegate: delegate)
        self.player = player
        setupPlayer(player)
    }

    public required init(delegate: C7CollectorImageDelegate) {
        super.init(delegate: delegate)
    }
    
    public override func setupInit() {
        super.setupInit()
        setupVideoOutput()
    }
}

extension C7CollectorVideo {
    
    public func play() {
        guard let player, videoOutput != nil else { return }
        if displayLink == nil {
            let link = CADisplayLink(target: displayLinkProxy, selector: #selector(C7CollectorVideoDisplayLinkProxy.tick(_:)))
            link.add(to: .current, forMode: RunLoop.Mode.default)
            link.isPaused = true
            displayLink = link
        }
        player.play()
        displayLink?.isPaused = false
    }
    
    public func pause() {
        player?.pause()
        displayLink?.isPaused = true
    }

    /// Stops playback and releases the display-link run-loop ownership before
    /// the camera owner drops this collector. Keeping teardown explicit avoids
    /// touching MainActor-isolated properties from `deinit` under Swift 6.
    public func stop() {
        player?.pause()
        displayLink?.invalidate()
        displayLink = nil
        if let attachedItem, let videoOutput {
            attachedItem.remove(videoOutput)
        }
        attachedItem = nil
    }
}

extension C7CollectorVideo {
    
    func setupPlayer(_ player: AVPlayer) {
        if let attachedItem, let videoOutput {
            attachedItem.remove(videoOutput)
        }
        attachedItem = nil
        guard let currentItem = player.currentItem,
              let videoOutput else { return }
        currentItem.add(videoOutput)
        attachedItem = currentItem
    }

    func setupVideoOutput() {
        videoOutput = AVPlayerItemVideoOutput(pixelBufferAttributes: videoSettings)
    }

    @MainActor @objc func readBuffer(_ sender: CADisplayLink) {
        guard let videoOutput else { return }
        let time = videoOutput.itemTime(forHostTime: sender.timestamp + sender.duration)
        guard videoOutput.hasNewPixelBuffer(forItemTime: time) else {
            return
        }
        let pixelBuffer = videoOutput.copyPixelBuffer(forItemTime: time, itemTimeForDisplay: nil)
        processing(with: pixelBuffer)
    }
}
