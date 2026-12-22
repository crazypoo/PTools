//
//  PTAppBaseConfig.swift
//  PooTools_Example
//
//  Created by jax on 2022/10/11.
//  Copyright © 2022 crazypoo. All rights reserved.
//

import UIKit
import Kingfisher
#if SWIFT_PACKAGE
import PToolsSymbols
#endif

@MainActor
@objcMembers
public class PTAppBaseConfig: NSObject {
    public static let share = PTAppBaseConfig()

    // English: App-level defaults may be scoped to a host or scene; share remains source-compatible.
    // Español: Los valores predeterminados pueden limitarse a un host o escena; share mantiene la compatibilidad.
    // 中文：应用默认配置可以按宿主或场景隔离，share 保持源码兼容。
    public override init() {
        super.init()
    }
    
    //MARK: App的全局加載圖片的底圖
    ///App的全局加載圖片的底圖
    public var defaultPlaceholderImage:UIImage = UIImage()
    ///没有获取到图片
    public var defaultEmptyImage:UIImage = Bundle.podBundleImage(bundleName: CorePodBundleName, imageName: "icon_placeholder")
    ///图片加载的进度条框颜色
    public var loadImageProgressBorderColor:UIColor = .purple
    public var loadImageProgressBorderWidth:CGFloat = 1.5
    public var loadImageShowValueLabel:Bool = false
    public var loadImageShowValueFont:UIFont = .appfont(size: 16)
    public var loadImageShowValueColor:UIColor = .white
    public var loadImageShowValueUniCount:Int = 0
    
    //MARK: App的全局邊距
    ///App的全局邊距
    public var defaultViewSpace:CGFloat = CGFloat.ScaleW(w: 10)
    
    public var navContainerSpacing:CGFloat = CGFloat.ScaleW(w: 8)
    public var navBarButtonSpacing:CGFloat = CGFloat.ScaleW(w: 8)

