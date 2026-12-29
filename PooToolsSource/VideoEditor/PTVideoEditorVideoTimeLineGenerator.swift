//
//  PTVideoEditorVideoTimeLineGenerator.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 8/10/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import Foundation
import AVFoundation
import UIKit
#if SWIFT_PACKAGE
import ptools
#endif

/// Shared bounds for every timeline request. The trim sheet and the full editor
/// must produce the same frame count and pixel budget or a large video can make
/// one of the two paths allocate an unbounded thumbnail set.
enum PTVideoTimelineRequestBudget {
    static let maximumFrameCount = 240
    static let maximumPixelCount: CGFloat = 16_777_216

    static func frameCount(for bounds: CGRect, aspectRatio: CGFloat) -> Int {
        guard bounds.width.isFinite, bounds.height.isFinite,
              bounds.width > 0, bounds.height > 0,
              aspectRatio.isFinite, aspectRatio > 0 else {
            return 1
        }
        let frameWidth = bounds.height * aspectRatio
        guard frameWidth.isFinite, frameWidth > 0 else { return 1 }
        let rawCount = floor(bounds.width / frameWidth) + 1
        guard rawCount.isFinite, rawCount > 0 else { return 1 }
        let boundedCount = min(rawCount, CGFloat(maximumFrameCount))
        return max(1, Int(boundedCount))
    }

    static func maximumSize(for bounds: CGSize, scale: CGFloat) -> CGSize {
        let safeScale = scale.isFinite && scale > 0 ? min(scale, 3) : 1
        let safeWidth = bounds.width.isFinite && bounds.width > 0 ? bounds.width : 300
        let safeHeight = bounds.height.isFinite && bounds.height > 0 ? bounds.height : 300
        let requestedWidth = max(1, safeWidth * safeScale)
        let requestedHeight = max(1, safeHeight * safeScale)
        let requestedPixels = requestedWidth * requestedHeight
        guard requestedPixels.isFinite, requestedPixels > maximumPixelCount else {
            return CGSize(width: requestedWidth, height: requestedHeight)
        }
        let factor = sqrt(maximumPixelCount / requestedPixels)
        return CGSize(width: max(1, floor(requestedWidth * factor)),
                      height: max(1, floor(requestedHeight * factor)))
    }

    static func boundedMaximumSize(_ size: CGSize) -> CGSize {
        maximumSize(for: size, scale: 1)
    }
}

public class PTVideoFrameTimeLineFunction {
    public static func frameTimes(for asset: AVAsset,
                                  numberOfFrames: Int) async -> [CMTime] {
        guard numberOfFrames > 0,
              numberOfFrames <= PTVideoTimelineRequestBudget.maximumFrameCount,
              !Task.isCancelled else { return [] }
        
        do {
            // 🌟 1. Swift 6 适配：异步读取时长，彻底告别主线程卡顿
            let duration = try await asset.load(.duration)
            
            guard duration.isValid, duration.isNumeric,
                  duration.seconds.isFinite, duration.seconds > 0 else { return [] }
            let durationMilliseconds = duration.seconds * 1000
            guard durationMilliseconds.isFinite, durationMilliseconds > 0 else { return [] }
            var timesForThumbnails = [CMTime]()
            timesForThumbnails.reserveCapacity(numberOfFrames)

            for index in 0..<numberOfFrames {
                guard !Task.isCancelled else { return [] }
                let milliseconds = (durationMilliseconds * Double(index) / Double(numberOfFrames)).rounded(.down)
                guard milliseconds.isFinite, milliseconds >= 0,
                      let value = Int64(exactly: milliseconds) else { return [] }
                let cmTime = CMTime(value: value, timescale: 1000)
                guard cmTime.isValid, cmTime.isNumeric else { return [] }
                timesForThumbnails.append(cmTime)
            }

            // 🌟 2. 现代 Swift 写法：使用闭包明确指定构造器
            return timesForThumbnails
            
        } catch {
            PTNSLogConsole("⚠️ 获取视频时长失败: \(error.localizedDescription)")
            return []
        }
    }
}

// Timeline这个功能封装成一个独立的服务，职责更加单一
public final class PTVideoTimelineService:Sendable {
    
    /// 异步获取视频时间轴帧数组
    /// - Parameters:
    ///   - asset: 视频源
    ///   - numberOfFrames: 需要提取的总帧数
    ///   - maximumSize: 缩略图最大尺寸（默认 300x300，极大降低内存占用）
    /// - Returns: 保证按时间顺序排列的 CGImage 数组
    public static func generateVideoTimeline(for asset: AVAsset,
                                             numberOfFrames: Int,
                                             maximumSize: CGSize = CGSize(width: 300, height: 300)) async throws -> [CGImage] {
        
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        // 限制尺寸，避免 OOM 内存溢出
        generator.maximumSize = PTVideoTimelineRequestBudget.boundedMaximumSize(maximumSize)
        
        // 🌟 唯一修正点：因为 frameTimes 是异步函数，这里必须加上 await
        // (注意：因为当前方法是 static，请确保你的 frameTimes 方法也是 static 的)
        let cmTimes = await frameTimes(for: asset, numberOfFrames: numberOfFrames)
        
        var images: [CGImage] = []
        
        // 🚀 iOS 16+ 原生 API：直接接收 [CMTime]
        // 这里的 for await 写法极其标准，无需 try await，因为迭代本身不抛出错误
        for await result in generator.images(for: cmTimes) {
            // 这一步堪称点睛之笔：使用 try? 容错，如果某一帧坏了直接忽略，不影响整个时间轴的生成
            if let image = try? result.image {
                images.append(image)
            }
        }
        
        return images
    }

    // 私有辅助方法：计算每个抽帧的时间点
    private static func frameTimes(for asset: AVAsset, numberOfFrames: Int) async -> [CMTime] {
        return await PTVideoFrameTimeLineFunction.frameTimes(for: asset, numberOfFrames: numberOfFrames)
    }
}
