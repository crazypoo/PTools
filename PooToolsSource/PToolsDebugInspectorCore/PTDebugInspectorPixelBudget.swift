import Foundation

/// A bounded, renderer-independent description of an Inspector image.
///
/// The Inspector has two renderers: the local UIKit thumbnail renderer and the
/// remote Studio preview renderer.  Both must budget the physical image before
/// allocating a renderer, otherwise a large point-sized view can still create a
/// dangerously large bitmap on a 3x screen.
public struct PTDebugInspectorPixelBudget: Equatable, Sendable {
    public let pointWidth: Double
    public let pointHeight: Double
    public let scale: Double
    public let pixelWidth: Int
    public let pixelHeight: Int

    public var pixelCount: Int {
        pixelWidth * pixelHeight
    }

    public static let defaultMaximumPixels = 16_777_216
    public static let defaultMaximumDimension = 4_096

    /// Returns a safe point size whose physical dimensions satisfy both the
    /// maximum pixel area and the maximum edge constraint.
    public static func fitting(width: Double,
                               height: Double,
                               scale: Double,
                               maximumPixels: Int = defaultMaximumPixels,
                               maximumDimension: Int = defaultMaximumDimension) -> Self? {
        guard width.isFinite, height.isFinite, scale.isFinite,
              width > 0, height > 0, scale > 0,
              maximumPixels > 0, maximumDimension > 0 else {
            return nil
        }

        let displayScale = max(1, scale)
        let maximumPixelEdge = Double(maximumDimension)
        let rawPixelWidth = width * displayScale
        let rawPixelHeight = height * displayScale
        guard rawPixelWidth.isFinite, rawPixelHeight.isFinite,
              rawPixelWidth > 0, rawPixelHeight > 0 else {
            return nil
        }

        let areaScale = sqrt(Double(maximumPixels) / (rawPixelWidth * rawPixelHeight))
        let edgeScale = min(maximumPixelEdge / rawPixelWidth,
                            maximumPixelEdge / rawPixelHeight)
        let renderScale = min(1, areaScale, edgeScale)
        guard renderScale.isFinite, renderScale > 0 else { return nil }

        let boundedPixelWidth = max(1, min(maximumDimension,
                                           Int(ceil(rawPixelWidth * renderScale))))
        let boundedPixelHeight = max(1, min(maximumDimension,
                                            Int(ceil(rawPixelHeight * renderScale))))
        guard boundedPixelWidth <= maximumDimension,
              boundedPixelHeight <= maximumDimension,
              boundedPixelWidth <= maximumPixels / max(1, boundedPixelHeight) else {
            return nil
        }

        return Self(
            pointWidth: Double(boundedPixelWidth) / displayScale,
            pointHeight: Double(boundedPixelHeight) / displayScale,
            scale: displayScale,
            pixelWidth: boundedPixelWidth,
            pixelHeight: boundedPixelHeight
        )
    }
}
