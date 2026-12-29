//
//  UIImage+SizeEx.swift
//  Diou
//
//  Created by ken lam on 2021/10/8.
//  Copyright © 2021 DO. All rights reserved.
//

#if !os(macOS)

import UIKit
import Accelerate
import AVFoundation
import Photos
import MobileCoreServices
import ImageIO
import CoreImage

extension UIImage : PTProtocolCompatible {}
extension CIImage : PTProtocolCompatible {}

private let ptMaximumImagePixelCount: Int64 = 16_777_216
private let ptMaximumImageByteCount: Int64 = 64 * 1024 * 1024

private func ptCheckedImagePixelCount(size: CGSize, scale: CGFloat) -> Int64? {
    guard size.width.isFinite, size.height.isFinite,
          size.width > 0, size.height > 0,
          scale.isFinite, scale > 0 else { return nil }

    let pixelWidth = size.width * scale
    let pixelHeight = size.height * scale
    let pixelArea = pixelWidth * pixelHeight
    guard pixelWidth.isFinite, pixelHeight.isFinite, pixelArea.isFinite,
          pixelWidth > 0, pixelHeight > 0,
          pixelArea <= CGFloat(ptMaximumImagePixelCount) else { return nil }

    let roundedWidth = pixelWidth.rounded(.up)
    let roundedHeight = pixelHeight.rounded(.up)
    guard roundedWidth <= CGFloat(Int64.max), roundedHeight <= CGFloat(Int64.max) else { return nil }
    let width = Int64(roundedWidth)
    let height = Int64(roundedHeight)
    let result = width.multipliedReportingOverflow(by: height)
    guard !result.overflow, result.partialValue > 0,
          result.partialValue <= ptMaximumImagePixelCount else { return nil }
    return result.partialValue
}

// Keep all bitmap allocations behind checked geometry.  vImage works in pixels,
// while UIImage sizes are normally expressed in points, so callers must choose
// the scale explicitly instead of mixing the two units in an Int conversion.
private func ptCheckedImagePixelDimensions(size: CGSize, scale: CGFloat) -> (width: Int, height: Int)? {
    guard size.width.isFinite, size.height.isFinite,
          size.width > 0, size.height > 0,
          scale.isFinite, scale > 0 else { return nil }

    let pixelWidth = (size.width * scale).rounded(.up)
    let pixelHeight = (size.height * scale).rounded(.up)
    guard pixelWidth.isFinite, pixelHeight.isFinite,
          pixelWidth > 0, pixelHeight > 0,
          let width = Int(exactly: pixelWidth),
          let height = Int(exactly: pixelHeight) else { return nil }
    let pixels = width.multipliedReportingOverflow(by: height)
    guard !pixels.overflow,
          Int64(pixels.partialValue) <= ptMaximumImagePixelCount else { return nil }
    return (width, height)
}

private func ptCheckedImageBufferLayout(width: Int,
                                        height: Int,
                                        bytesPerPixel: Int = 4,
                                        alignment: Int = 16) -> (bytesPerRow: Int, byteCount: Int)? {
    guard width > 0, height > 0, bytesPerPixel > 0, alignment > 0 else { return nil }
    let unaligned = width.multipliedReportingOverflow(by: bytesPerPixel)
    guard !unaligned.overflow else { return nil }
    let padding = alignment - 1
    let padded = unaligned.partialValue.addingReportingOverflow(padding)
    guard !padded.overflow else { return nil }
    let bytesPerRow = (padded.partialValue / alignment) * alignment
    let total = height.multipliedReportingOverflow(by: bytesPerRow)
    guard !total.overflow,
          total.partialValue > 0,
          Int64(total.partialValue) <= ptMaximumImageByteCount else { return nil }
    return (bytesPerRow, total.partialValue)
}

// English: Keep GIF decoding limits as a value passed into the low-level decoder.
// Español: Mantiene los límites de decodificación GIF como un valor que recibe el decodificador de bajo nivel.
// 中文：将 GIF 解码限制作为值传入底层解码器，避免底层反向依赖 ImageEditor。
public struct PTGIFDecodeConfiguration: Sendable, Equatable {
    public var maxFrameCount: Int
    public var maximumTotalPixelBytes: Int

    public init(maxFrameCount: Int = 50,
                maximumTotalPixelBytes: Int = 64 * 1024 * 1024) {
        self.maxFrameCount = maxFrameCount
        self.maximumTotalPixelBytes = maximumTotalPixelBytes
    }

    public static let `default` = PTGIFDecodeConfiguration()

    fileprivate var boundedMaxFrameCount: Int {
        min(max(maxFrameCount, 1), 50)
    }

    fileprivate var boundedMaximumTotalPixelBytes: Int64 {
        let value = max(maximumTotalPixelBytes, 1)
        return Int64(min(value, 64 * 1024 * 1024))
    }
}

public extension UIImage {
    
    // MARK: - 1. 基础初始化与主题支持
    
    convenience init?(color: UIColor, size: CGSize) {
        let rect = CGRect(origin: .zero, size: size)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1 // 根据需要调整缩放
        let renderer = UIGraphicsImageRenderer(bounds: rect, format: format)
        
        let image = renderer.image { context in
            color.setFill()
            context.fill(rect)
        }
        
        guard let cgImage = image.cgImage else { return nil }
        self.init(cgImage: cgImage)
    }
    
    /// 动态支持暗黑模式的图片
    static func darkModeImage(light: UIImage, dark: UIImage) -> UIImage {
        let imageAsset = UIImageAsset()
        // 注册浅色模式图片
        let lightTrait = UITraitCollection(userInterfaceStyle: .light)
        imageAsset.register(light, with: lightTrait)
        // 注册深色模式图片
        let darkTrait = UITraitCollection(userInterfaceStyle: .dark)
        imageAsset.register(dark, with: darkTrait)
        
        return imageAsset.image(with: UITraitCollection.current)
    }

    // MARK: - 2. SF Symbols (系统图标)
    static func system(_ name: String) -> UIImage {
        UIImage(systemName: name) ?? UIImage()
    }
    
    static func system(_ name: String, pointSize: CGFloat, weight: UIImage.SymbolWeight) -> UIImage {
        let configuration = UIImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
        return UIImage(systemName: name, withConfiguration: configuration) ?? UIImage()
    }
    
    static func system(_ name: String, font: UIFont) -> UIImage {
        let configuration = UIImage.SymbolConfiguration(font: font)
        return UIImage(systemName: name, withConfiguration: configuration) ?? UIImage()
    }

    // MARK: - 3. 尺寸与压缩处理
    var bytesSize: Int { jpegData(compressionQuality: 1)?.count ?? .zero }
    var kilobytesSize: Double { Double(bytesSize) / 1024.0 }
    
    /// 修正了命名：compresse -> compressed
    func compressed(quality: CGFloat) -> UIImage? {
        guard let data = jpegData(compressionQuality: quality) else { return nil }
        return UIImage(data: data)
    }
    
    func compressedData(quality: CGFloat) -> Data? {
        jpegData(compressionQuality: quality)
    }
    
    // MARK: - Appearance
    
    var alwaysTemplate: UIImage {
        withRenderingMode(.alwaysTemplate)
    }
    
    var alwaysOriginal: UIImage {
        withRenderingMode(.alwaysOriginal)
    }
    
    func alwaysOriginal(with color: UIColor) -> UIImage {
        withTintColor(color, renderingMode: .alwaysOriginal)
    }
    
    #if canImport(CoreImage)
    fileprivate func resize(newWidth desiredWidth: CGFloat) -> UIImage {
        let oldWidth = size.width
        let scaleFactor = desiredWidth / oldWidth
        let newHeight = size.height * scaleFactor
        let newWidth = oldWidth * scaleFactor
        let newSize = CGSize(width: newWidth, height: newHeight)
        return resize(targetSize: newSize)
    }
    
