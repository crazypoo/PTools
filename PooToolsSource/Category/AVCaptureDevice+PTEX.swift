//
//  AVCaptureDevice+PTEX.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 25/11/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import UIKit
import AVFoundation

public struct VideoSpec {
    public var fps: Int32?
    public var size: CGSize?

    // English: Keep the public video specification constructible by every SwiftPM consumer target.
    // Español: Mantiene la especificación de vídeo construible desde cualquier target consumidor de SwiftPM.
    // 中文：让所有 SwiftPM Consumer target 都可以直接构造视频规格。
    public init(fps: Int32? = nil, size: CGSize? = nil) {
        self.fps = fps
        self.size = size
    }
}

public extension AVCaptureDevice {
    private func availableFormatsFor(preferredFps: Float64) -> [AVCaptureDevice.Format] {
        var availableFormats: [AVCaptureDevice.Format] = []
        for format in formats {
            let ranges = format.videoSupportedFrameRateRanges
            for range in ranges where range.minFrameRate <= preferredFps && preferredFps <= range.maxFrameRate {
                availableFormats.append(format)
            }
        }
        return availableFormats
    }
    
    private func formatWithHighestResolution(_ availableFormats: [AVCaptureDevice.Format]) -> AVCaptureDevice.Format? {
        var maxWidth: Int32 = 0
        var selectedFormat: AVCaptureDevice.Format?
        for format in availableFormats {
            let desc = format.formatDescription
            let dimensions = CMVideoFormatDescriptionGetDimensions(desc)
            let width = dimensions.width
            if width >= maxWidth {
                maxWidth = width
                selectedFormat = format
            }
        }
        return selectedFormat
    }

    private func formatFor(preferredSize: CGSize, availableFormats: [AVCaptureDevice.Format]) -> AVCaptureDevice.Format? {
        guard preferredSize.width.isFinite,
              preferredSize.height.isFinite,
              preferredSize.width > 0,
              preferredSize.height > 0,
              preferredSize.width <= CGFloat(Int32.max),
              preferredSize.height <= CGFloat(Int32.max) else {
            return nil
        }
        for format in availableFormats {
            let desc = format.formatDescription
            let dimensions = CMVideoFormatDescriptionGetDimensions(desc)
            
            // Compare in CGFloat space after validating the public input. Do
            // not truncate or overflow a hostile CGSize through Int32.
            if CGFloat(dimensions.width) >= preferredSize.width,
               CGFloat(dimensions.height) >= preferredSize.height {
                return format
            }
        }
        return nil
    }
    
    func updateFormatWithPreferredVideoSpec(preferredSpec: VideoSpec) {
        let availableFormats: [AVCaptureDevice.Format]
        if let preferredFps = preferredSpec.fps {
            guard preferredFps > 0 else {
                PTNSLogConsole("Invalid preferred FPS: \(preferredFps)",
                               levelType: .error,
                               loggerType: .avCaptureDevice)
                return
            }
            availableFormats = availableFormatsFor(preferredFps: Float64(preferredFps))
        }
        else {
            availableFormats = formats
        }
        
        var selectedFormat: AVCaptureDevice.Format?
        if let preferredSize = preferredSpec.size {
            selectedFormat = formatFor(preferredSize: preferredSize, availableFormats: availableFormats)
        } else {
            selectedFormat = formatWithHighestResolution(availableFormats)
        }
        
        PTNSLogConsole("selected format: \(String(describing: selectedFormat))",loggerType: .avCaptureDevice)
        
        if let selectedFormat = selectedFormat {
            do {
                try lockForConfiguration()
            }
            catch {
                PTNSLogConsole("无法锁定相机配置：\(error.localizedDescription)",
                               levelType: .error,
                               loggerType: .avCaptureDevice)
                return
            }
            defer { unlockForConfiguration() }
            activeFormat = selectedFormat

            if let preferredFps = preferredSpec.fps, preferredFps > 0 {
                activeVideoMinFrameDuration = CMTimeMake(value: 1, timescale: preferredFps)
                activeVideoMaxFrameDuration = CMTimeMake(value: 1, timescale: preferredFps)
            }
        }
    }
    
    func toggleTorch(on: Bool) {
        guard hasTorch, isTorchAvailable else {
            PTNSLogConsole("Torch is not available",levelType: .error,loggerType: .avCaptureDevice)
            return
        }
        do {
            try lockForConfiguration()
            defer { unlockForConfiguration() }
            torchMode = on ? .on : .off
        } catch {
            PTNSLogConsole("Torch could not be used \(error)",levelType: .error,loggerType: .avCaptureDevice)
        }
    }
}
