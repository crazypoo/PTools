//
//  PTImageDownsampler.swift
//  PooTools
//

import Foundation
import ImageIO
import UIKit

// English: The memory budget converts a view size into a bounded decode size.
// Español: El presupuesto de memoria convierte el tamaño de una vista en un tamaño de decodificación limitado.
// 中文：内存预算把视图尺寸转换为受限的解码尺寸。
public struct PTImageMemoryBudget: Sendable {
    public let maximumPixelSize: Int

    public init(maximumPixelSize: Int = PTImageDownsampler.defaultMaximumPixelSize) {
        self.maximumPixelSize = max(1, maximumPixelSize)
    }

    public static let `default` = PTImageMemoryBudget()
}

/// One source-aware ImageIO decode decision.  Keeping the integer edge and
/// estimated output dimensions together prevents metadata preflight from
/// rounding a different way than the actual thumbnail decode.
struct PTImageDecodePlan: Sendable {
    let maximumPixelSize: Int
    let pixelWidth: Int
    let pixelHeight: Int
}

// English: Decode large still images at the requested pixel budget before UIKit creates a bitmap.
// Español: Decodifica las imágenes grandes dentro del presupuesto de píxeles antes de crear el bitmap de UIKit.
// 中文：在 UIKit 创建位图前，先按目标像素预算解码大图，降低峰值内存。
public enum PTImageDownsampler {
    public static let defaultMaximumPixelSize = 4096