    fileprivate func resize(newHeight desiredHeight: CGFloat) -> UIImage {
        let scaleFactor = desiredHeight / size.height
        let newWidth = size.width * scaleFactor
        let newSize = CGSize(width: newWidth, height: desiredHeight)
        return resize(targetSize: newSize)
    }
    
    // MARK: - 4. 尺寸裁剪与重绘 (现代化写法)
    fileprivate func resize(targetSize: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = self.scale
        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        return renderer.image { _ in
            self.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }
    #endif
    
    /// 将 UIImage 转换为 HEIC 格式的 Data
    /// - Parameters:
    ///   - image: 需要转换的 UIImage
    ///   - quality: 压缩质量（0.0 - 1.0），默认 1.0（最高质量）
    ///   - lossless: 是否使用无损压缩，默认为 false
    /// - Returns: 转换后的 HEIC 格式 Data，若转换失败则返回 nil
    func heicDataBelow17Version(quality: CGFloat? = 1.0, lossless: Bool = false) -> Data? {
        return self.heicData()
    }

    //MARK: 更改圖片大小
    ///更改圖片大小
    @objc func transformImage(size:CGSize) -> UIImage {
        if isSymbolImage {
            return resize(targetSize: size)
        } else {
            return preparingThumbnail(of: size) ?? resize(targetSize: size)
        }
    }
    
    private func transform(size:CGSize) -> UIImage {
        guard let dimensions = ptCheckedImagePixelDimensions(size: size, scale: 1),
              let layout = ptCheckedImageBufferLayout(width: dimensions.width,
                                                       height: dimensions.height),
              let imageRef = cgImage,
              let colorSpace = imageRef.colorSpace,
              let bitmap = CGContext(data: nil,
                                     width: dimensions.width,
                                     height: dimensions.height,
                                     bitsPerComponent: imageRef.bitsPerComponent,
                                     bytesPerRow: layout.bytesPerRow,
                                     space: colorSpace,
                                     bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue) else {
            return self
        }
        
        bitmap.draw(imageRef, in: CGRect(origin: .zero, size: size))
        
        guard let ref = bitmap.makeImage() else { return self }
        return UIImage(cgImage: ref)
    }
    
    //MARK: 圖片高斯模糊
    ///圖片高斯模糊
    @MainActor @objc func blurImage() -> UIImage? {
        return img(alpha: 0.1, radius: 10, colorSaturationFactor: 1)
    }
    
    /*
     1.白色,参数:
     透明度 0~1,  0为白,   1为深灰色
     半径:默认30,推荐值 3   半径值越大越模糊 ,值越小越清楚
     色彩饱和度(浓度)因子:  0是黑白灰, 9是浓彩色, 1是原色  默认1.8
     “彩度”，英文是称Saturation，即饱和度。将无彩色的黑白灰定为0，最鲜艳定为9s，这样大致分成十阶段，让数值和人的感官直觉一致。
     */
    @MainActor func img(alpha:CGFloat,
                        radius:CGFloat,
                        colorSaturationFactor:CGFloat) -> UIImage? {
        let tintColor = UIColor(white: 1, alpha: alpha)
        return imgBluredWithRadius(blurRadius: radius, tintColor: tintColor, saturationDeltaFactor: colorSaturationFactor, maskImage: nil)
    }
    
    private static let sharedCIContext = CIContext(options: nil)
    
    @MainActor func imgBluredWithRadius(blurRadius:CGFloat,
                                        tintColor:UIColor?,
                                        saturationDeltaFactor:CGFloat,
                                        maskImage:UIImage?) -> UIImage? {
        // 1. 安全校验：确保图片尺寸有效且包含 CGImage
        guard size.width > 0 && size.height > 0, let cgImage = self.cgImage else {
            return nil
        }
        
        let imageRect = CGRect(origin: .zero, size: size)
        let hasBlur = blurRadius > .ulpOfOne
        let hasSaturationChange = abs(saturationDeltaFactor - 1.0) > .ulpOfOne
        
        var effectCGImage: CGImage? = nil
        
        // 2. 核心优化：使用 CoreImage 的经典 KVC 方式处理滤镜 (向下兼容性极佳)
        if hasBlur || hasSaturationChange {
            var ciImage = CIImage(cgImage: cgImage)
            
            // 模糊处理
            if hasBlur {
                // clampedToExtent 防止图片边缘在模糊时出现透明黑边
                ciImage = ciImage.clampedToExtent()
                
                // 使用字符串名称初始化滤镜，兼容所有 iOS 版本
                if let blurFilter = CIFilter(name: "CIGaussianBlur") {
                    blurFilter.setValue(ciImage, forKey: kCIInputImageKey)
                    blurFilter.setValue(blurRadius, forKey: kCIInputRadiusKey)
                    ciImage = blurFilter.outputImage ?? ciImage
                }
            }
            
            // 饱和度处理
            if hasSaturationChange {
                if let colorFilter = CIFilter(name: "CIColorControls") {
                    colorFilter.setValue(ciImage, forKey: kCIInputImageKey)
                    colorFilter.setValue(saturationDeltaFactor, forKey: kCIInputSaturationKey)
                    ciImage = colorFilter.outputImage ?? ciImage
                }
            }
            
            // 将处理后的图像裁剪回原始尺寸，并渲染成 CGImage
            ciImage = ciImage.cropped(to: CGRect(origin: .zero, size: size))
            effectCGImage = Self.sharedCIContext.createCGImage(ciImage, from: ciImage.extent)
        }
        
        // 3. 现代绘制 API：使用 UIGraphicsImageRenderer 进行最终的图层合成
        let format = UIGraphicsImageRendererFormat()
        format.scale = self.scale
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        
        return renderer.image { context in
            let cgContext = context.cgContext
            
            // 翻转 CoreGraphics 坐标系（因为 CG 和 UIKit 坐标系的 Y 轴是相反的）
            cgContext.scaleBy(x: 1.0, y: -1.0)
            cgContext.translateBy(x: 0, y: -size.height)
            
            // 底层：绘制原始图片
            cgContext.draw(cgImage, in: imageRect)
            
            // 中层：如果应用了效果，根据 mask 绘制特效图片
            if let effectCGImage = effectCGImage {
                cgContext.saveGState()
                if let maskCGImage = maskImage?.cgImage {
                    // 应用遮罩裁剪
                    cgContext.clip(to: imageRect, mask: maskCGImage)
                }
                cgContext.draw(effectCGImage, in: imageRect)
                cgContext.restoreGState()
            }
            
            // 顶层：覆盖颜色 (TintColor)
            if let tintColor = tintColor {
                cgContext.saveGState()
                cgContext.setFillColor(tintColor.cgColor)
                cgContext.fill(imageRect)
                cgContext.restoreGState()
            }
        }
    }
    
    //MARK: 加水印
    ///加水印
    @objc func watermark(title:String,
                         font:UIFont = UIFont.systemFont(ofSize: 23),
                         color:UIColor? = nil) -> UIImage {
        
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = self.scale
        let renderer = UIGraphicsImageRenderer(size: self.size, format: format)
        
        let textColor = color ?? (self.imageMostColor() ?? .white)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor
        ]
        
        return renderer.image { context in
            self.draw(in: CGRect(origin: .zero, size: self.size))
            
            // 此处保留了你原本倾斜绘制水印的逻辑
            let ctx = context.cgContext
            let viewWidth = self.size.width
            let viewHeight = self.size.height
            
            ctx.saveGState()
            ctx.translateBy(x: viewWidth / 2, y: viewHeight / 2)
            ctx.rotate(by: .pi / 3)
            ctx.translateBy(x: -viewWidth / 2, y: -viewHeight / 2)
            
            let textSize = title.nsString.size(withAttributes: attributes)
            let diagonal = hypot(viewWidth, viewHeight)
            let startX = -(diagonal - viewWidth) / 2
            let startY = -(diagonal - viewHeight) / 2
            
            let cols = Int(diagonal / (textSize.width + 30)) + 1
            let rows = Int(diagonal / (textSize.height + 50)) + 1
            
            for row in 0..<rows {
                for col in 0..<cols {
                    let x = startX + CGFloat(col) * (textSize.width + 30)
                    let y = startY + CGFloat(row) * (textSize.height + 50)
                    title.nsString.draw(at: CGPoint(x: x, y: y), withAttributes: attributes)
                }
            }
            ctx.restoreGState()
        }
    }
    
