//
//  PTVideoEditorConfig.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 1/12/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import UIKit
#if SWIFT_PACKAGE
import ptools
import PToolsSymbols
import PooToolsHarbethKit
#endif

@MainActor
@objcMembers
public class PTVideoEditorConfig: NSObject {
    public static let share = PTVideoEditorConfig()
        
    public var themeColor:UIColor = UIColor.purple
    public var dismissImage:UIImage = "❌".emojiToImage(emojiFont: .appfont(size: 20))
    public var cutImage:UIImage = "✂️".emojiToImage(emojiFont: .appfont(size: 20))
    public var doneImage:UIImage = "✅".emojiToImage(emojiFont: .appfont(size: 20))
    public var playImage:UIImage = UIImage(.play.circleFill).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    public var playImageSelected:UIImage = UIImage(.pause.circleFill).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    public var muteImage:UIImage = UIImage(.speaker).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    public lazy var muteImageSelected:UIImage = UIImage(.speaker.zzz).withTintColor(self.themeColor)
    
    public var speedImage:UIImage = UIImage(.bolt.horizontalCircle).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    
    public var trimImage:UIImage = UIImage(.timeline.selection).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    public var cropImage:UIImage = UIImage(.crop).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    public var rotateImage:UIImage = UIImage(.rotate.right).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    public var presetsImage:UIImage = UIImage(.tv).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    public var filterImage:UIImage = UIImage(.camera.filters).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    public var rewriteImage:UIImage = UIImage(.repeatSymbol).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white))
    public var trimLeftImage:UIImage = UIImage(.arrow.left)
    public var trimRightImage:UIImage = UIImage(.arrow.right)

    private var trimTitleOverride: String?
    public var trimTitle: String {
        get { trimTitleOverride ?? "PT Video editor function trim".localized() }
        set { trimTitleOverride = newValue }
    }
    private var cropTitleOverride: String?
    public var cropTitle: String {
        get { cropTitleOverride ?? "PT Video editor function crop".localized() }
        set { cropTitleOverride = newValue }
    }
    private var rotateTitleOverride: String?
    public var rotateTitle: String {
        get { rotateTitleOverride ?? "PT Video editor function rotate".localized() }
        set { rotateTitleOverride = newValue }
    }
    private var presetsTitleOverride: String?
    public var presetsTitle: String {
        get { presetsTitleOverride ?? "PT Video editor function export preset".localized() }
        set { presetsTitleOverride = newValue }
    }
    private var filterTitleOverride: String?
    public var filterTitle: String {
        get { filterTitleOverride ?? "PT Video editor function filter".localized() }
        set { filterTitleOverride = newValue }
    }
    private var rewriteTitleOverride: String?
    public var rewriteTitle: String {
        get { rewriteTitleOverride ?? "PT Video editor function rewrite".localized() }
        set { rewriteTitleOverride = newValue }
    }
    private var muteTitleOverride: String?
    public var muteTitle: String {
        get { muteTitleOverride ?? "PT Video editor function mute".localized() }
        set { muteTitleOverride = newValue }
    }
    private var speedTitleOverride: String?
    public var speedTitle: String {
        get { speedTitleOverride ?? "PT Video editor function speed".localized() }
        set { speedTitleOverride = newValue }
    }

    private var alertTitleOppsOverride: String?
    public var alertTitleOpps: String {
        get { alertTitleOppsOverride ?? "PT Alert Opps".localized() }
        set { alertTitleOppsOverride = newValue }
    }
    private var alertTitleDoingOverride: String?
    public var alertTitleDoing: String {
        get { alertTitleDoingOverride ?? "PT Alert Doning".localized() }
        set { alertTitleDoingOverride = newValue }
    }
    private var alertTitleConveteringOverride: String?
    public var alertTitleConvetering: String {
        get { alertTitleConveteringOverride ?? "PT Video editor convetering".localized() }
        set { alertTitleConveteringOverride = newValue }
    }
    private var alertTitleOutputingOverride: String?
    public var alertTitleOutputing: String {
        get { alertTitleOutputingOverride ?? "PT Video editor ouputing".localized() }
        set { alertTitleOutputingOverride = newValue }
    }
    private var alertTitleSaveDoneOverride: String?
    public var alertTitleSaveDone: String {
        get { alertTitleSaveDoneOverride ?? "PT Video editor function save done".localized() }
        set { alertTitleSaveDoneOverride = newValue }
    }
    private var alertTitleSaveErrorOverride: String?
    public var alertTitleSaveError: String {
        get { alertTitleSaveErrorOverride ?? "PT Photo picker save video error".localized() }
        set { alertTitleSaveErrorOverride = newValue }
    }
    private var alertTitleOutputTypeOverride: String?
    public var alertTitleOutputType: String {
        get { alertTitleOutputTypeOverride ?? "PT Video editor output type".localized() }
        set { alertTitleOutputTypeOverride = newValue }
    }
    private var alertTitleOutputTypeOptionOverride: String?
    public var alertTitleOutputTypeOption: String {
        get { alertTitleOutputTypeOptionOverride ?? "PT Video editor function export preset select current".localized() }
        set { alertTitleOutputTypeOptionOverride = newValue }
    }
    private var alertTitleExportTypeOverride: String?
    public var alertTitleExportType: String {
        get { alertTitleExportTypeOverride ?? "PT Video editor function export preset select".localized() }
        set { alertTitleExportTypeOverride = newValue }
    }

    private var pri_filters: [PTHarBethFilter] = [.none,.cigaussian,.hueBlend,.alphaBlend,.luminosityBlend,.zoomBlur,.vignette,.pixellated,.crosshatch,.polkadot,.posterize,.monochrome,.voronoioverlay,.monochromedilation,.motionblur,.meanblur,.gaussianblur,.bilateralblur,.mpsgaussian,.colormatrix4x4,.convolution3x3,.sharpen3x3,.sepia,.granularity,.comicstrip,.oilpainting,.sketch]
    /// Filters for image editor.
    public var filters: [PTHarBethFilter] {
        get {
            if pri_filters.isEmpty {
                return [.none,.cigaussian,.hueBlend,.alphaBlend,.luminosityBlend,.zoomBlur,.vignette,.pixellated,.crosshatch,.polkadot,.posterize,.monochrome,.voronoioverlay,.monochromedilation,.motionblur,.meanblur,.gaussianblur,.bilateralblur,.mpsgaussian,.colormatrix4x4,.convolution3x3,.sharpen3x3,.sepia,.granularity,.comicstrip,.oilpainting,.sketch]
            } else {
                return pri_filters
            }
        }
        set {
            pri_filters = newValue
        }
    }
    
    public var outPutBorderWidth:CGFloat = 5
    public var outPutBorderCorlor:UIColor = .systemBlue
    public var outPutProgressShowValueLabel:Bool = true
    public var outPutProgressShowValueFont:UIFont = .systemFont(ofSize: 16,weight:.bold)
    public var outPutProgressShowValueColor:UIColor = .systemBlue
    
    public var videoTimeFont:UIFont = .systemFont(ofSize: 13)
    
    public var sliderBackgroundColor = PTDarkModeOption.colorLightDark(lightColor: UIColor(hexString:"#eeeff4")!, darkColor: .black)
    public var sliderFontColor = PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white)
    public var sliberBorder = #colorLiteral(red: 0.9490196078, green: 0.9568627451, blue: 0.9647058824, alpha: 1) // F2F4F6
    public var croppingPreset = #colorLiteral(red: 0.9490196078, green: 0.9568627451, blue: 0.9647058824, alpha: 1) // F2F4F6
    public var croppingPresetSelected = #colorLiteral(red: 0.7323174477, green: 0.7364212871, blue: 0.7465394735, alpha: 1) // F2F4F6
}
