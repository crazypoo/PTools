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
        let maximumPixelSize = maximumPixelSize(for: source,
                                                index: 0,
                                                targetSize: targetSize,
                                                scale: scale,
                                                budget: budget)
        let options: CFDictionary = [
            kCGImageSourceCreateThumbnailFromImageAlways as String: true,
            kCGImageSourceCreateThumbnailWithTransform as String: true,
            kCGImageSourceShouldCache as String: false,
            kCGImageSourceShouldCacheImmediately as String: false,
            kCGImageSourceThumbnailMaxPixelSize as String: maximumPixelSize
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
        return CGSize(width: max(1, width * ratio),
                      height: max(1, height * ratio))
    }

    /// Calculates the ImageIO thumbnail edge from the source's oriented pixel
    /// size and the rectangular decode bound. Using the source aspect ratio is
    /// what keeps both output axes inside a non-square target rectangle.
    public nonisolated static func maximumPixelSize(for source: CGImageSource,
                                                    index: Int = 0,
                                                    targetSize: CGSize?,
                                                    scale: CGFloat = 1,
                                                    budget: PTImageMemoryBudget = .default) -> Int {
        guard let sourceSize = sourcePixelSize(for: source, index: index) else {
            return budget.maximumPixelSize
        }

        let bounds = pixelBounds(for: targetSize, scale: scale, budget: budget)
        let fitScale = min(1,
                           bounds.width / sourceSize.width,
                           bounds.height / sourceSize.height)
        let outputEdge = max(sourceSize.width, sourceSize.height) * fitScale
        guard outputEdge.isFinite, outputEdge > 0 else {
            return budget.maximumPixelSize
        }

        let clampedEdge = min(outputEdge, CGFloat(budget.maximumPixelSize))
        return max(1, Int(clampedEdge.rounded(.up)))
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