    func imageScale(scaleSize:CGFloat) -> UIImage {
        guard scaleSize.isFinite, scaleSize > 0,
              size.width.isFinite, size.height.isFinite,
              size.width > 0, size.height > 0 else { return self }
        let targetSize = CGSize(width: size.width * scaleSize, height: size.height * scaleSize)
        let rendererScale = self.scale.isFinite && self.scale > 0 ? self.scale : 1
        guard let pixelCount = ptCheckedImagePixelCount(size: targetSize, scale: rendererScale),
              pixelCount <= ptMaximumImageByteCount / 4 else { return self }
        let format = UIGraphicsImageRendererFormat()
        format.scale = rendererScale
        format.opaque = false
        return UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
            self.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }
    
    func imageMask(text:NSString,
                   point:CGPoint,
                   attributed:NSDictionary) -> UIImage {
        guard ptCheckedImagePixelCount(size: size, scale: self.scale > 0 ? self.scale : 1) != nil else {
            return self
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = self.scale.isFinite && self.scale > 0 ? self.scale : 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            self.draw(in: CGRect(origin: .zero, size: size))
            let attributes = attributed as? [NSAttributedString.Key: Any] ?? [:]
            text.draw(at: point, withAttributes: attributes)
        }
    }
    
    func imageMask(maskImage:UIImage,
                   maskRect:CGRect) -> UIImage {
        guard ptCheckedImagePixelCount(size: size, scale: self.scale > 0 ? self.scale : 1) != nil else {
            return self
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = self.scale.isFinite && self.scale > 0 ? self.scale : 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            self.draw(in: CGRect(origin: .zero, size: size))
            maskImage.draw(in: maskRect)
        }
    }
    
    //MARK: 獲取圖片中大部分占有的顏色
    ///獲取圖片中大部分占有的顏色
    @objc func imageMostColor() -> UIColor? {
        guard let ciImage = CIImage(image: self) ?? self.ciImage else { return nil }
        guard let filter = CIFilter(name: "CIAreaAverage") else { return nil }
        
        filter.setValue(ciImage, forKey: kCIInputImageKey)
        filter.setValue(CIVector(cgRect: ciImage.extent), forKey: kCIInputExtentKey)
        
        guard let outputImage = filter.outputImage else { return nil }
        
        var bitmap = [UInt8](repeating: 0, count: 4)
        let context = CIContext(options: [.workingColorSpace: kCFNull as Any])
        
        context.render(outputImage,
                       toBitmap: &bitmap,
                       rowBytes: 4,
                       bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                       format: .RGBA8,
                       colorSpace: nil)
        
        return UIColor(red: CGFloat(bitmap[0]) / 255.0,
                       green: CGFloat(bitmap[1]) / 255.0,
                       blue: CGFloat(bitmap[2]) / 255.0,
                       alpha: CGFloat(bitmap[3]) / 255.0)
    }
    
    //MARK: 獲取圖片中某個像素點的顏色
    ///獲取圖片中某個像素點的顏色
    func getImagePointColor(point: CGPoint) -> UIColor {
        guard point.x.isFinite, point.y.isFinite,
              size.width.isFinite, size.height.isFinite,
              size.width > 0, size.height > 0,
              point.x >= 0, point.y >= 0,
              point.x < size.width, point.y < size.height,
              let context = getImageContext(),
              let data = context.data else {
            return .clear
        }

        let width = context.width
        let height = context.height
        guard width > 0, height > 0, context.bytesPerRow >= width * 4 else { return .clear }

        let normalizedX = min(max(point.x / size.width, 0), 1)
        let normalizedY = min(max(point.y / size.height, 0), 1)
        let pixelX = min(max(Int((normalizedX * CGFloat(width - 1)).rounded()), 0), width - 1)
        // CGContext's backing store is bottom-up while UIImage points are
        // top-down.  Quantize using the actual bitmap dimensions, not points.
        let pixelYFromTop = min(max(Int((normalizedY * CGFloat(height - 1)).rounded()), 0), height - 1)
        let pixelY = height - 1 - pixelYFromTop
        let offset = pixelY * context.bytesPerRow + pixelX * 4
        let bytes = data.assumingMemoryBound(to: UInt8.self)
        let first = bytes.advanced(by: offset)

        let alphaInfo = context.alphaInfo
        let isFirstAlpha = alphaInfo == .first || alphaInfo == .premultipliedFirst || alphaInfo == .noneSkipFirst
        let isPremultiplied = alphaInfo == .premultipliedFirst || alphaInfo == .premultipliedLast
        let alphaByte = alphaInfo == .none || alphaInfo == .noneSkipFirst || alphaInfo == .noneSkipLast
            ? UInt8.max
            : (isFirstAlpha ? first.pointee : first.advanced(by: 3).pointee)
        let redByte = isFirstAlpha ? first.advanced(by: 1).pointee : first.pointee
        let greenByte = isFirstAlpha ? first.advanced(by: 2).pointee : first.advanced(by: 1).pointee
        let blueByte = isFirstAlpha ? first.advanced(by: 3).pointee : first.advanced(by: 2).pointee

        let alpha = CGFloat(alphaByte) / 255
        let red = isPremultiplied && alpha > 0
            ? min(CGFloat(redByte) / 255 / alpha, 1)
            : CGFloat(redByte) / 255
        let green = isPremultiplied && alpha > 0
            ? min(CGFloat(greenByte) / 255 / alpha, 1)
            : CGFloat(greenByte) / 255
        let blue = isPremultiplied && alpha > 0
            ? min(CGFloat(blueByte) / 255 / alpha, 1)
            : CGFloat(blueByte) / 255
        return UIColor(red: red, green: green, blue: blue, alpha: alpha)
    }

    func getImageContext() -> CGContext? {
        guard size.width.isFinite, size.height.isFinite,
              size.width > 0, size.height > 0 else { return nil }

        // Render through UIImage so scale and orientation are respected before
        // exposing a raw pixel buffer to callers.
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let rendered = renderer.image { _ in
            self.draw(in: CGRect(origin: .zero, size: self.size))
        }
        guard let currentImage = rendered.cgImage else { return nil }

        let bitmapInfo = CGBitmapInfo.byteOrderDefault.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        
        guard let context = CGContext(data: nil,
                                      width: currentImage.width,
                                      height: currentImage.height,
                                      bitsPerComponent: 8,
                                      bytesPerRow: currentImage.width * 4,
                                      space: colorSpace,
                                      bitmapInfo: bitmapInfo) else {
            return nil
        }
        
        let drawRect = CGRect(x: 0, y: 0, width: currentImage.width, height: currentImage.height)
        context.draw(currentImage, in: drawRect)
        return context
    }
    
    //MARK: 把圖片換成圓形
    ///把圖片換成圓形
    @objc func circularImage() -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = self.scale
        let renderer = UIGraphicsImageRenderer(size: self.size, format: format)
        
