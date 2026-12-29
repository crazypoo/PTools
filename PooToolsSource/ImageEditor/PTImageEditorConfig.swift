//
//  PTImageEditorConfig.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 2/12/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import UIKit

#if SWIFT_PACKAGE
// English: Import the shared Harbeth model for the editor's filter configuration.
// Español: Importamos el modelo compartido de Harbeth para la configuración de filtros del editor.
// 中文：显式导入共享 Harbeth 模型，供编辑器滤镜配置使用。
import ptools
import PooToolsHarbethKit
#endif

// English: Defines how the editor limits the size of rendered output images.
// Español: Define cómo el editor limita el tamaño de las imágenes renderizadas.
// 中文：定义编辑器如何限制最终渲染图片的尺寸。
public enum PTImageEditorOutputPolicy: Sendable, Equatable {
    case safe
    case original
    case custom(maximumPixelCount: Int, maximumDimension: Int)
}

/// Adjust slider type
@objc public enum PTAdjustSliderType: Int {
    case vertical
    case horizontal
}

@MainActor
public class PTImageEditorConfig: NSObject {
    public static let share = PTImageEditorConfig()

    // English: Editing sessions can own a configuration snapshot without mutating the global default.
    // Español: Las sesiones de edición pueden poseer una configuración sin mutar el valor global.
    // 中文：编辑会话可以持有独立配置，不再依赖修改全局默认值。
    public override init() {
        super.init()
    }

    // English: Safe output is the default to prevent memory spikes when exporting large images.
    // Español: La salida segura es el valor predeterminado para evitar picos de memoria al exportar imágenes grandes.
    // 中文：默认使用安全输出，避免导出超大图片时出现内存峰值。
    public var outputPolicy: PTImageEditorOutputPolicy = .safe
    
    /// The maximum number of frames for GIF images. To avoid crashes due to memory spikes caused by loading GIF images with too many frames, it is recommended that this value is not too large. Defaults to 50.
    public var maxFrameCountForGIF = 50

    // English: Export the editor's GIF limit as a value for the lower-level decoder.
    // Español: Expone el límite GIF del editor como un valor para el decodificador de bajo nivel.
    // 中文：将编辑器的 GIF 限制显式导出为底层解码器使用的值。
    public var gifDecodeConfiguration: PTGIFDecodeConfiguration {
        PTGIFDecodeConfiguration(maxFrameCount: maxFrameCountForGIF)
    }

    //MARK: Text Sticker
    /// The default text sticker color. If this color not in textStickerTextColors, will pick the first color in textStickerTextColors as the default.
    public var textStickerDefaultTextColor = UIColor.white
    /// The default font of text sticker.
    public var textStickerDefaultFont: UIFont?

    //MARK: Adjust
    
    /// Adjust Slider Type
    public var adjustSliderType: PTAdjustSliderType = .vertical
    /// The normal color of adjust slider.
    /// 编辑图片，调整饱和度、对比度、亮度时，右侧slider背景色
    public var adjustSliderNormalColor: UIColor = .white
    
    /// The theme color of framework.
    /// 框架主题色
    public var themeColor: UIColor = .purple

    private var pri_adjustSliderTintColor: UIColor?
    /// The tint color of adjust slider.
    /// 编辑图片，调整饱和度、对比度、亮度时，右侧slider背景高亮色
    public var adjustSliderTintColor: UIColor {
        get {
            pri_adjustSliderTintColor ?? themeColor
        }
        set {
            pri_adjustSliderTintColor = newValue
        }
    }
    
    /// Give an impact feedback when the adjust slider value is zero. Defaults to true.
    public var impactFeedbackWhenAdjustSliderValueIsZero = true
    /// Impact feedback style. Defaults to .medium
    public var impactFeedbackStyle: UIImpactFeedbackGenerator.FeedbackStyle = .medium
    @discardableResult
    func impactFeedbackStyle(_ style: UIImpactFeedbackGenerator.FeedbackStyle) -> PTImageEditorConfig {
        impactFeedbackStyle = style
        return self
    }

    //MARK: Cut
    private var pri_clipRatios: [PTImageClipRatio] = [.custom,.circle,.wh1x1,.wh3x4,.wh4x3,.wh2x3,.wh3x2,.wh9x16,.wh16x9]
    /// Edit ratios for image editor.
    public var clipRatios: [PTImageClipRatio] {
        get {
            if pri_clipRatios.isEmpty {
                return [.custom]
            } else {
                return pri_clipRatios
            }
        }
        set {
            pri_clipRatios = newValue
        }
    }
    
    /// Whether to keep clipped area dimmed during adjustments. Defaults to false
    public var dimClippedAreaDuringAdjustments = false
    
    //MARK: Edit
    
    @objc public enum EditTool: Int, CaseIterable,Sendable {
        case draw
        case clip
        case textSticker
        case mosaic
        case filter
        case adjust
        case imageSticker
    }
    
    private var pri_tools: [PTImageEditorConfig.EditTool] = PTImageEditorConfig.EditTool.allCases
    /// Edit image tools. (Default order is draw, clip, imageSticker, textSticker, mosaic, filtter)
    /// Because Objective-C Array can't contain Enum styles, so this property is invalid in Objective-C.
    /// - warning: If you want to use the image sticker feature, you must provide a view that implements ZLImageStickerContainerDelegate.
    public var tools: [PTImageEditorConfig.EditTool] {
        get {
            if pri_tools.isEmpty {
                return PTImageEditorConfig.EditTool.allCases
            } else {
                return pri_tools
            }
        }
        set {
            pri_tools = newValue
        }
    }

