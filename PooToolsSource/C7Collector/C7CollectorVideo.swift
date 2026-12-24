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

public final class C7CollectorVideo: C7Collector {
    
    public var player: AVPlayer!
    public private(set) var videoOutput: AVPlayerItemVideoOutput!
    
    private var displayLink: CADisplayLink?
    
    public convenience init(player: AVPlayer, delegate: C7CollectorImageDelegate) {
        self.init(delegate: delegate)
        self.player = player
        setupPlayer(player)
    }
    
    public override func setupInit() {
        super.setupInit()
        setupVideoOutput()
    }
}

extension C7CollectorVideo {
    
    public func play() {
        if displayLink == nil {
            let link = CADisplayLink(target: self, selector: #selector(readBuffer(_:)))
            link.add(to: .current, forMode: RunLoop.Mode.default)
            link.isPaused = true
            displayLink = link
        }
        player.play()
        displayLink?.isPaused = false
    }
    
    public func pause() {
        player.pause()
        displayLink?.isPaused = true
    }

    /// Stops playback and releases the display-link run-loop ownership before
    /// the camera owner drops this collector. Keeping teardown explicit avoids
    /// touching MainActor-isolated properties from `deinit` under Swift 6.
    public func stop() {
        player.pause()
        displayLink?.invalidate()
        displayLink = nil
    }
}

extension C7CollectorVideo {
    
    func setupPlayer(_ player: AVPlayer) {
        if let currentItem = player.currentItem {
            currentItem.add(videoOutput)
        }
    }
    
    func setupVideoOutput() {
        videoOutput = AVPlayerItemVideoOutput(pixelBufferAttributes: videoSettings)
    }
    
    @MainActor @objc func readBuffer(_ sender: CADisplayLink) {
        let time = videoOutput.itemTime(forHostTime: sender.timestamp + sender.duration)
        guard videoOutput.hasNewPixelBuffer(forItemTime: time) else {
            return
        }
        let pixelBuffer = videoOutput.copyPixelBuffer(forItemTime: time, itemTimeForDisplay: nil)
        processing(with: pixelBuffer)
    }
}