        return renderer.image { context in
            let rect = CGRect(origin: .zero, size: self.size)
            UIBezierPath(ovalIn: rect).addClip()
            self.draw(in: rect)
        }
    }
    
    //MARK: 判斷一個圖片是否大於或者小於某個尺寸
    ///判斷一個圖片是否大於或者小於某個尺寸
    @objc func checkImage(smallerThan:Bool = false,checkSize:CGSize) -> Bool {
        if smallerThan {
            return self.size.width < checkSize.width && self.size.height < checkSize.height
        } else {
            return self.size.width > checkSize.width || self.size.height > checkSize.height
        }
    }
    
    //MARK: 判断 UIImage 的图片数据大小是否大于某个值（以字节为单位）
    ///判断 UIImage 的图片数据大小是否大于某个值（以字节为单位）
    @objc func checkImageSizeLargerThan(byteSize: Int) -> Bool {
        // 将 UIImage 转换为 JPEG 格式的图片数据
        // 检查图片数据的字节大小是否大于指定值
        return self.bytesSize > byteSize // 如果转换失败，则默认为大小不超过指定值
    }
    
    //MARK: 保存圖片為JPEG,並且返回鏈接
    ///保存圖片為JPEG,並且返回鏈接
    func saveImageAsJPEG(completion: @escaping (URL?) -> Void) {
        if let data = self.jpegData(compressionQuality: 1.0) {
            let tempDirectory = FileManager.default.temporaryDirectory
            let fileName = UUID().uuidString + ".jpg"
            let fileURL = tempDirectory.appendingPathComponent(fileName)

            do {
                try data.write(to: fileURL)
                completion(fileURL)
            } catch {
                PTNSLogConsole("Error saving image: \(error)")
                completion(nil)
            }
        } else {
            completion(nil)
        }
    }

    //MARK: 保存圖片為PNG,並且返回鏈接
    ///保存圖片為PNG,並且返回鏈接
    func saveImageAsPNG(completion: @escaping (URL?) -> Void) {

        if let data = self.pngData() {
            let tempDirectory = FileManager.default.temporaryDirectory
            let fileName = UUID().uuidString + ".png"
            let fileURL = tempDirectory.appendingPathComponent(fileName)

            do {
                try data.write(to: fileURL)
                completion(fileURL)
            } catch {
                PTNSLogConsole("Error saving image: \(error)")
                completion(nil)
            }
        } else {
            completion(nil)
        }
    }
    
    /// 使用vImage对图像进行高斯模糊处理
    static func applyGaussianBlur(to image: UIImage, withRadius radius: Float) -> UIImage? {
        guard let cgImage = image.cgImage,
              radius.isFinite, radius >= 0,
              cgImage.width > 0, cgImage.height > 0,
              cgImage.width <= 16_384, cgImage.height <= 16_384 else { return nil }

        guard let pixelCount = ptCheckedImagePixelCount(size: CGSize(width: cgImage.width,
                                                                     height: cgImage.height),
                                                        scale: 1),
              pixelCount <= ptMaximumImageByteCount / 4 else { return nil }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        var format = vImage_CGImageFormat(
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            colorSpace: Unmanaged.passUnretained(colorSpace),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
            version: 0,
            decode: nil,
            renderingIntent: .defaultIntent
        )
        // 创建vImage缓冲区
        var sourceBuffer = vImage_Buffer()
        var error = vImageBuffer_InitWithCGImage(&sourceBuffer, &format, nil, cgImage, vImage_Flags(kvImageNoFlags))
        guard error == kvImageNoError else { return nil }

        let sourceByteCountResult = Int64(sourceBuffer.rowBytes).multipliedReportingOverflow(by: Int64(sourceBuffer.height))
        guard !sourceByteCountResult.overflow,
              sourceByteCountResult.partialValue > 0,
              sourceByteCountResult.partialValue <= ptMaximumImageByteCount else {
            free(sourceBuffer.data)
            return nil
        }

        // 创建目标缓冲区
        var destinationBuffer = vImage_Buffer()
        let destinationByteCount = Int(sourceBuffer.rowBytes).multipliedReportingOverflow(by: Int(sourceBuffer.height))
        guard !destinationByteCount.overflow, destinationByteCount.partialValue > 0,
              destinationByteCount.partialValue <= 64 * 1024 * 1024 else {
            free(sourceBuffer.data)
            return nil
        }
        destinationBuffer.data = malloc(destinationByteCount.partialValue)
        destinationBuffer.width = sourceBuffer.width
        destinationBuffer.height = sourceBuffer.height
        destinationBuffer.rowBytes = sourceBuffer.rowBytes
        guard destinationBuffer.data != nil else {
            free(sourceBuffer.data)
            return nil
        }
        // 卷积核大小
        let roundedRadius = Int(min(radius.rounded(.up), Float(1_023)))
        let kernelSize = UInt32(max(3, min(1_023, roundedRadius | 1)))
        // 应用高斯模糊
        error = vImageTentConvolve_ARGB8888(&sourceBuffer,
                                            &destinationBuffer,
                                            nil,
                                            0, 0,
                                            kernelSize, kernelSize,
                                            nil,
                                            vImage_Flags(kvImageEdgeExtend))
        guard error == kvImageNoError else {
            free(sourceBuffer.data)
            free(destinationBuffer.data)
            return nil
        }
        // 从vImage缓冲区创建新的CGImage
        guard let blurredImage = vImageCreateCGImageFromBuffer(&destinationBuffer,
                                                               &format,
                                                               nil,
                                                               nil,
                                                               vImage_Flags(kvImageNoFlags),
                                                               &error),
              error == kvImageNoError else {
            free(sourceBuffer.data)
            free(destinationBuffer.data)
            return nil
        }
        // vImage transfers destination ownership to the created CGImage.
        free(sourceBuffer.data)
        // 从CGImage创建UIImage
        return UIImage(cgImage: blurredImage.takeRetainedValue())
    }
    
    static func gradient(colors: [UIColor],
                         size: CGSize,
                         direction: Imagegradien) -> UIImage? {
            
        guard !colors.isEmpty,
              size.width > 0,
              size.height > 0 else {
            return nil
        }
        
        let renderer = UIGraphicsImageRenderer(size: size)
        
        return renderer.image { context in
            let gradientLayer = CAGradientLayer()
            gradientLayer.frame = CGRect(origin: .zero, size: size)
            gradientLayer.colors = colors.map(\.cgColor)
            
            switch direction {
            case .LeftToRight:
                gradientLayer.startPoint = CGPoint(x: 0, y: 0.5)
                gradientLayer.endPoint = CGPoint(x: 1, y: 0.5)
                
            case .TopToBottom:
                gradientLayer.startPoint = CGPoint(x: 0.5, y: 0)
                gradientLayer.endPoint = CGPoint(x: 0.5, y: 1)
                
            case .RightToLeft:
                gradientLayer.startPoint = CGPoint(x: 1, y: 0.5)
                gradientLayer.endPoint = CGPoint(x: 0, y: 0.5)
                
            case .BottomToTop:
                gradientLayer.startPoint = CGPoint(x: 0.5, y: 1)
                gradientLayer.endPoint = CGPoint(x: 0.5, y: 0)
            }
            
            gradientLayer.render(in: context.cgContext)
        }
    }
    
    /// - Returns: Base 64 encoded PNG data of the image as a String.
    func pngBase64String() -> String? {
        return pngData()?.base64EncodedString()
    }
    
    /// UIImage with rounded corners.
    ///
    /// - Parameters:
    ///   - radius: corner radius (optional), resulting image will be round if unspecified.
    /// - Returns: UIImage with all corners rounded.
    func withRoundedCorners(radius: CGFloat? = nil) -> UIImage? {
        guard ptCheckedImagePixelCount(size: size, scale: scale.isFinite && scale > 0 ? scale : 1) != nil else {
            return nil
        }
        let maxRadius = min(size.width, size.height) / 2
        let cornerRadius: CGFloat = if let radius, radius > 0, radius <= maxRadius {
            radius
        } else {
            maxRadius
        }

        let actions = {
            let rect = CGRect(origin: .zero, size: self.size)
            UIBezierPath(roundedRect: rect, cornerRadius: cornerRadius).addClip()
            self.draw(in: rect)
        }

        let format = UIGraphicsImageRendererFormat()
        format.scale = scale.isFinite && scale > 0 ? scale : 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            actions()
        }
    }
}