    // English: Override the normal icon for each editing tool without subclassing the editor.
    // Español: Permite reemplazar el icono normal de cada herramienta sin crear una subclase del editor.
    // 中文：无需继承编辑器即可为每个编辑工具配置普通状态图标。
    public var toolNormalImages: [PTImageEditorConfig.EditTool: UIImage] = [:]

    // English: Override the selected icon for each editing tool; nil keeps the default selection behavior.
    // Español: Permite reemplazar el icono seleccionado; nil conserva el comportamiento predeterminado.
    // 中文：为每个编辑工具配置选中状态图标；nil 保留默认的选中行为。
    public var toolSelectedImages: [PTImageEditorConfig.EditTool: UIImage] = [:]
    
    //MARK: Filter
    private var pri_filters: [PTHarBethFilter] = [.cigaussian,.hueBlend,.alphaBlend,.luminosityBlend,.zoomBlur,.vignette,.pixellated,.crosshatch,.polkadot,.posterize,.monochrome,.voronoioverlay,.monochromedilation,.motionblur,.meanblur,.gaussianblur,.bilateralblur,.mpsgaussian,.colormatrix4x4,.convolution3x3,.sharpen3x3,.sepia,.granularity,.comicstrip,.oilpainting,.sketch]
    /// Filters for image editor.
    public var filters: [PTHarBethFilter] {
        get {
            if pri_filters.isEmpty {
                return [.cigaussian]
            } else {
                return pri_filters
            }
        }
        set {
            pri_filters = newValue
        }
    }

    /// Minimum zoom scale, allowing the user to make the edited photo smaller, so it does not overlap top and bottom tools menu. Defaults to 1.0
    public var minimumZoomScale = 1.0
    
    private var pri_adjust_tools: [PTHarBethFilter.FiltersTool] = [.brightness,.contrast,.saturation]
    public var adjust_tools: [PTHarBethFilter.FiltersTool] {
        get {
            if pri_adjust_tools.isEmpty {
                return [.brightness,.contrast,.saturation]
            } else {
                return pri_adjust_tools
            }
        }
        set {
            pri_adjust_tools = newValue
        }
    }
    
    //MARK: NAV
    /*
     Base
     */
    public var backImage:UIImage = "❌".emojiToImage(emojiFont: .appfont(size: 20))
    public var submitImage:UIImage = "✅".emojiToImage(emojiFont: .appfont(size: 20))
    public var undoNormal:UIImage = "↩️".emojiToImage(emojiFont: .appfont(size: 20))
    public var undoDisable:UIImage = "⇠".emojiToImage(emojiFont: .appfont(size: 20)).withTintColor(.lightGray)
    public var redoNormal:UIImage = "↪️".emojiToImage(emojiFont: .appfont(size: 20))
    public var redoDisable:UIImage = "⇢".emojiToImage(emojiFont: .appfont(size: 20)).withTintColor(.lightGray)
    private var doingAlertTitleOverride: String?
    public var doingAlertTitle: String {
        get { doingAlertTitleOverride ?? "PT Alert Doning".localized() }
        set { doingAlertTitleOverride = newValue }
    }
    private var deleteAlertTitleOverride: String?
    public var deleteAlertTitle: String {
        get { deleteAlertTitleOverride ?? "PT Photo picker drop delete".localized() }
        set { deleteAlertTitleOverride = newValue }
    }
    /*
     Cut
     */
    public var cutBackImage:UIImage = "❌".emojiToImage(emojiFont: .appfont(size: 20))
    public var cutSubmitImage:UIImage = "✅".emojiToImage(emojiFont: .appfont(size: 20))
    public var cutUndoImage:UIImage = "↩️".emojiToImage(emojiFont: .appfont(size: 20))
    public var cutRotateImage:UIImage = "🔄".emojiToImage(emojiFont: .appfont(size: 20))
    public var cutTitleFont:UIFont = .appfont(size: 12)
    /*
     Text
     */
    public var textBackImage:UIImage = "❌".emojiToImage(emojiFont: .appfont(size: 20))
    public var textSubmitImage:UIImage = "✅".emojiToImage(emojiFont: .appfont(size: 20))
    /*
     ColorPicker
     */
    public var colorPickerBackImage:UIImage = "❌".emojiToImage(emojiFont: .appfont(size: 20))
    /*
     AdjustSlider
     */
    public var adjustSliderFont:UIFont = .appfont(size: 12)
    public var adjustSliderCellFont:UIFont = .appfont(size: 12)
    private var adjustBrightnessStringOverride: String?
    public var adjustBrightnessString: String {
        get { adjustBrightnessStringOverride ?? "PT Photo picker brightness".localized() }
        set { adjustBrightnessStringOverride = newValue }
    }
    private var adjustSaturationStringOverride: String?
    public var adjustSaturationString: String {
        get { adjustSaturationStringOverride ?? "PT Photo picker saturation".localized() }
        set { adjustSaturationStringOverride = newValue }
    }
    private var adjustContrastStringOverride: String?
    public var adjustContrastString: String {
        get { adjustContrastStringOverride ?? "PT Photo picker contrast".localized() }
        set { adjustContrastStringOverride = newValue }
    }
    
    public var drawLineWidth:CGFloat = 6
    public var mosaicLineWidth:CGFloat = 25
    
    public var staticEdgeInset:CGFloat = 20
}