    public nonisolated static func decode(data: Data,
                                          targetSize: CGSize?,
                                          scale: CGFloat = 1,
                                          budget: PTImageMemoryBudget = .default) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }
        return decode(source: source, targetSize: targetSize, scale: scale, budget: budget)
    }

    public nonisolated static func decode(url: URL,
                                          targetSize: CGSize?,
                                          scale: CGFloat = 1) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return nil
        }
        return decode(source: source, targetSize: targetSize, scale: scale, budget: .default)
    }

    private nonisolated static func decode(source: CGImageSource,
                                           targetSize: CGSize?,
                                           scale: CGFloat,
                                           budget: PTImageMemoryBudget) -> UIImage? {
        guard let plan = decodePlan(for: source,
                                    index: 0,
                                    targetSize: targetSize,
                                    scale: scale,
                                    budget: budget) else {
            return nil
        }
        let options: CFDictionary = [
            kCGImageSourceCreateThumbnailFromImageAlways as String: true,
            kCGImageSourceCreateThumbnailWithTransform as String: true,
            kCGImageSourceShouldCache as String: false,
            kCGImageSourceShouldCacheImmediately as String: false,
            kCGImageSourceThumbnailMaxPixelSize as String: plan.maximumPixelSize
        ] as CFDictionary

        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else {
            return nil
        }
        let safeScale = scale.isFinite && scale > 0 ? scale : 1
        return UIImage(cgImage: image, scale: safeScale, orientation: .up)
    }

    /// Returns the absolute pixel rectangle that a decoded image is allowed
    /// to occupy. A missing target is still bounded by the global edge budget.
    ///
    /// The rectangle is a decode bound, not a crop or stretch instruction.
    public nonisolated static func pixelBounds(for targetSize: CGSize?,
                                               scale: CGFloat = 1,
                                               budget: PTImageMemoryBudget = .default) -> CGSize {
        let safeScale = scale.isFinite && scale > 0 ? scale : 1
        guard let targetSize,
              targetSize.width.isFinite,
              targetSize.height.isFinite,
              targetSize.width > 0,
              targetSize.height > 0 else {
            let edge = CGFloat(budget.maximumPixelSize)
            return CGSize(width: edge, height: edge)
        }

        let width = targetSize.width * safeScale
        let height = targetSize.height * safeScale
        guard width.isFinite, height.isFinite, width > 0, height > 0 else {
            let edge = CGFloat(budget.maximumPixelSize)
            return CGSize(width: edge, height: edge)
        }

        let ratio = min(1, CGFloat(budget.maximumPixelSize) / max(width, height))
        let boundedWidth = max(1, Int((width * ratio).rounded(.down)))
        let boundedHeight = max(1, Int((height * ratio).rounded(.down)))
        return CGSize(width: boundedWidth,
                      height: boundedHeight)
    }

    /// Calculates the ImageIO thumbnail edge from the source's oriented pixel
    /// size and the rectangular decode bound. Using the source aspect ratio is
    /// what keeps both output axes inside a non-square target rectangle.
    public nonisolated static func maximumPixelSize(for source: CGImageSource,
                                                    index: Int = 0,
                                                    targetSize: CGSize?,
                                                    scale: CGFloat = 1,
                                                    budget: PTImageMemoryBudget = .default) -> Int {
        decodePlan(for: source,
                   index: index,
                   targetSize: targetSize,
                   scale: scale,
                   budget: budget)?.maximumPixelSize ?? 0
    }

    nonisolated static func decodePlan(for source: CGImageSource,
                                       index: Int = 0,
                                       targetSize: CGSize?,
                                       scale: CGFloat = 1,
                                       budget: PTImageMemoryBudget = .default) -> PTImageDecodePlan? {
        guard let sourceSize = sourcePixelSize(for: source, index: index),
              sourceSize.width.isFinite,
              sourceSize.height.isFinite,
              sourceSize.width > 0,
              sourceSize.height > 0 else {
            return nil
        }

        let bounds = pixelBounds(for: targetSize, scale: scale, budget: budget)
        let widthLimit = max(1, Int(bounds.width))
        let heightLimit = max(1, Int(bounds.height))
        let sourceWidth = Double(sourceSize.width)
        let sourceHeight = Double(sourceSize.height)
        let sourceEdge = max(sourceWidth, sourceHeight)
        guard sourceEdge.isFinite, sourceEdge > 0 else { return nil }

        // ImageIO's thumbnail option is a maximum, not an instruction to
        // enlarge a small source.  Include the source edge explicitly so the
        // preflight budget cannot turn a 64x64 image into a fictitious 4096x4096
        // allocation when no target size was supplied.
        let allowedEdge = min(sourceEdge,
                              Double(budget.maximumPixelSize),
                              Double(widthLimit) * sourceEdge / sourceWidth,
                              Double(heightLimit) * sourceEdge / sourceHeight)
        guard allowedEdge.isFinite, allowedEdge > 0 else { return nil }

        var edge = min(budget.maximumPixelSize,
                       max(1, Int(allowedEdge.rounded(.down))))
        while edge > 1 {
            guard let dimensions = estimatedDimensions(sourceWidth: sourceWidth,
                                                       sourceHeight: sourceHeight,
                                                       sourceEdge: sourceEdge,
                                                       edge: edge) else { return nil }
            if dimensions.width <= widthLimit, dimensions.height <= heightLimit {
                return PTImageDecodePlan(maximumPixelSize: edge,
                                         pixelWidth: dimensions.width,
                                         pixelHeight: dimensions.height)
            }
            edge -= 1
        }

        guard let dimensions = estimatedDimensions(sourceWidth: sourceWidth,
                                                   sourceHeight: sourceHeight,
                                                   sourceEdge: sourceEdge,
                                                   edge: 1),
              dimensions.width <= widthLimit,
              dimensions.height <= heightLimit else { return nil }
        return PTImageDecodePlan(maximumPixelSize: 1,
                                 pixelWidth: dimensions.width,
                                 pixelHeight: dimensions.height)
    }

    private nonisolated static func estimatedDimensions(sourceWidth: Double,
                                                        sourceHeight: Double,
                                                        sourceEdge: Double,
                                                        edge: Int) -> (width: Int, height: Int)? {
        func roundedDimension(_ value: Double) -> Int? {
            let scaled = value * Double(edge) / sourceEdge
            guard scaled.isFinite, scaled > 0,
                  scaled <= Double(Int.max) else { return nil }
            return max(1, Int(scaled.rounded(.up)))
        }
        guard let width = roundedDimension(sourceWidth),
              let height = roundedDimension(sourceHeight) else { return nil }
        return (width, height)
    }

    /// Returns the source dimensions after applying the EXIF orientation that
    /// ImageIO will apply when `kCGImageSourceCreateThumbnailWithTransform`
    /// is enabled.
    public nonisolated static func sourcePixelSize(for source: CGImageSource,
                                                   index: Int = 0) -> CGSize? {
        guard index >= 0, index < CGImageSourceGetCount(source),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as NSDictionary?,
              let rawWidth = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
              let rawHeight = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue,
              rawWidth.isFinite, rawHeight.isFinite,
              rawWidth > 0, rawHeight > 0 else {
            return nil
        }

        let orientation = (properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        if (5...8).contains(orientation) {
            return CGSize(width: rawHeight, height: rawWidth)
        }
        return CGSize(width: rawWidth, height: rawHeight)
    }
}