public extension PTPOP where Base: UIImage {
    //MARK: 设置图片的圆角
    ///设置图片的圆角
    /// - Parameters:
    ///   - radius: 圆角大小 (默认:3.0,图片大小)
    ///   - corners: 切圆角的方式
    ///   - imageSize: 图片的大小
    /// - Returns: 剪切后的图片
    @MainActor func isRoundCorner(radius: CGFloat = 3,
                       byRoundingCorners corners: UIRectCorner = .allCorners,
                       imageSize: CGSize?) -> UIImage? {
        let weakSize = imageSize ?? base.size
        let rect = CGRect(origin: CGPoint(x: 0, y: 0), size: weakSize)
        guard weakSize.width.isFinite, weakSize.height.isFinite,
              weakSize.width > 0, weakSize.height > 0,
              radius.isFinite, radius >= 0,
              ptCheckedImagePixelCount(size: weakSize,
                                       scale: base.scale.isFinite && base.scale > 0 ? base.scale : 1) != nil else {
            return nil
        }
        let boundedRadius = min(radius, min(weakSize.width, weakSize.height) / 2)
        let format = UIGraphicsImageRendererFormat()
        format.scale = base.scale.isFinite && base.scale > 0 ? base.scale : 1
        return UIGraphicsImageRenderer(size: weakSize, format: format).image { context in
            let path = UIBezierPath(roundedRect: rect,
                                    byRoundingCorners: corners,
                                    cornerRadii: CGSize(width: boundedRadius, height: boundedRadius))
            path.addClip()
            base.draw(in: rect)
            context.cgContext.addPath(path.cgPath)
            context.cgContext.drawPath(using: .stroke)
        }
    }
    
    //MARK: 获取视频的第一帧
    ///获取视频的第一帧
    /// - Parameters:
    ///   - videoUrl: 视频 url
    ///   - maximumSize: 图片的最大尺寸
    ///   - closure:
    /// - Returns: 视频的第一帧
    static func getVideoFirstImage(videoUrl: String,
                                   maximumSize: CGSize = CGSize(width: 1000, height: 1000),
                                   closure: @escaping @MainActor @Sendable (UIImage?) -> Void) {
        guard let url = URL(string: videoUrl) else {
            Task { @MainActor in closure(nil) }
            return
        }
        PTVideoThumbnailService.image(for: url,
                                      maximumSize: maximumSize,
                                      completion: closure)
    }
        
    //MARK: 设置图片透明度
    ///设置图片透明度
    /// - Parameters:
    ///  - alpha: 透明度
    /// - Returns: newImage
    func imageByApplayingAlpha(_ alpha: CGFloat) -> UIImage {
        guard alpha.isFinite,
              ptCheckedImagePixelCount(size: base.size,
                                       scale: base.scale.isFinite && base.scale > 0 ? base.scale : 1) != nil else {
            return base
        }
        let area = CGRect(origin: .zero, size: base.size)
        let format = UIGraphicsImageRendererFormat()
        format.scale = base.scale.isFinite && base.scale > 0 ? base.scale : 1
        return UIGraphicsImageRenderer(size: base.size, format: format).image { context in
            context.cgContext.saveGState()
            context.cgContext.setBlendMode(.multiply)
            context.cgContext.setAlpha(max(0, min(alpha, 1)))
            base.draw(in: area)
            context.cgContext.restoreGState()
        }
    }
    
