//
//  PTFilter.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 29/11/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import UIKit
import CoreImage

// English: Import the umbrella Core target explicitly for standalone SwiftPM builds.
// Español: Importa explícitamente el target Core para las compilaciones SwiftPM independientes.
// 中文：独立 SwiftPM 编译时，显式导入 Core 聚合 target。
#if SWIFT_PACKAGE
import ptools
#endif
import Harbeth

public typealias PTFilterApplierType = (_ image: UIImage) -> UIImage

public typealias maxminTuple = (current: Float, min: Float, max: Float)?
public typealias FilterCallback = (_ value: Float) -> C7FilterProtocol
public typealias FilterResult = (filter: C7FilterProtocol?, maxminValue: maxminTuple, callback: FilterCallback?)

@MainActor
public class PTHarBethFilter:NSObject {
    
    public static let share = PTHarBethFilter(name: "", type: .cigaussian)
    
    public var tools:[PTHarBethFilter.FiltersTool] = PTHarBethFilter.FiltersTool.allCases
    
    /// Stable catalog key for built-in filters; nil for consumer-created filters.
    public let localizationKey: String?
    private var nameOverride: String?
    public var type:FiltersTool
    
    public init(name: String, type: FiltersTool, localizationKey: String? = nil) {
        self.localizationKey = localizationKey
        self.nameOverride = localizationKey == nil ? name : nil
        self.type = type
        super.init()
    }

    public convenience init(localizationKey: String, type: FiltersTool) {
        self.init(name: "", type: type, localizationKey: localizationKey)
    }

    public var name: String {
        get { nameOverride ?? localizationKey?.localized() ?? "" }
        set { nameOverride = newValue }
    }

    /// Resolves the built-in display name against the current language while
    /// preserving an explicitly assigned `name` as an override.
    public var localizedName: String {
        name
    }
    
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public var texureSize:CGSize = CGSizeMake(CGFloat.kSCREEN_WIDTH, CGFloat.kSCREEN_HEIGHT)
    
    public static func overTexture(size: CGSize? = nil) -> MTLTexture? {
        let color = UIColor.green.withAlphaComponent(0.5)
        let targetSize = size ?? PTHarBethFilter.share.texureSize
        guard targetSize.width.isFinite, targetSize.height.isFinite,
              targetSize.width > 0, targetSize.height > 0 else {
            return nil
        }
        
        let widthValue = targetSize.width.rounded(.down)
        let heightValue = targetSize.height.rounded(.down)
        guard widthValue.isFinite, heightValue.isFinite,
              widthValue > 0, heightValue > 0,
              let width = Int(exactly: widthValue),
              let height = Int(exactly: heightValue) else {
            return nil
        }
        let pixelResult = width.multipliedReportingOverflow(by: height)
        guard !pixelResult.overflow,
              pixelResult.partialValue <= 16_777_216,
              let texture = try? TextureLoader.makeTexture(width: width, height: height) else {
            return nil
        }
        let filter = C7SolidColor(color: color)
        let dest = HarbethIO(element: texture, filter: filter)
        return try? dest.output()
    }

    public func getCurrentFilterImage(image:UIImage?) -> UIImage {
        guard let image else { return UIImage() }
        // English: Build the blend texture from this image instead of shared mutable editor state.
        // Español: Creamos la textura de mezcla a partir de esta imagen y no de un estado mutable compartido.
        // 中文：根据当前图片创建混合纹理，避免依赖编辑器中的共享可变状态。
        guard let filter = type.getFilterResult(texture: PTHarBethFilter.overTexture(size: image.size)).filter else {
            return image
        }
        let dest = HarbethIO(element: image, filter: filter)
        return (try? dest.output()) ?? image
    }
    
    public func getFilterResults() -> [FilterResult] {
        var ssss = [FilterResult]()
        tools.enumerated().forEach { index,value in
            ssss.append(value.getFilterResult(texture: PTHarBethFilter.overTexture()))
        }
        return ssss
    }
    