    //MARK: App的全局背景顏色
    ///App的全局背景顏色
    public var viewControllerBaseBackgroundColor:UIColor = PTDarkModeOption.colorLightDark(lightColor: UIColor(hexString:"#eeeff4") ?? UIColor(white: 0.933, alpha: 1), darkColor: .black)
    public var viewDefaultTextColor:UIColor = PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white)

    //MARK: App全局的导航栏返回按钮
    ///App全局的导航栏返回按钮
    public var navGradientBack26Image:UIImage = UIImage()
    public var navGradientBackImage:UIImage = UIImage()
    public var viewControllerBackItemImage:UIImage = UIImage(.chevron.left)
    public var viewControllerBackDarkItemImage:UIImage = UIImage(.chevron.left)
    public var navTitleFont:UIFont = .appfont(size: 24)
    public var navLargeTitleFont:UIFont = .appfont(size: 34)
    public var navLargeTitleProgress:CGFloat = 120
    public var navLargeTitleBarHeight:CGFloat = 52
    public var navTitleTextColor:UIColor = PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white)
    public var navBackgroundColor:UIColor = PTDarkModeOption.colorLightDark(lightColor: UIColor(hexString:"#eeeff4") ?? UIColor(white: 0.933, alpha: 1), darkColor: .black)
    public var hidesBarsOnSwipe:Bool = false
    public var navGradientColors:[UIColor] = []
    public var bavTitleContainerHeight:CGFloat = 32
    @PTClampedPropertyWrapper(range:0...CGFloat.kNavBarHeight) public var navBarButtonSize:CGFloat = 32
    public var navBarButton26Mode:Bool = true

    //MARK: 权限请求配置
    public var permissionTitleFont:UIFont = .appfont(size: 16,bold:true)
    public var permissionTitleColor:UIColor = .black
    public var permissionSubtitleFont:UIFont = .appfont(size: 14)
    public var permissionSubtitleColor:UIColor = .black
    public var permissionDeniedColor:UIColor = .red
    public var permissionNotSupportColor:UIColor = .lightGray
    public var permissionAuthorizedButtonFont:UIFont = .appfont(size: 14)
    public var permissionCellTitleFont:UIFont = .appfont(size: 14)
    public var permissionCellTitleTextColor:UIColor = .black
    public var permissionCellSubtitleFont:UIFont = .appfont(size: 12)
    public var permissionCellSubtitleTextColor:UIColor = .black
    
    //MARK: Collection
    public var decorationBackgroundColor:UIColor = UIColor.white
    public var decorationBackgroundCornerRadius:CGFloat = CGFloat.ScaleW(w: 10)
    public var baseCellHeight:CGFloat = CGFloat.ScaleW(w: 54)
    public var baseCellBackgroundColor:UIColor = PTDarkModeOption.colorLightDark(lightColor: .white, darkColor: .Black25PercentColor)
    //MARK: ScreenShot
    public var screenShotShare:Any = UIImage(.square.andPencil) as Any
    public var screenShotFeedback:Any = UIImage(.square.andArrowUp) as Any

    //MARK: App的隐私连接
    public var privacyURL:String = "https://www.qq.com"
    public var privacyNameFont:UIFont = .appfont(size: 13)

    // English: Web-image loading options are shared by the Core image helpers.
    // Español: Las opciones de carga de imágenes web se comparten entre los auxiliares de imágenes de Core.
    // 中文：Core 图片辅助能力共用网络图片加载配置。
    public var loadImageRetryMaxCount:Int = 3
    public var loadImageRetryInerval:TimeInterval = 2
    // English: Build web-image options from the current app configuration.
    // Español: Construye las opciones de imágenes web a partir de la configuración actual de la aplicación.
    // 中文：根据当前应用配置构建网络图片加载选项。
    public func webImageLoadOptions(maxCount:Int? = nil,
                                    retryInterval:TimeInterval? = nil) -> KingfisherOptionsInfo {
        if let provider = PTUIKitRuntimeHooks.webImageOptionsProvider {
            return provider(maxCount, retryInterval)
        }
        let maxC = maxCount ?? PTAppBaseConfig.share.loadImageRetryMaxCount
        let retry = retryInterval ?? PTAppBaseConfig.share.loadImageRetryInerval
        return [KingfisherOptionsInfoItem.cacheOriginalImage,KingfisherOptionsInfoItem.backgroundDecode,KingfisherOptionsInfoItem.retryStrategy(DelayRetryStrategy(maxRetryCount: maxC, retryInterval: .seconds(retry)))]
    }

    @available(*, deprecated, renamed: "webImageLoadOptions(maxCount:retryInterval:)", message: "Use webImageLoadOptions(maxCount:retryInterval:) instead")
    public func gobalWebImageLoadOption(maxCount:Int? = nil,
                                        retryInterval:TimeInterval? = nil) -> KingfisherOptionsInfo {
        webImageLoadOptions(maxCount: maxCount, retryInterval: retryInterval)
    }
    
    //MARK: 在AppStore上用来检测更新的AppID
    public var appID:String = ""
    
    //MARK: 錯誤上傳地址
    public var MXMetricKitUploadAddress = ""
    
    public var playerBackItemImage:UIImage = UIImage(.chevron.left)
    public var playerPlayItemPlayImage:UIImage = UIImage(.play)
    public var playerPlayItemPauseImage:UIImage = UIImage(.pause)
    
    public var videoCache:Bool = false
    
    public var tabNormalFont:UIFont = .systemFont(ofSize: 11)
    public var tabSelectedFont:UIFont = .systemFont(ofSize: 11)
    public var tabNormalColor:UIColor = .gray
    public var tabSelectedColor:UIColor = .systemBlue
    public var tabBadgeFont:UIFont = .systemFont(ofSize: 10)
    public var tabBadgeBorderHeight:CGFloat = 1
    public var tabBadgeBorderColor:UIColor = .white
    public var tabTopSpacing:CGFloat = 5
    public var tabBottomSpacing:CGFloat = 5
    public var tabContentSpacing:CGFloat = 2
    public var tab26BottomSpacing:CGFloat = 15
    public var tab26Mode:Bool = false
    public var tabSelectedMetail:Bool = false
    // English: Resizes media or custom content; positive insets shrink it and negative insets expand it.
    // Español: Cambia el tamaño del contenido multimedia o personalizado; los insets positivos reducen y los negativos amplían.
    // 中文：调整媒体或自定义内容的实际尺寸；正值缩小，负值放大，不改变选中背景。
    public var tabItemContentInsets: UIEdgeInsets = .zero
    // English: Translates the icon and title together without resizing either one.
    // Español: Desplaza juntos el icono y el título sin cambiar su tamaño.
    // 中文：整体平移图标和标题，不改变二者尺寸。
    public var tabItemContentOffset: UIOffset = .zero
    // English: Controls only the selected surface frame on all four sides.
    // Español: Controla únicamente el marco de la superficie seleccionada en sus cuatro lados.
    // 中文：只控制选中背景四个方向的内缩。
    public var tabSelectedMetailInsets: UIEdgeInsets = UIEdgeInsets(top: 0, left: 5, bottom: 0, right: 5)
    // English: Selects the shared TabBar surface policy; automatic follows the current system appearance.
    // Español: Selecciona la política de superficie compartida del TabBar; automático sigue la apariencia del sistema.
    // 中文：选择统一的 TabBar 表面策略；automatic 会跟随当前系统外观。
    @nonobjc public var tabBarVisualStyle: PTVisualStyle = .automatic
    @nonobjc public var tabBarAdaptiveConfiguration = PTTabBarAdaptiveConfiguration()
    @nonobjc public var tabBarSelectionAnimationConfiguration = PTTabBarSelectionAnimationConfiguration()
    public var tabSelectedMetailColor:UIColor = .lightGray
    // English: Overrides the selected surface style; nil keeps the legacy TabBar visual style inheritance.
    // Español: Sobrescribe el estilo de la superficie seleccionada; nil conserva la herencia visual heredada del TabBar.
    // 中文：覆盖选中背景的表面样式；nil 保持旧版跟随 TabBar 整体视觉样式的行为。
    public var tabSelectedMetailStyle: PTVisualStyle? = nil
    // English: Legacy alias for the horizontal selection inset; kept source-compatible during 5.x.
    // Español: Alias heredado para el inset horizontal de selección; conserva la compatibilidad durante 5.x.
    // 中文：选中背景水平内缩的旧别名，5.x 期间保持源码兼容。
    @available(*, deprecated, message: "Use tabSelectedMetailInsets instead.")
    public var tabSelectedMetailLRSpacing: CGFloat {
        get { tabSelectedMetailInsets.left }
        set {
            tabSelectedMetailInsets.left = newValue
            tabSelectedMetailInsets.right = newValue
        }
    }
    public var tabbarMetailMode:Bool = false
    public var tabbarCenterMetail:Bool = false
    public var tabbarCenterBGColor:UIColor = .clear
    public var tabbarCenterInsideOffset:CGFloat = 0
    public var tabbarCenterName:String = ""
    public var tabbarCenterNameFont:UIFont = .appfont(size: 10)
    public var tabbarCenterNameColor:UIColor = .black
    public var tabbarCenterNameContentSpacing:CGFloat = 2
    public var tabbarMiniSize:CGFloat = 56
    public var tabbarScrollEnabled:Bool = false
    public var tabbarScrollOffset:CGFloat = 20
    public var tabbarCenterButtonSize: CGFloat = 64
    public var tabbarBar26LRSpacing:CGFloat = 24.adapter
    
    public var tabbarRadius: CGFloat = 0
    public var tabbarTopLeft: CGFloat = 0
    public var tabbarTopRight: CGFloat = 0
    public var tabbarBottomLeft: CGFloat = 0
    public var tabbarBottomRight: CGFloat = 0
    public var tabbarCorner: UIRectCorner = .allCorners
    public var tabbarCapsule: Bool = false
    public var tabbarBorderWidth: CGFloat = 0
    public var tabbarBorderColor: UIColor = .clear
    public var tabbarShowValueLabel: Bool = false
    internal private(set) var hasExplicitTabBarValueLabelFont = false
    public var tabbarValueLabelFont: UIFont = .appfont(size: 10) {
        didSet { hasExplicitTabBarValueLabelFont = true }
    }
    public var tabbarValueLabelColor: UIColor = .systemBlue
    
    public var tabBarAccessoryHeight: CGFloat = 44
    public var tabBarAccessoryBottomSpacing: CGFloat = 10

    // English: New tab-bar controllers start with automatic UIKit capability detection.
    // Español: Los nuevos controladores TabBar comienzan con detección automática de capacidades de UIKit.
    // 中文：新的 TabBar 控制器默认使用 UIKit 能力自动检测。
    public var adaptiveBarPresentationPolicy: PTAdaptiveBarPresentationPolicy = .automatic
    public var adaptiveBarMinimumTouchTarget: CGFloat = 44
}