    //MARK: 更改图片颜色
    ///更改图片颜色
    /// - Parameters:
    ///   - color: 图片颜色
    ///   - blendMode: 模式
    /// - Returns: 返回更改后的图片颜色
    func tint(color: UIColor,
              blendMode: CGBlendMode = .destinationIn) -> UIImage? {
        /**
         有时我们的App需要能切换不同的主题和场景，希望图片能动态的改变颜色以配合对应场景的色调。虽然我们可以根据不同主题事先创建不同颜色的图片供调用，但既然用的图片素材都一样，还一个个转换显得太麻烦，而且不便于维护。使用blendMode变可以满足这个需求。
         */
        let drawRect = CGRect(x: 0, y: 0, width: base.size.width, height: base.size.height)
        guard ptCheckedImagePixelCount(size: base.size,
                                       scale: base.scale.isFinite && base.scale > 0 ? base.scale : 1) != nil else {
            return nil
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = base.scale.isFinite && base.scale > 0 ? base.scale : 1
        return UIGraphicsImageRenderer(size: base.size, format: format).image { context in
            color.setFill()
            context.fill(drawRect)
            base.draw(in: drawRect, blendMode: blendMode, alpha: 1.0)
        }
    }
    
    static func getAssetURL(from localIdentifier: String, completion: @escaping (URL?) -> Void) {
        let result = PHAsset.fetchAssets(withLocalIdentifiers: [localIdentifier], options: nil)
        guard let asset = result.firstObject else {
            completion(nil)
            return
        }

        let options = PHContentEditingInputRequestOptions()
        options.isNetworkAccessAllowed = true // 允許從 iCloud 下載

        asset.requestContentEditingInput(with: options) { input, _ in
            completion(input?.fullSizeImageURL)
        }
    }
    
    
    /// 加马赛克
    @MainActor func mosaicImage(targetDisplayWidth: CGFloat? = nil) -> UIImage? {
        guard let cgImage = base.cgImage else {
            return nil
        }
        
        // English: Keep the pixelation scale in the source image domain; display width is optional.
        // Español: Mantiene la escala de pixelado en el dominio de píxeles de origen; el ancho mostrado es opcional.
        // 中文：像素化强度基于源图像像素域计算，显示宽度只作为可选输入，避免绑定主屏幕。
        let displayWidth = max(targetDisplayWidth ?? base.size.width, 1)
        let sourceWidth = CGFloat(cgImage.width)
        let scale = max(1, 8 * sourceWidth / displayWidth)
        let currCiImage = CIImage(cgImage: cgImage)
        let filter = CIFilter(name: "CIPixellate")
        filter?.setValue(currCiImage, forKey: kCIInputImageKey)
        filter?.setValue(scale, forKey: kCIInputScaleKey)
        guard let outputImage = filter?.outputImage else { return nil }
        
        let context = CIContext()
        
        if let cgImage = context.createCGImage(outputImage, from: CGRect(origin: .zero, size: base.size)) {
            return UIImage(cgImage: cgImage)
        } else {
            return nil
        }
    }

    func toCIImage() -> CIImage? {
        var ciImage = base.ciImage
        if ciImage == nil, let cgImage = base.cgImage {
            ciImage = CIImage(cgImage: cgImage)
        }
        return ciImage
    }

    func blurImage(level: CGFloat) -> UIImage? {
        guard let ciImage = toCIImage() else {
            return nil
        }
        guard let filter = CIFilter(name: "CIGaussianBlur") else { return nil }
                
        filter.setValue(ciImage, forKey: kCIInputImageKey)
        filter.setValue(level, forKey: kCIInputRadiusKey)
        
        guard let outputImage = filter.outputImage else { return nil }
        
        let context = CIContext(options: nil)
        guard let cgImage = context.createCGImage(outputImage, from: ciImage.extent) else { return nil }
        
        return UIImage(cgImage: cgImage, scale: base.scale, orientation: base.imageOrientation)
    }
    
    func clipImage(angle: CGFloat, editRect: CGRect, isCircle: Bool) -> UIImage {
        guard angle.isFinite,
              editRect.origin.x.isFinite, editRect.origin.y.isFinite,
              editRect.width.isFinite, editRect.height.isFinite,
              editRect.width > 0, editRect.height > 0,
              editRect.width <= 16_384, editRect.height <= 16_384 else {
            return base
        }
        var normalizedAngle = angle.truncatingRemainder(dividingBy: 360).rounded()
        if normalizedAngle > 0 { normalizedAngle -= 360 }
        let a = Int(normalizedAngle)
        var newImage: UIImage = base
        if a == -90 {
            newImage = rotate(orientation: .left)
        } else if a == -180 {
            newImage = rotate(orientation: .down)
        } else if a == -270 {
            newImage = rotate(orientation: .right)
        }
        let imageBounds = CGRect(origin: .zero, size: newImage.size)
        let clippedRect = editRect.intersection(imageBounds)
        guard !clippedRect.isNull,
              clippedRect.width.isFinite, clippedRect.height.isFinite,
              clippedRect.width > 0, clippedRect.height > 0,
              ptCheckedImagePixelCount(size: clippedRect.size,
                                       scale: newImage.scale > 0 ? newImage.scale : 1) != nil else {
            return newImage
        }
        guard clippedRect.size != newImage.size || isCircle else {
            return newImage
        }
        
        let origin = CGPoint(x: -clippedRect.minX, y: -clippedRect.minY)
        
        let renderScale = newImage.scale.isFinite && newImage.scale > 0 ? newImage.scale : 1
        let temp = UIGraphicsImageRenderer.pt.renderImage(size: clippedRect.size) { format in
            format.scale = renderScale
        } imageActions: { context in
            if isCircle {
                context.addEllipse(in: CGRect(origin: .zero, size: editRect.size))
                context.clip()
            }
            newImage.draw(at: origin)
        }
        
        guard let cgi = temp.cgImage else { return temp }
        
        let clipImage = UIImage(cgImage: cgi, scale: newImage.scale, orientation: .up)
        return clipImage
    }

    /// 旋转方向
    func rotate(orientation: UIImage.Orientation) -> UIImage {
        guard let imagRef = base.cgImage else {
            return base
        }
        let rect = CGRect(origin: .zero, size: CGSize(width: CGFloat(imagRef.width), height: CGFloat(imagRef.height)))
        
        var bnds = rect
        
        var transform = CGAffineTransform.identity
        
        switch orientation {
        case .up:
            return base
        case .upMirrored:
            transform = transform.translatedBy(x: rect.width, y: 0)
            transform = transform.scaledBy(x: -1, y: 1)
        case .down:
            transform = transform.translatedBy(x: rect.width, y: rect.height)
            transform = transform.rotated(by: .pi)
        case .downMirrored:
            transform = transform.translatedBy(x: 0, y: rect.height)
            transform = transform.scaledBy(x: 1, y: -1)
        case .left:
            bnds = swapRectWidthAndHeight(bnds)
            transform = transform.translatedBy(x: 0, y: rect.width)
            transform = transform.rotated(by: CGFloat.pi * 3 / 2)
        case .leftMirrored:
            bnds = swapRectWidthAndHeight(bnds)
            transform = transform.translatedBy(x: rect.height, y: rect.width)
            transform = transform.scaledBy(x: -1, y: 1)
            transform = transform.rotated(by: CGFloat.pi * 3 / 2)
        case .right:
            bnds = swapRectWidthAndHeight(bnds)
            transform = transform.translatedBy(x: rect.height, y: 0)
            transform = transform.rotated(by: CGFloat.pi / 2)
        case .rightMirrored:
            bnds = swapRectWidthAndHeight(bnds)
            transform = transform.scaledBy(x: -1, y: 1)
            transform = transform.rotated(by: CGFloat.pi / 2)
        @unknown default:
            return base
        }
        
        guard ptCheckedImagePixelCount(size: bnds.size,
                                       scale: base.scale > 0 ? base.scale : 1) != nil else {
            return base
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = base.scale.isFinite && base.scale > 0 ? base.scale : 1
        return UIGraphicsImageRenderer(size: bnds.size, format: format).image { context in
            switch orientation {
            case .left, .leftMirrored, .right, .rightMirrored:
                context.cgContext.scaleBy(x: -1, y: 1)
                context.cgContext.translateBy(x: -rect.height, y: 0)
            default:
                context.cgContext.scaleBy(x: 1, y: -1)
                context.cgContext.translateBy(x: 0, y: -rect.height)
            }
            context.cgContext.concatenate(transform)
            context.cgContext.draw(imagRef, in: rect)
        }
    }

    func swapRectWidthAndHeight(_ rect: CGRect) -> CGRect {
        var r = rect
        r.size.width = rect.height
        r.size.height = rect.width
        return r
    }

    func fixOrientation() -> UIImage {
        guard base.imageOrientation != .up,
              base.cgImage != nil,
              let pixelCount = ptCheckedImagePixelCount(size: base.size,
                                                        scale: base.scale.isFinite && base.scale > 0 ? base.scale : 1),
              pixelCount > 0 else {
            return base
        }

        let scale = base.scale.isFinite && base.scale > 0 ? base.scale : 1
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        return UIGraphicsImageRenderer(size: base.size, format: format).image { _ in
            base.draw(in: CGRect(origin: .zero, size: base.size))
        }
    }

    /// Resize image. Processing speed is better than resize(:) method
    /// - Parameters:
    ///   - size: Dest size of the image
    ///   - scale: The scale factor of the image
    func resize_vI(_ size: CGSize, scale: CGFloat? = nil) -> UIImage? {
        guard let cgImage = base.cgImage else { return nil }

        guard let dimensions = ptCheckedImagePixelDimensions(size: size, scale: 1),
              let layout = ptCheckedImageBufferLayout(width: dimensions.width,
                                                       height: dimensions.height) else {
            return nil
        }

        var format = vImage_CGImageFormat(bitsPerComponent: 8,
                                          bitsPerPixel: 32,
                                          colorSpace: nil,
                                          bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue),
                                          version: 0,
                                          decode: nil,
                                          renderingIntent: .defaultIntent)
        
        var sourceBuffer = vImage_Buffer()
        defer {
            sourceBuffer.free()
        }
        
        var error = vImageBuffer_InitWithCGImage(&sourceBuffer, &format, nil, cgImage, numericCast(kvImageNoFlags))
        guard error == kvImageNoError else { return nil }
        
        let destData = UnsafeMutablePointer<UInt8>.allocate(capacity: layout.byteCount)
        destData.initialize(repeating: 0, count: layout.byteCount)
        var ownsDestinationBuffer = true
        defer {
            if ownsDestinationBuffer {
                destData.deallocate()
            }
        }
        var destBuffer = vImage_Buffer(data: destData,
                                       height: vImagePixelCount(dimensions.height),
                                       width: vImagePixelCount(dimensions.width),
                                       rowBytes: layout.bytesPerRow)
        
        // scale the image
        error = vImageScale_ARGB8888(&sourceBuffer, &destBuffer, nil, numericCast(kvImageHighQualityResampling))
        guard error == kvImageNoError else { return nil }
        
        // create a CGImage from vImage_Buffer
        guard let destCGImage = vImageCreateCGImageFromBuffer(&destBuffer, &format, nil, nil, numericCast(kvImageNoFlags), &error)?.takeRetainedValue() else { return nil }
        guard error == kvImageNoError else { return nil }
        // With a nil data provider vImage owns the destination buffer after a
        // successful image creation.  Do not free it a second time.
        ownsDestinationBuffer = false

        // create a UIImage
        let outputScale = scale.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
            ?? (base.scale.isFinite && base.scale > 0 ? base.scale : 1)
        return UIImage(cgImage: destCGImage, scale: outputScale, orientation: .up)
    }


    func hasAlphaChannel() -> Bool {
        guard let info = base.cgImage?.alphaInfo else {
            return false
        }
        
        return info == .first || info == .last || info == .premultipliedFirst || info == .premultipliedLast
    }

    @MainActor
    static func animateGifImage(data: Data,
                                configuration: PTGIFDecodeConfiguration = .default) -> UIImage? {
        // English: Decode one frame at a time so ImageIO does not eagerly retain every decoded frame.
        // Español: Decodifica un fotograma cada vez para que ImageIO no retenga todos los fotogramas de forma anticipada.
        // 中文：逐帧解码，避免 ImageIO 提前长期持有所有已解码帧。
        let info: [String: Any] = [
            kCGImageSourceShouldCache as String: false,
            kCGImageSourceShouldCacheImmediately as String: false,
            kCGImageSourceTypeIdentifierHint as String: UTType.gif
        ]

        guard let imageSource = CGImageSourceCreateWithData(data as CFData, info as CFDictionary) else {
            return nil
        }

        var frameCount = CGImageSourceGetCount(imageSource)
        guard frameCount > 1 else {
            guard let imageRef = CGImageSourceCreateImageAtIndex(imageSource, 0, info as CFDictionary),
                  let firstPixelCount = ptCheckedImagePixelCount(size: CGSize(width: imageRef.width,
                                                                               height: imageRef.height),
                                                                 scale: 1),
                  firstPixelCount <= configuration.boundedMaximumTotalPixelBytes / 4 else {
                return nil
            }
            return UIImage(cgImage: imageRef, scale: 1, orientation: .up)
        }

        let maxFrameCount = configuration.boundedMaxFrameCount
        guard maxFrameCount > 0 else { return nil }
        let ratio = CGFloat(max(frameCount, maxFrameCount)) / CGFloat(maxFrameCount)
        frameCount = min(frameCount, maxFrameCount)

        var images = [UIImage]()
        var frameDuration = [Int]()
        var totalPixelBytes: Int64 = 0

        for i in 0..<frameCount {
            let rawIndex = (CGFloat(i) * ratio).rounded(.down)
            guard rawIndex.isFinite,
                  let index = Int(exactly: rawIndex),
                  index >= 0,
                  index < CGImageSourceGetCount(imageSource) else {
                return nil
            }

            let frameImage: UIImage? = autoreleasepool {
                guard let imageRef = CGImageSourceCreateImageAtIndex(imageSource, index, info as CFDictionary) else {
                    return nil
                }

                // Get current animated GIF frame duration
                // Obtiene la duración actual del fotograma GIF animado.
                // 获取当前 GIF 动画帧的显示时长。
                let currFrameDuration = getFrameDuration(from: imageSource, at: index) * Double(min(ratio, 3))
                // Second to ms
                // Convierte los segundos a milisegundos.
                // 将秒转换为毫秒。
                guard currFrameDuration.isFinite, currFrameDuration >= 0 else { return nil }
                let rawMilliseconds = (currFrameDuration * 1_000).rounded(.up)
                let maximumFrameDurationMilliseconds = 60 * 60 * 1_000
                let boundedMilliseconds = min(max(1, rawMilliseconds),
                                              Double(maximumFrameDurationMilliseconds))
                guard boundedMilliseconds.isFinite,
                      let milliseconds = Int(exactly: boundedMilliseconds),
                      milliseconds > 0 else { return nil }
                frameDuration.append(milliseconds)

                guard let pixelCount = ptCheckedImagePixelCount(size: CGSize(width: imageRef.width,
                                                                              height: imageRef.height),
                                                                scale: 1) else { return nil }
                let pixelBytesResult = pixelCount.multipliedReportingOverflow(by: 4)
                guard !pixelBytesResult.overflow, pixelBytesResult.partialValue > 0 else { return nil }
                let pixelBytes = pixelBytesResult.partialValue
                let totalResult = totalPixelBytes.addingReportingOverflow(pixelBytes)
                guard !totalResult.overflow,
                      totalResult.partialValue <= configuration.boundedMaximumTotalPixelBytes else {
                    return nil
                }
                totalPixelBytes = totalResult.partialValue

                return UIImage(cgImage: imageRef, scale: 1, orientation: .up)
            }

            guard let frameImage else {
                return nil
            }
            images.append(frameImage)
        }
        var sum = 0
        for val in frameDuration {
            let (next, overflow) = sum.addingReportingOverflow(val)
            guard !overflow else { return nil }
            sum = next
        }

        let duration: Int = sum

        // 求出每一帧的最大公约数
        let gcd = gcdForArray(frameDuration)
        var frames = [UIImage]()
        var expandedFrameCount = 0
        for value in frameDuration {
            let (next, overflow) = expandedFrameCount.addingReportingOverflow(value / gcd)
            guard !overflow else { return nil }
            expandedFrameCount = next
        }
        guard expandedFrameCount > 0, expandedFrameCount <= 2_000 else {
            return nil
        }

        for i in 0..<frameCount {
            let frameImage = images[i]
            // 每张图片的时长除以最大公约数，得出需要展示的张数
            let count = Int(frameDuration[i] / gcd)

            for _ in 0..<count {
                frames.append(frameImage)
            }
        }

        return .animatedImage(with: frames, duration: TimeInterval(duration) / 1000)
    }

    /// Calculates frame duration at a specific index for a gif from an `imageSource`.
    static func getFrameDuration(from imageSource: CGImageSource, at index: Int) -> TimeInterval {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(imageSource, index, nil)
            as? [String: Any] else { return 0.0 }

        let gifInfo = properties[kCGImagePropertyGIFDictionary as String] as? [String: Any]
        return getFrameDuration(from: gifInfo)
    }
    
    /// Calculates frame duration for a gif frame out of the kCGImagePropertyGIFDictionary dictionary.
    static func getFrameDuration(from gifInfo: [String: Any]?) -> TimeInterval {
        let defaultFrameDuration = 0.1
        guard let gifInfo = gifInfo else { return defaultFrameDuration }
        
        let unclampedDelayTime = gifInfo[kCGImagePropertyGIFUnclampedDelayTime as String] as? NSNumber
        let delayTime = gifInfo[kCGImagePropertyGIFDelayTime as String] as? NSNumber
        let duration = unclampedDelayTime ?? delayTime
        
        guard let frameDuration = duration else {
            return defaultFrameDuration
        }
        let value = frameDuration.doubleValue
        guard value.isFinite, value > 0 else { return defaultFrameDuration }
        return min(max(value, 0.011), 60)
    }

    private static func gcdForArray(_ array: [Int]) -> Int {
        if array.isEmpty {
            return 1
        }

        var gcd = max(0, array[0])

        for val in array {
            gcd = gcdForPair(val, gcd)
        }

        return gcd
    }

    private static func gcdForPair(_ num1: Int?, _ num2: Int?) -> Int {
        guard var num1 = num1, var num2 = num2 else {
            return max(0, num1 ?? (num2 ?? 0))
        }
        num1 = max(0, num1)
        num2 = max(0, num2)
        guard num1 != 0 || num2 != 0 else { return 1 }
        while num2 != 0 {
            let remainder = num1 % num2
            num1 = num2
            num2 = remainder
        }
        return max(1, num1)
    }
}

//MARK: 压缩模式
public enum CompressionMode: Sendable {
    /// 分辨率规则
    private static let resolutionRule: (min: CGFloat, max: CGFloat, low: CGFloat, default: CGFloat, high: CGFloat) = (10, 4096, 512, 1024, 2048)
    /// 数据大小规则
    private static let  dataSizeRule: (min: Int, max: Int, low: Int, default: Int, high: Int) = (1024 * 10, 1024 * 1024 * 20, 1024 * 512, 1024 * 1024 * 2, 1024 * 1024 * 10)
    // 低质量
    case low
    // 中等质量 默认
    case medium
    // 高质量
    case high
    // 自定义(最大分辨率, 最大输出数据大小)
    case other(CGFloat, Int)
    