    @objc public enum FiltersTool: Int, CaseIterable {
        case none
        case brightness
        case contrast
        case saturation
        case cigaussian
        case hueblend
        case alphablend
        case luminosityblend
        case zoomblur
        case vignette
        case pixellated
        case crosshatch
        case polkadot
        case posterize
        case monochrome
        case voronoioverlay
        case monochromedilation
        case motionblur
        case meanblur
        case gaussianblur
        case bilateralblur
        case mpsgaussian
        case colormatrix4x4
        case convolution3x3
        case sharpen3x3
        case sepia
        case granularity
        case comicstrip
        case oilpainting
        case sketch
        case storyboard

        // English: Expose the filter factory to the standalone ImageEditor module.
        // Español: Exponemos la fábrica de filtros al módulo independiente ImageEditor.
        // 中文：向独立的 ImageEditor 模块公开滤镜工厂方法。
        public func getFilterResult(texture: MTLTexture?) -> FilterResult {
            switch self {
            case .brightness:
                var filter = C7Luminance()
                filter.luminance = 1
                return (filter, (0, -1, 1), {
                    filter.luminance = $0
                    return filter
                })
            case .contrast:
                var filter = C7Contrast()
                filter.contrast = 1
                return (filter, (1, 0, 4), {
                    filter.contrast = $0
                    return filter
                })
            case .saturation:
                var filter = C7Saturation()
                filter.saturation = 1
                return (filter, (1, 0, 2), {
                    filter.saturation = $0
                    return filter
                })
            case .cigaussian:
                var filter = C7GaussianBlur()
                filter.radius = 15
                return (filter, (C7GaussianBlur.range.value, C7GaussianBlur.range.min, C7GaussianBlur.range.max), {
                    filter.radius = $0
                    return filter
                })
            case .hueblend:
                var filter = C7Blend(with: .hue, blendTexture: texture)
                filter.intensity = 1
                return (filter, (R.iRange.value, R.iRange.min, R.iRange.max), {
                    filter.intensity = $0
                    return filter
                })
            case .alphablend:
                var filter = C7Blend(with: .alpha, blendTexture: texture)
                filter.intensity = 1
                return (filter, (R.iRange.value, R.iRange.min, R.iRange.max), {
                    filter.intensity = $0
                    return filter
                })
            case .luminosityblend:
                var filter = C7Blend(with: .luminosity, blendTexture: texture)
                filter.intensity = 1
                return (filter, (R.iRange.value, R.iRange.min, R.iRange.max), {
                    filter.intensity = $0
                    return filter
                })
            case .zoomblur:
                var filter = C7ZoomBlur()
                filter.radius = 10
                return (filter, (10, 5, 15), {
                    filter.radius = $0
                    return filter
                })
            case .vignette:
                var filter = C7Vignette()
                filter.color = UIColor.systemPink
                return (filter, (0.3, 0.1, filter.end), {
                    filter.start = $0
                    return filter
                })
            case .pixellated:
                var filter = C7Pixellated()
                return (filter, (C7Pixellated.range.value, C7Pixellated.range.min, C7Pixellated.range.max), {
                    filter.scale = $0
                    return filter
                })
            case .crosshatch:
                var filter = C7Crosshatch()
                return (filter, (0.03, 0.01, 0.08), {
                    filter.crosshatchSpacing = $0
                    return filter
                })
            case .polkadot:
                var filter = C7PolkaDot()
                filter.fractionalWidth = 0.05
                return (filter, (0.05, 0.01, 0.2), {
                    filter.fractionalWidth = $0
                    return filter
                })
            case .posterize:
                var filter = C7Posterize()
                filter.colorLevels = 2
                return (filter, (2, 0.5, 5), {
                    filter.colorLevels = $0
                    return filter
                })
            case .monochrome:
                var filter = C7Monochrome()
                return (filter, (R.iRange.value, R.iRange.min, R.iRange.max), {
                    filter.intensity = $0
                    return filter
                })
            case .voronoioverlay:
                var filter = C7VoronoiOverlay()
                return (filter, (0.5, 0.1, 0.6), {
                    filter.time = $0
                    return filter
                })
            case .monochromedilation:
                var filter = C7Monochrome()
                return (filter, (R.iRange.value, R.iRange.min, R.iRange.max), {
                    filter.intensity = $0
                    return filter
                })
            case .motionblur:
                var filter = C7MotionBlur()
                filter.blurAngle = 45
                filter.radius = 5
                return (filter, (5, 1, 10), {
                    filter.radius = $0
                    return filter
                })
            case .meanblur:
                var filter = C7MeanBlur()
                return (filter, (1, 0, 2), {
                    filter.radius = $0
                    return filter
                })
            case .gaussianblur:
                var filter = C7GaussianBlur()
                return (filter, (1, 0, 2), {
                    filter.radius = $0
                    return filter
                })
            case .bilateralblur:
                var filter = C7BilateralBlur()
                return (filter, (1, 0, 1), {
                    filter.radius = $0
                    return filter
                })
            case .mpsgaussian:
                var filter = MPSGaussianBlur()
                return (filter, (MPSGaussianBlur.range.value, MPSGaussianBlur.range.min, MPSGaussianBlur.range.max), {
                    filter.radius = $0
                    return filter
                })
            case .colormatrix4x4:
                var filter = C7ColorMatrix4x4(matrix: Matrix4x4.Color.replaced_red_green)
                return (filter, (R.iRange.value, R.iRange.min, R.iRange.max), {
                    filter.intensity = $0
                    return filter
                })
            case .convolution3x3:
                var filter = C7ConvolutionMatrix3x3(convolutionType: .embossment)
                return (filter, (R.iRange.value, R.iRange.min, R.iRange.max), {
                    filter.intensity = $0
                    return filter
                })
            case .sharpen3x3:
                let filter = C7ConvolutionMatrix3x3(convolutionType: .sharpen(iterations: 1))
                return (filter, (1, 0, 7), {
                    _ = filter.updateConvolutionType(.sharpen(iterations: $0))
                    return filter
                })
            case .sepia:
                let filter = C7Sepia()
                return (filter, nil, nil)
            case .granularity:
                var filter = C7Granularity()
                filter.grain = 0.8
                return (filter, nil, nil)
            case .comicstrip:
                let filter = C7ComicStrip()
                return (filter, nil, nil)
            case .oilpainting:
                let filter = C7OilPainting()
                return (filter, nil, nil)
            case .sketch:
                var filter = C7Sketch()
                filter.edgeStrength = 0.3
                return (filter, nil, nil)
            case .storyboard:
                var filter = C7Storyboard()
                return (filter, (2, 1, 10), {
                    guard $0.isFinite else { return filter }
                    filter.ranks = Int(max(1, min(10, $0.rounded(.up))))
                    return filter
                })
            case .none:
                return (nil, nil, nil)
            }
        }
        
