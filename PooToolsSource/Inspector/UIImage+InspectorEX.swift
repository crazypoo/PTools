//
//  UIImage+PTEX.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 10/13/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit
#if SWIFT_PACKAGE
import PToolsSymbols
#endif
import AVFoundation
import QuartzCore

private enum InspectorResourceResolver {
    static let bundle: Bundle = {
#if SWIFT_PACKAGE
        return .module
#else
        return Bundle(for: Inspector.self)
#endif
    }()

    @MainActor
    static func image(named name: String) -> UIImage? {
        UIImage(named: name, in: bundle, compatibleWith: nil)
            ?? UIImage(named: name)
    }
}

extension UIImage {
    func withOptions(_ imageOptions: UIImage.Option...) -> UIImage {
        withOptions(imageOptions)
    }
    
    func withOptions(_ imageOptions: UIImage.Options) -> UIImage {
        var newImage = self
        
        imageOptions.forEach { option in
            switch option {
            case let .renderingMode(renderingMode):
                newImage = newImage.withRenderingMode(renderingMode)
                
            case let .tintColor(tintColor, renderingMode):
                newImage = newImage.withTintColor(tintColor, renderingMode: renderingMode)
                
            case let .size(size):
                newImage = newImage.resized(size)
            }
        }
        
        return newImage
    }
    
    typealias Options = [Option]
    
    enum Option {
        /// The rendering mode controls how UIKit uses color information to display an image.
        case renderingMode(RenderingMode)
        
        case tintColor(_ tintColor: UIColor, renderingMode: RenderingMode = .automatic)

        case size(CGSize)
        
    }
}

extension UIImage {
    
    func resized(_ newSize: CGSize) -> UIImage {
        guard
            newSize.width.isFinite,
            newSize.height.isFinite,
            newSize.width > 0,
            newSize.height > 0,
            newSize.width <= 4096,
            newSize.height <= 4096,
            newSize.width * newSize.height <= 16_777_216,
            size.width.isFinite,
            size.height.isFinite,
            size.width > 0,
            size.height > 0
        else {
            return UIImage()
        }

        guard newSize != size else {
            return self
        }
        
        let aspectRect = AVMakeRect(
            aspectRatio: size,
            insideRect: CGRect(
                origin: .zero,
                size: newSize
            )
        )
        
        guard
            aspectRect.width.isFinite,
            aspectRect.height.isFinite,
            aspectRect.width > 0,
            aspectRect.height > 0,
            aspectRect.width * aspectRect.height <= 16_777_216
        else {
            return UIImage()
        }

        let format = UIGraphicsImageRendererFormat()
        format.scale = scale.isFinite && scale > 0 ? scale : 1
        let renderer = UIGraphicsImageRenderer(size: aspectRect.size, format: format)
        
        return renderer.image { _ in
            draw(in: CGRect(origin: .zero, size: aspectRect.size))
        }.withRenderingMode(renderingMode)
        
    }
    
}

extension UIImage {
    @MainActor var assetName: String? {
        guard
            let regex = try? NSRegularExpression(pattern: "(?<=named\\().+(?=\\))|(?<=symbol\\()\\w+:\\s\\w+(?=\\))", options: .caseInsensitive),
            let firstMatch = regex.firstMatch(in: description)
        else {
            return nil
        }

        let assetName = description.substring(with: firstMatch.range)

        return assetName
    }

    @MainActor var sizeDesription: String {
        guard
            let width = formatter.string(from: size.width * scale / screenScale),
            let height = formatter.string(from: size.height * scale / screenScale)
        else {
            return "None"
        }

        let sizeDesription = "w: \(width), h: \(height) @\(Int(screenScale))x"

        return sizeDesription
    }
}

private extension UIImage {
    @MainActor static var sharedFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.maximumFractionDigits = 1
        return formatter
    }()

    @MainActor var formatter: NumberFormatter {
        Self.sharedFormatter
    }

    @MainActor var screenScale: CGFloat {
        scale
    }
}

extension UIImage {
    func maskImage(with mask: UIImage) -> UIImage? {
        guard let cgImage = cgImage,
              size.width.isFinite, size.height.isFinite,
              size.width > 0, size.height > 0,
              size.width * size.height <= 16_777_216 else { return .none }
        let bounds = CGRect(origin: .zero, size: size)
        guard let mask = mask.cgImage else { return .none }
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        format.scale = self.scale.isFinite && self.scale > 0 ? self.scale : 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            context.cgContext.translateBy(x: 0, y: size.height)
            context.cgContext.scaleBy(x: 1, y: -1)
            context.cgContext.clip(to: bounds, mask: mask)
            context.cgContext.draw(cgImage, in: bounds)
        }
    }
}