    fileprivate var maxDataSize: Int {
        switch self {
        case .low:
            return CompressionMode.dataSizeRule.low
        case .medium:
            return CompressionMode.dataSizeRule.default
        case .high:
            return CompressionMode.dataSizeRule.high
        case .other(_, let dataSize):
            if dataSize < CompressionMode.dataSizeRule.min {
                return CompressionMode.dataSizeRule.default
            }
            if dataSize > CompressionMode.dataSizeRule.max {
                return CompressionMode.dataSizeRule.max
            }
            return dataSize
        }
    }
    
    fileprivate func resize(_ size: CGSize) -> CGSize {
        if size.width < CompressionMode.resolutionRule.min || size.height < CompressionMode.resolutionRule.min {
            return size
        }
        let maxResolution = maxSize
        let aspectRatio = max(size.width, size.height) / maxResolution
        if aspectRatio <= 1.0 {
            return size
        } else {
            let resizeWidth = size.width / aspectRatio
            let resizeHeighth = size.height / aspectRatio
            if resizeHeighth < CompressionMode.resolutionRule.min || resizeWidth < CompressionMode.resolutionRule.min {
                return size
            } else {
                return CGSize(width: resizeWidth, height: resizeHeighth)
            }
        }
    }
    
    fileprivate var maxSize: CGFloat {
        switch self {
        case .low:
            return CompressionMode.resolutionRule.low
        case .medium:
            return CompressionMode.resolutionRule.default
        case .high:
            return CompressionMode.resolutionRule.high
        case .other(let size, _):
            if size < CompressionMode.resolutionRule.min {
                return CompressionMode.resolutionRule.default
            }
            if size > CompressionMode.resolutionRule.max {
                return CompressionMode.resolutionRule.max
            }
            return size
        }
    }
}

//MARK: UIImage 压缩相关
public extension PTPOP where Base: UIImage {
    //MARK: 压缩图片
    ///压缩图片
    /// - Parameters:
    ///  - mode: 压缩模式
    /// - Returns: 压缩后Data
    func compress(mode: CompressionMode = .medium) -> Data? {
        resizeIO(resizeSize: mode.resize(base.size))?.pt.compressDataSize(maxSize: mode.maxDataSize)
    }
    
