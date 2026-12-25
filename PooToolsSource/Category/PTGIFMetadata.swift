//
//  PTGIFMetadata.swift
//  PooTools
//
//  Shared, checked ImageIO metadata parsing for UIImage and NSImage GIF paths.
//

#if canImport(ImageIO)
import Foundation
import ImageIO

struct PTGIFMetadata {
    let frameCount: Int
    let width: Int
    let height: Int
    let delays: [Float]
    let decodedBytes: Int64
}

/// Reads GIF metadata without unsafe CF pointer casts and without multiplying
/// untrusted dimensions before checking for overflow.
func ptReadGIFMetadata(_ data: Data,
                       maximumInputBytes: Int = 32 * 1024 * 1024,
                       maximumFrameCount: Int = 1_000,
                       maximumDimension: Int = 8_192,
                       maximumDecodedBytes: Int64 = 64 * 1024 * 1024) -> PTGIFMetadata? {
    guard data.count <= maximumInputBytes,
          let imageSource = CGImageSourceCreateWithData(data as CFData, nil) else {
        return nil
    }

    let frameCount = CGImageSourceGetCount(imageSource)
    guard frameCount > 0, frameCount <= maximumFrameCount else { return nil }

    guard let firstProperties = CGImageSourceCopyPropertiesAtIndex(imageSource, 0, nil) as NSDictionary?,
          let widthNumber = firstProperties[kCGImagePropertyPixelWidth] as? NSNumber,
          let heightNumber = firstProperties[kCGImagePropertyPixelHeight] as? NSNumber else {
        return nil
    }
    let width = widthNumber.intValue
    let height = heightNumber.intValue
    guard width > 0, height > 0,
          width <= maximumDimension, height <= maximumDimension else { return nil }

    let framePixels = Int64(width).multipliedReportingOverflow(by: Int64(height))
    guard !framePixels.overflow else { return nil }
    let totalPixels = framePixels.partialValue.multipliedReportingOverflow(by: Int64(frameCount))
    guard !totalPixels.overflow else { return nil }
    let decodedBytes = totalPixels.partialValue.multipliedReportingOverflow(by: 4)
    guard !decodedBytes.overflow,
          decodedBytes.partialValue > 0,
          decodedBytes.partialValue <= maximumDecodedBytes else { return nil }

    var delays: [Float] = []
    delays.reserveCapacity(frameCount)
    for index in 0..<frameCount {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(imageSource, index, nil) as NSDictionary?,
              let gifProperties = properties[kCGImagePropertyGIFDictionary] as? NSDictionary else {
            return nil
        }

        let unclamped = (gifProperties[kCGImagePropertyGIFUnclampedDelayTime] as? NSNumber)?.doubleValue
        let clamped = (gifProperties[kCGImagePropertyGIFDelayTime] as? NSNumber)?.doubleValue
        let value = [unclamped, clamped].compactMap { $0 }
            .first(where: { $0.isFinite && $0 > 0 }) ?? 0.02
        guard value.isFinite, value >= 0 else { return nil }
        delays.append(Float(max(value, 0.02)))
    }

    return PTGIFMetadata(frameCount: frameCount,
                          width: width,
                          height: height,
                          delays: delays,
                          decodedBytes: decodedBytes.partialValue)
}
#endif
