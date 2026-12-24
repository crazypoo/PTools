//
//  Kingfisher+SVG.swift
//  FootballInfomation
//
//  Created by 邓杰豪 on 13/4/23.
//  Copyright © 2023 Football infomation. All rights reserved.
//

import UIKit
import Kingfisher
import PocketSVG

// English: Import the umbrella Core target explicitly for standalone SwiftPM builds.
// Español: Importa explícitamente el target Core para las compilaciones SwiftPM independientes.
// 中文：独立 SwiftPM 编译时，显式导入 Core 聚合 target。
#if SWIFT_PACKAGE
import ptools
#endif

// Convert SVG images from Server to UIImage
public struct SVGProcessor: @preconcurrency ImageProcessor {
    
    // `identifier` should be the same for processors with the same properties/functionality
    // It will be used when storing and retrieving the image to/from cache.
    private let targetWidth: CGFloat
    private let maximumDimension: CGFloat = 4_096
    public var identifier: String { "svgprocessor-\(Int(targetWidth))" }
    public init(size: CGSize) {
        self.targetWidth = min(max(size.width.isFinite ? size.width : 1, 1), maximumDimension)
    }
    
    // Convert input data/image to target image and return it.
    @MainActor public func process(item: ImageProcessItem, 
                        options: KingfisherParsedOptionsInfo) -> UIImage? {
        switch item {
        case .image(let image):
            return image
        case .data(let data):
            guard data.count <= 4 * 1024 * 1024,
                  let svgString = String(data: data, encoding: .utf8) else { return nil }
            let path = SVGBezierPath.paths(fromSVGString: svgString)
            let layer = SVGLayer()
            layer.paths = path
            let originRect = SVGBoundingRectForPaths(layer.paths)
            guard originRect.width.isFinite, originRect.height.isFinite,
                  originRect.width > 0, originRect.height > 0 else { return nil }
            let targetHeight = targetWidth * originRect.height / originRect.width
            guard targetHeight.isFinite, targetHeight > 0, targetHeight <= maximumDimension else { return nil }
            layer.frame = CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight)
            return snapshotImage(for: layer)
        @unknown default:
            return nil
        }
    }
    
    // Get actual image
    @MainActor func snapshotImage(for view: CALayer) -> UIImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: view.bounds.size, format: format).image { context in
            view.render(in: context.cgContext)
        }
    }
}

// For SVG rendering only
public extension UIImageView {
    
    /// Use this function for downloading SVG image from URL
    /// - Parameters:
    ///   - url: SVG image url
    ///   - processor: SVG Image Processor
    ///   - placeholder:
    func svgImage(from url: URL?,
                  processor: SVGProcessor,
                  placeholder:UIImage? = nil) {
        guard let url = url else {
            image = placeholder
            return
        }
        kf.cancelDownloadTask()
        kf.setImage(with: url,
                    placeholder: placeholder,
                    options: [.processor(processor), .forceRefresh]) { result in
            switch result {
            case .success(let value):
                self.image = value.image
            case .failure(let error):
                PTNSLogConsole("Image download fail:\(error.localizedDescription)",levelType: .error,loggerType: .media)
            }
        }
    }
}

public extension UIButton {
    
    /// Use this function for downloading SVG image from URL
    /// - Parameters:
    ///   - url: SVG image url
    ///   - state:
    ///   - processor: SVG Image Processor
    ///   - placeholder:
    func svgImage(from url: URL?,state:UIControl.State, 
                  processor: SVGProcessor,
                  placeholder:UIImage? = nil) {
        guard let url = url else {
            setImage(placeholder, for: state)
            return
        }
        
        kf.cancelDownloadTask()
        kf.setImage(with: url,
                    for: state,
                    placeholder: placeholder,
                    options: [.processor(processor), .forceRefresh]) { result in
            switch result {
            case .success(let value):
                self.setImage(value.image, for: state)
            case .failure(let error):
                PTNSLogConsole("Image download fail:\(error.localizedDescription)",levelType: .error,loggerType: .media)
            }
        }
    }
}