    //MARK: 异步图片压缩
    ///异步图片压缩
    /// - Parameters:
    ///   - mode: 压缩模式
    ///   - queue: 压缩队列
    ///   - complete: 完成回调(压缩后Data, 调整后分辨率)
    func asyncCompress(mode: CompressionMode = .medium,
                       queue: DispatchQueue = DispatchQueue.global(),
                       complete:@escaping @Sendable (Data?, CGSize) -> Void) {
        queue.async {
            let data = resizeIO(resizeSize: mode.resize(base.size))?.pt.compressDataSize(maxSize: mode.maxDataSize)
            PTGCDManager.shared.runOnMain {
                complete(data, mode.resize(base.size))
            }
        }
    }
    
    //MARK: 压缩图片质量
    ///压缩图片质量
    /// - Parameters:
    ///  - maxSize: 最大数据大小
    /// - Returns: 压缩后数据
    func compressDataSizeAsync(maxSize: Int = 1024 * 1024 * 2) async -> Data? {
        return await withCheckedContinuation { continuation in
            PTGCDManager.shared.runOnBackground {
                let compressed = self.base.pt.compressDataSize(maxSize: maxSize)
                continuation.resume(returning: compressed)
            }
        }
    }
    
    func compressDataSize(maxSize: Int = 1024 * 1024 * 2) -> Data? {
        var compression: CGFloat = 1
        guard var data = base.jpegData(compressionQuality: 1) else { return nil }
        if data.count < maxSize {
            return data
        }
        var max: CGFloat = 1
        var min: CGFloat = 0
        var count = 0
        for _ in 0..<6 {
            count = count + 1
            compression = (max + min) / 2
            guard let compressedData = base.jpegData(compressionQuality: compression) else {
                return nil
            }
            data = compressedData
            if CGFloat(data.count) < CGFloat(maxSize) * 0.9 {
                min = compression
            } else if data.count > maxSize {
                max = compression
            } else {
                break
            }
        }
        if data.count < maxSize {
            return data
        }
        return cycleCompressDataSize(maxSize: maxSize)
    }
    
    //MARK: 循环压缩
    ///循环压缩
    /// - Parameter maxSize: 最大数据大小
    /// - Returns: 压缩后数据
    private func cycleCompressDataSize(maxSize: Int) -> Data? {
        guard let oldData = base.jpegData(compressionQuality: 1) else { return nil }
        if oldData.count < maxSize {
            return oldData
        }
        var compress: CGFloat = 0.9
        guard var data = base.jpegData(compressionQuality: compress) else { return nil }
        while data.count > maxSize && compress > 0.01 {
            compress -= 0.02
            guard let compressedData = base.jpegData(compressionQuality: compress) else {
                return data
            }
            data = compressedData
        }
        return data
    }
    
    //MARK: ImageIO 方式调整图片大小 性能很好
    ///ImageIO 方式调整图片大小 性能很好
    /// - Parameters:
    ///  - resizeSize: 图片调整Size
    /// - Returns: 调整后图片
    func resizeIO(resizeSize: CGSize) -> UIImage? {
        let outputScale = base.scale.isFinite && base.scale > 0 ? base.scale : 1
        guard let target = ptCheckedImagePixelDimensions(size: resizeSize, scale: outputScale) else {
            return nil
        }
        if base.size == resizeSize {
            return base
        }
        guard let imageData = base.pngData() else { return nil }
        guard let imageSource = CGImageSourceCreateWithData(imageData as CFData, nil) else { return nil }

        let maxPixelSize = max(target.width, target.height)
        let options = [kCGImageSourceCreateThumbnailWithTransform: true,
                   kCGImageSourceCreateThumbnailFromImageIfAbsent: true,
                              kCGImageSourceThumbnailMaxPixelSize: maxPixelSize] as [CFString : Any]
        
        let resizedImage = CGImageSourceCreateThumbnailAtIndex(imageSource, 0, options as CFDictionary).flatMap {
            UIImage(cgImage: $0, scale: outputScale, orientation: .up)
        }
        return resizedImage
    }
    
    //MARK: CoreGraphics 方式调整图片大小 性能很好
    ///CoreGraphics 方式调整图片大小 性能很好
    /// - Parameters:
    ///  - resizeSize: 图片调整Size
    /// - Returns: 调整后图片
    func resizeCG(resizeSize: CGSize) -> UIImage? {
        let outputScale = base.scale.isFinite && base.scale > 0 ? base.scale : 1
        guard let target = ptCheckedImagePixelDimensions(size: resizeSize, scale: outputScale) else {
            return nil
        }
        if base.size == resizeSize {
            return base
        }
        guard let cgImage = base.cgImage,
              let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil,
                                      width: target.width,
                                      height: target.height,
                                      bitsPerComponent: 8,
                                      bytesPerRow: 0,
                                      space: colorSpace,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: target.width, height: target.height))
        let resizedImage = context.makeImage().flatMap {
            UIImage(cgImage: $0, scale: outputScale, orientation: .up)
        }
        return resizedImage
    }
}

public extension PTPOP where Base: CIImage {
    func toUIImage() -> UIImage? {
        let context = CIContext()
        guard let cgImage = context.createCGImage(base, from: base.extent) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }
}

#endif
