//
//  PTMediaBrowserConfig.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 25/10/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import UIKit
#if SWIFT_PACKAGE
import ptools
#endif

public typealias PTViewerSaveBlock = (_ finish:Bool) -> Void
public typealias PTViewerIndexBlock = (_ dataIndex:Int) -> Void
public typealias PTViewerEXIndexBlock = (_ dataIndex:Int,_ image:UIImage?) -> Void
public typealias PTMediaBrowserActionCallback = @MainActor (_ dataIndex: Int, _ image: UIImage?) -> Void

@objc public enum PTViewerDataType:Int {
    case Normal
    case GIF
    case Video
    case FullView
    case ThreeD
    case LivePhoto
    case None
}

@objc public enum PTViewerActionType:Int {
    case All
    case Save
    case Delete
    case DIY
    case Empty
}

@MainActor
@objcMembers
public class PTMediaBrowserConfig: NSObject {
    public static let share = PTMediaBrowserConfig()

    // English: A browser copies this value once at construction. It avoids
    // reading the mutable compatibility singleton from cells and callbacks.
    // Español: El navegador copia este valor al construirse y no vuelve a leer
    // el singleton mutable desde celdas ni callbacks.
    // 中文：浏览器创建时复制此值，Cell 和回调不再读取可变的全局 singleton。
    @MainActor
    public struct Snapshot {
        public let titleColor: UIColor
        public let titleFont: UIFont
        public let viewerFont: UIFont
        public let viewerContentBackgroundColor: UIColor
        public let actionType: PTViewerActionType
        public let closeViewerImage: UIImage
        public let moreActionImage: UIImage
        public let playButtonImage: UIImage
        public let playButtonImageSize: CGSize
        public let moreActionEX: [String]
        public let moreActionCallbacks: [PTMediaBrowserActionCallback]
        public let iCloudDocumentName: String
        public let dynamicBackground: Bool
        public let showMore: String
        public let saveDesc: String
        public let deleteDesc: String
        public let actionTitle: String
        public let actionCancel: String
        public let imageReloadButton: String
        public let pageControlOption: PTMediaPageControlOption
        public let pageControlShow: Bool
        public let imageLongTapAction: Bool
        public let dismissY: CGFloat

        fileprivate init(configuration: PTMediaBrowserConfig) {
            titleColor = configuration.titleColor
            titleFont = configuration.titleFont
            viewerFont = configuration.viewerFont
            viewerContentBackgroundColor = configuration.viewerContentBackgroundColor
            actionType = configuration.actionType
            closeViewerImage = (configuration.closeViewerImage.copy() as? UIImage) ?? configuration.closeViewerImage
            moreActionImage = (configuration.moreActionImage.copy() as? UIImage) ?? configuration.moreActionImage
            playButtonImage = (configuration.playButtonImage.copy() as? UIImage) ?? configuration.playButtonImage
            playButtonImageSize = configuration.playButtonImageSize
            moreActionEX = Array(configuration.moreActionEX)
            moreActionCallbacks = Array(configuration.moreActionCallbacks)
            iCloudDocumentName = configuration.iCloudDocumentName
            dynamicBackground = configuration.dynamicBackground
            showMore = configuration.showMore
            saveDesc = configuration.saveDesc
            deleteDesc = configuration.deleteDesc
            actionTitle = configuration.actionTitle
            actionCancel = configuration.actionCancel
            imageReloadButton = configuration.imageReloadButton
            pageControlOption = configuration.pageControlOption
            pageControlShow = configuration.pageControlShow
            imageLongTapAction = configuration.imageLongTapAction
            dismissY = configuration.dismissY
        }
    }

    @nonobjc public func makeSnapshot() -> Snapshot {
        Snapshot(configuration: self)
    }
    ///内容的文字颜色
    public var titleColor:UIColor = UIColor.white
    ///标题字体
    public var titleFont:UIFont = UIFont.systemFont(ofSize: 24)
    ///内容字体
    public var viewerFont:UIFont = UIFont.systemFont(ofSize: 13)
    ///内容的容器背景颜色
    public var viewerContentBackgroundColor:UIColor = .clear
    ///操作方式
    public var actionType:PTViewerActionType = .All
    ///关闭页面按钮图片连接/名字
    public var closeViewerImage:UIImage = "❌".emojiToImage(emojiFont: .appfont(size: 20))
    ///更多操作按钮图片连接/名字
    public var moreActionImage:UIImage = "🗃️".emojiToImage(emojiFont: .appfont(size: 20))
    ///播放按钮
    public var playButtonImage:UIImage = "▶️".emojiToImage(emojiFont: .appfont(size: 44))
    public var playButtonImageSize:CGSize = .init(width: 44, height: 44)

    ///更多功能扩展,如果选择全部,则默认保存0删除1........
    public var moreActionEX:[String] = []
    /// Optional callbacks owned by this configuration snapshot. Existing
    /// callers can continue to use the controller's callback properties.
    @nonobjc public var moreActionCallbacks:[PTMediaBrowserActionCallback] = []
    ///iCloudDocumentName
    public var iCloudDocumentName:String = ""
    ///背景模糊
    public var dynamicBackground:Bool = false
    private var showMoreOverride: String?
    ///更多文字设置
    public var showMore: String {
        get { showMoreOverride ?? "...\("PT More".localized())" }
        set { showMoreOverride = newValue }
    }
    private var saveDescOverride: String?
    ///保存
    public var saveDesc: String {
        get { saveDescOverride ?? "PT Media save".localized() }
        set { saveDescOverride = newValue }
    }
    private var deleteDescOverride: String?
    ///删除
    public var deleteDesc: String {
        get { deleteDescOverride ?? "PT Media delete".localized() }
        set { deleteDescOverride = newValue }
    }
    private var actionTitleOverride: String?
    ///ActionSheet Title
    public var actionTitle: String {
        get { actionTitleOverride ?? "PT Media option".localized() }
        set { actionTitleOverride = newValue }
    }
    private var actionCancelOverride: String?
    ///ActionSheet Cancel
    public var actionCancel: String {
        get { actionCancelOverride ?? "PT Button cancel".localized() }
        set { actionCancelOverride = newValue }
    }
    private var imageReloadButtonOverride: String?
    ///Image reload
    public var imageReloadButton: String {
        get { imageReloadButtonOverride ?? "PT Image load fail".localized() }
        set { imageReloadButtonOverride = newValue }
    }

    public var pageControlOption:PTMediaPageControlOption = .scrolling
    
    public var pageControlShow:Bool = false
    
    public var imageLongTapAction:Bool = true

    public enum PTMediaPageControlOption:Int {
        case system
        case fill
        case pill
        case snake
        case image
        case scrolling
    }
    
    @PTClampedPropertyWrapper(range: 50...200) public var dismissY:CGFloat = 200
}