        // English: Convert the editor's normalized value into the filter's native range.
        // Español: Convierte el valor normalizado del editor al rango nativo del filtro.
        // 中文：将编辑器的归一化数值转换为滤镜原生范围。
        public func filterValue(_ value: Float) -> Float {
            switch self {
            case .brightness:
                // 亮度范围-1---1，默认0，这里除以3，取 -0.33---0.33
                return value
            case .contrast:
                // 对比度范围0---4，默认1，这里计算下取0.5---2.5
                let v: Float
                if value < 0 {
                    v = 1 + value * (1 / 2)
                } else {
                    v = 1 + value * (3 / 2)
                }
                return v
            case .saturation:
                // 饱和度范围0---2，默认1
                return value + 1
            default:
                return 0
            }
        }
    }
}

@MainActor
public extension PTHarBethFilter {
    @objc static let cigaussian = PTHarBethFilter(localizationKey: "PT Filter cam filter cigaussian", type: .cigaussian)
    @objc static let hueBlend = PTHarBethFilter(localizationKey: "PT Filter cam filter hueblend", type: .hueblend)
    @objc static let alphaBlend = PTHarBethFilter(localizationKey: "PT Filter cam filter alphablend", type: .alphablend)
    @objc static let luminosityBlend = PTHarBethFilter(localizationKey: "PT Filter cam filter luminosityblend", type: .luminosityblend)
    @objc static let zoomBlur = PTHarBethFilter(localizationKey: "PT Filter cam filter zoomblur", type: .zoomblur)
    @objc static let vignette = PTHarBethFilter(localizationKey: "PT Filter cam filter vignette", type: .vignette)
    @objc static let pixellated = PTHarBethFilter(localizationKey: "PT Filter cam filter pixellated", type: .pixellated)
    @objc static let crosshatch = PTHarBethFilter(localizationKey: "PT Filter cam filter crosshatch", type: .crosshatch)
    @objc static let polkadot = PTHarBethFilter(localizationKey: "PT Filter cam filter polkadot", type: .polkadot)
    @objc static let posterize = PTHarBethFilter(localizationKey: "PT Filter cam filter posterize", type: .posterize)
    @objc static let monochrome = PTHarBethFilter(localizationKey: "PT Filter cam filter monochrome", type: .monochrome)
    @objc static let voronoioverlay = PTHarBethFilter(localizationKey: "PT Filter cam filter voronoioverlay", type: .voronoioverlay)
    @objc static let monochromedilation = PTHarBethFilter(localizationKey: "PT Filter cam filter monochromedilation", type: .monochromedilation)
    @objc static let motionblur = PTHarBethFilter(localizationKey: "PT Filter cam filter motionblur", type: .motionblur)
    @objc static let meanblur = PTHarBethFilter(localizationKey: "PT Filter cam filter meanblur", type: .meanblur)
    @objc static let gaussianblur = PTHarBethFilter(localizationKey: "PT Filter cam filter gaussianblur", type: .gaussianblur)
    @objc static let bilateralblur = PTHarBethFilter(localizationKey: "PT Filter cam filter bilateralblur", type: .bilateralblur)
    @objc static let mpsgaussian = PTHarBethFilter(localizationKey: "PT Filter cam filter mpsgaussian", type: .mpsgaussian)
    @objc static let colormatrix4x4 = PTHarBethFilter(localizationKey: "PT Filter cam filter colormatrix4x4", type: .colormatrix4x4)
    @objc static let convolution3x3 = PTHarBethFilter(localizationKey: "PT Filter cam filter convolution3x3", type: .convolution3x3)
    @objc static let sharpen3x3 = PTHarBethFilter(localizationKey: "PT Filter cam filter sharpen3x3", type: .sharpen3x3)
    @objc static let sepia = PTHarBethFilter(localizationKey: "PT Filter cam filter sepia", type: .sepia)
    @objc static let granularity = PTHarBethFilter(localizationKey: "PT Filter cam filter granularity", type: .granularity)
    @objc static let comicstrip = PTHarBethFilter(localizationKey: "PT Filter cam filter comicstrip", type: .comicstrip)
    @objc static let oilpainting = PTHarBethFilter(localizationKey: "PT Filter cam filter oilpainting", type: .oilpainting)
    @objc static let sketch = PTHarBethFilter(localizationKey: "PT Filter cam filter sketch", type: .sketch)
    @objc static let storyboard = PTHarBethFilter(localizationKey: "PT Filter cam filter storyboard", type: .storyboard)
    @objc static let none = PTHarBethFilter(localizationKey: "PT Filter cam filter none", type: .none)
}