extension UIImage {
    @MainActor static func icon(_ name: String) -> UIImage? {
        InspectorResourceResolver.image(named: name)
    }

    /// Resolve an Inspector-owned icon without allowing an unavailable resource
    /// to crash static initialization.
    @MainActor static func inspectorSafeIcon(_ name: String, fallback: UIImage) -> UIImage {
        guard let image = icon(name) else {
            PTInspectorLogger.warning("Missing Inspector icon", name)
            return fallback
        }
        return image
    }
}

extension UIImage {
    @available(iOS 13, tvOS 13, *)
    convenience init(_ symbol: PTSymbol, weight: UIImage.SymbolWeight) {
        let configuration = UIImage.SymbolConfiguration(weight: weight)
        if let image = PTSymbolResolver.image(symbol, configuration: configuration), let cgImage = image.cgImage {
            self.init(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
        }
        else {
            self.init()
        }
    }
}

// MARK: - Element Inspector Panels

extension UIImage {
    @MainActor static let elementAttributesPanel: UIImage = IconKit.imageOfSliderHorizontal().withRenderingMode(.alwaysTemplate)
    @MainActor static let elementChildrenPanel: UIImage = IconKit.imageOfRelationshipDiagram().withRenderingMode(.alwaysTemplate)
    @MainActor static let elementIdentityPanel: UIImage = .inspectorSafeIcon(
        "identityPanel",
        fallback: UIImage(systemName: "person.crop.square") ?? UIImage()
    )
    @MainActor static let elementSizePanel: UIImage = IconKit.imageOfSetSquareFill().withRenderingMode(.alwaysTemplate)
}

extension UIImage {
    static let applicationIcon: UIImage = UIImage(.app.badgeFill)
    @MainActor static let collapseMirroredSymbol: UIImage = .inspectorSafeIcon(
        "collapse-mirrored",
        fallback: UIImage(systemName: "chevron.up.chevron.down") ?? UIImage()
    )
    @MainActor static let collapseSymbol: UIImage = .inspectorSafeIcon(
        "collapse",
        fallback: UIImage(systemName: "arrow.down.right.and.arrow.up.left") ?? UIImage()
    )
    @MainActor static let expandSymbol: UIImage = .inspectorSafeIcon(
        "expand",
        fallback: UIImage(systemName: "arrow.up.left.and.arrow.down.right") ?? UIImage()
    )
    @MainActor static let hiddenViewSymbol: UIImage = .inspectorSafeIcon(
        "Hidden-32_Normal",
        fallback: UIImage(systemName: "eye.slash") ?? UIImage()
    )
    @MainActor static let infoOutlineSymbol: UIImage = .inspectorSafeIcon(
        "info.circle",
        fallback: UIImage(systemName: "info.circle") ?? UIImage()
    )
    @MainActor static let infoSymbol: UIImage = IconKit.imageOfInfoCircleFill().withRenderingMode(.alwaysTemplate)
    @MainActor static let missingSymbol: UIImage = .inspectorSafeIcon(
        "missing-view-32_Normal",
        fallback: UIImage(systemName: "questionmark.square.dashed") ?? UIImage()
    )
    @MainActor static let warningSymbol: UIImage = .inspectorSafeIcon(
        "exclamationmark.triangle",
        fallback: UIImage(systemName: "exclamationmark.triangle") ?? UIImage()
    )
}

extension UIImage {
    static let chevronDownSymbol: UIImage = UIImage(.chevron.downCircle,weight: .regular)
    static let chevronRightSymbol: UIImage = UIImage(.chevron.rightCircle,weight: .regular)
    static let closeSymbol: UIImage =  UIImage(.xmark.circle,weight: .regular)
    static let copySymbol: UIImage = UIImage(.doc.onDoc,weight: .regular)
    static let emptyLayerAction: UIImage = UIImage(.questionmark.diamond,weight: .regular)
    static let layerAction: UIImage = UIImage(.square.stack_3dDownRightFill,weight: .regular)
    static let layerActionHideAll: UIImage = UIImage(.xmark.circleFill,weight: .regular)
    static let layerActionShowAll: UIImage = UIImage(.checkmark.circleFill,weight: .regular)
    static let wireframeAction: UIImage = UIImage(.square.stack_3dDownRight,weight: .regular)
}
