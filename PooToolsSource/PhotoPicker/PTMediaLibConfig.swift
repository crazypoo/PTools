//
//  PTMediaLibConfig.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 28/11/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import Foundation
import Photos
import AVFoundation
import Accelerate
import MobileCoreServices
import UIKit
#if SWIFT_PACKAGE
import PToolsSymbols
#endif

#if SWIFT_PACKAGE
import ptools
import PooToolsImagePicker
#endif

let PTMaxImageWidth: CGFloat = 500

@objc public enum PTPhotoBrowserStyle: Int {
    /// The album list is embedded in the navigation of the thumbnail interface, click the drop-down display.
    case embedAlbumList
    
    /// The display relationship between the album list and the thumbnail interface is push.
    case externalAlbumList
}

// English: Image filters describe the supported PhotoKit image subtypes for one picker instance.
// Español: Los filtros de imagen describen los subtipos de PhotoKit admitidos por una instancia del selector.
// 中文：图片过滤器描述当前选择器实例支持的 PhotoKit 图片子类型。
public enum PTMediaLibImageFilter: Sendable, Equatable {
    case all
    case livePhotoOnly
    case regularImageOnly
}

// English: Camera options are value types so a picker never reads another screen's mutable camera settings.
// Español: Las opciones de cámara son tipos valor para que un selector nunca lea ajustes mutables de otra pantalla.
// 中文：相机配置使用值类型，避免选择器读取其他页面可变的相机设置。
public struct PTMediaLibCameraOptions: Sendable, Equatable {
    public var allowTakePhoto: Bool
    public var allowRecordVideo: Bool
    public var maxRecordDuration: Int

    public init(allowTakePhoto: Bool = true,
                allowRecordVideo: Bool = true,
                maxRecordDuration: Int = 20) {
        self.allowTakePhoto = allowTakePhoto
        self.allowRecordVideo = allowRecordVideo
        self.maxRecordDuration = max(1, maxRecordDuration)
    }
}

// English: Per-presenter selection options prevent temporary global configuration mutations.
// Español: Las opciones por presentador evitan mutaciones temporales de la configuración global.
// 中文：按实例保存的选择配置，避免临时修改全局配置。
public struct PTMediaLibSelectionOptions: Sendable, Equatable {
    public var allowSelectImage: Bool
    public var allowSelectVideo: Bool
    public var allowSelectGif: Bool
    // English: The picker owns the decode policy and passes it to the GIF decoder.
    // Español: El selector posee la política de decodificación y la pasa al decodificador GIF.
    // 中文：由当前 Picker 持有 GIF 解码策略并传给底层解码器。
    public var gifDecodeConfiguration: PTGIFDecodeConfiguration
    public var maxSelectCount: Int
    public var allowEditImage: Bool
    public var allowMixSelect: Bool
    public var allowTakePhotoInLibrary: Bool
    public var cameraOptions: PTMediaLibCameraOptions
    public var imageFilter: PTMediaLibImageFilter
    public var minVideoSelectCount: Int
    public var maxVideoSelectCount: Int
    public var minSelectVideoDuration: Int
    public var maxSelectVideoDuration: Int
    public var minSelectVideoDataSize: CGFloat
    public var maxSelectVideoDataSize: CGFloat
    public var downloadVideoBeforeSelecting: Bool
    public var allowEditVideo: Bool
    public var saveNewImageAfterEdit: Bool
    public var allowSelectOriginal: Bool
    public var alwaysRequestOriginal: Bool
    public var showSelectBtnWhenSingleSelect: Bool
    public var sortAscending: Bool
    public var cameraCellAtTop: Bool
    // English: Keep the PhotoKit cloud request timeout in the picker snapshot instead of reading Network state.
    // Español: Mantiene el tiempo de espera de iCloud en la instantánea del selector en lugar de leer el estado de Network.
    // 中文：将 iCloud 请求超时保存到选择器快照中，不再读取 Network 状态。
    public var iCloudRequestTimeout: TimeInterval

    public init(allowSelectImage: Bool = true,
                allowSelectVideo: Bool = true,
                allowSelectGif: Bool = true,
                maxSelectCount: Int = 9,
                allowEditImage: Bool = true,
                allowMixSelect: Bool = true,
                allowTakePhotoInLibrary: Bool = true,
                cameraOptions: PTMediaLibCameraOptions = PTMediaLibCameraOptions(),
                imageFilter: PTMediaLibImageFilter = .all,
                minVideoSelectCount: Int = 0,
                maxVideoSelectCount: Int = 0,
                minSelectVideoDuration: Int = 0,
                maxSelectVideoDuration: Int = 120,
                minSelectVideoDataSize: CGFloat = 0,
                maxSelectVideoDataSize: CGFloat = .greatestFiniteMagnitude,
                downloadVideoBeforeSelecting: Bool = false,
                allowEditVideo: Bool = false,
                saveNewImageAfterEdit: Bool = true,
                allowSelectOriginal: Bool = true,
                alwaysRequestOriginal: Bool = false,
                showSelectBtnWhenSingleSelect: Bool = false,
                sortAscending: Bool = false,
                cameraCellAtTop: Bool = true,
                iCloudRequestTimeout: TimeInterval = 20,
                gifDecodeConfiguration: PTGIFDecodeConfiguration) {
        self.allowSelectImage = allowSelectImage
        self.allowSelectVideo = allowSelectVideo
        self.allowSelectGif = allowSelectGif
        self.gifDecodeConfiguration = gifDecodeConfiguration
        self.maxSelectCount = max(1, maxSelectCount)
        self.allowEditImage = allowEditImage
        self.allowMixSelect = allowMixSelect
        self.allowTakePhotoInLibrary = allowTakePhotoInLibrary
        self.cameraOptions = cameraOptions
        self.imageFilter = imageFilter
        self.minVideoSelectCount = min(self.maxSelectCount, max(0, minVideoSelectCount))
        self.maxVideoSelectCount = max(0, min(self.maxSelectCount, maxVideoSelectCount))
        self.minSelectVideoDuration = max(0, minSelectVideoDuration)
        self.maxSelectVideoDuration = max(0, maxSelectVideoDuration)
        self.minSelectVideoDataSize = max(0, minSelectVideoDataSize)
        self.maxSelectVideoDataSize = max(0, maxSelectVideoDataSize)
        self.downloadVideoBeforeSelecting = downloadVideoBeforeSelecting
        self.allowEditVideo = allowEditVideo
        self.saveNewImageAfterEdit = saveNewImageAfterEdit
        self.allowSelectOriginal = allowSelectOriginal
        self.alwaysRequestOriginal = alwaysRequestOriginal
        self.showSelectBtnWhenSingleSelect = showSelectBtnWhenSingleSelect
        self.sortAscending = sortAscending
        self.cameraCellAtTop = cameraCellAtTop
        self.iCloudRequestTimeout = max(0.1, iCloudRequestTimeout)
    }

    // English: Preserve the 6.0.0 initializer signature while allowing newer
    // callers to use the explicit GIF configuration overload above.
    // Español: Conserva la firma del inicializador de 6.0.0 y permite que los
    // nuevos llamadores usen la sobrecarga de configuración GIF explícita.
    // 中文：保留 6.0.0 的初始化器签名，同时让新调用方使用上面的 GIF 配置重载。
    public init(allowSelectImage: Bool = true,
                allowSelectVideo: Bool = true,
                allowSelectGif: Bool = true,
                maxSelectCount: Int = 9,
                allowEditImage: Bool = true,
                allowMixSelect: Bool = true,
                allowTakePhotoInLibrary: Bool = true,
                cameraOptions: PTMediaLibCameraOptions = PTMediaLibCameraOptions(),
                imageFilter: PTMediaLibImageFilter = .all,
                minVideoSelectCount: Int = 0,
                maxVideoSelectCount: Int = 0,
                minSelectVideoDuration: Int = 0,
                maxSelectVideoDuration: Int = 120,
                minSelectVideoDataSize: CGFloat = 0,
                maxSelectVideoDataSize: CGFloat = .greatestFiniteMagnitude,
                downloadVideoBeforeSelecting: Bool = false,
                allowEditVideo: Bool = false,
                saveNewImageAfterEdit: Bool = true,
                allowSelectOriginal: Bool = true,
                alwaysRequestOriginal: Bool = false,
                showSelectBtnWhenSingleSelect: Bool = false,
                sortAscending: Bool = false,
                cameraCellAtTop: Bool = true,
                iCloudRequestTimeout: TimeInterval = 20) {
        self.init(allowSelectImage: allowSelectImage,
                  allowSelectVideo: allowSelectVideo,
                  allowSelectGif: allowSelectGif,
                  maxSelectCount: maxSelectCount,
                  allowEditImage: allowEditImage,
                  allowMixSelect: allowMixSelect,
                  allowTakePhotoInLibrary: allowTakePhotoInLibrary,
                  cameraOptions: cameraOptions,
                  imageFilter: imageFilter,
                  minVideoSelectCount: minVideoSelectCount,
                  maxVideoSelectCount: maxVideoSelectCount,
                  minSelectVideoDuration: minSelectVideoDuration,
                  maxSelectVideoDuration: maxSelectVideoDuration,
                  minSelectVideoDataSize: minSelectVideoDataSize,
                  maxSelectVideoDataSize: maxSelectVideoDataSize,
                  downloadVideoBeforeSelecting: downloadVideoBeforeSelecting,
                  allowEditVideo: allowEditVideo,
                  saveNewImageAfterEdit: saveNewImageAfterEdit,
                  allowSelectOriginal: allowSelectOriginal,
                  alwaysRequestOriginal: alwaysRequestOriginal,
                  showSelectBtnWhenSingleSelect: showSelectBtnWhenSingleSelect,
                  sortAscending: sortAscending,
                  cameraCellAtTop: cameraCellAtTop,
                  iCloudRequestTimeout: iCloudRequestTimeout,
                  gifDecodeConfiguration: .default)
    }

    public static let singleImage = PTMediaLibSelectionOptions(
        allowSelectImage: true,
        allowSelectVideo: false,
        allowSelectGif: false,
        maxSelectCount: 1,
        allowEditImage: false,
        allowMixSelect: false,
        allowTakePhotoInLibrary: false,
        cameraOptions: PTMediaLibCameraOptions(allowTakePhoto: false, allowRecordVideo: false),
        allowEditVideo: false
    )

    // English: Snapshot the legacy singleton only once when a picker is created.
    // Español: Captura el singleton heredado una sola vez al crear el selector.
    // 中文：创建选择器时只读取一次旧版全局单例配置。
    @MainActor
    public static func current() -> PTMediaLibSelectionOptions {
        let config = PTMediaLibConfig.share
        let imageFilter: PTMediaLibImageFilter
        if config.allowOnlySelectLivePhoto {
            imageFilter = .livePhotoOnly
        } else if config.allowOnlySelectRegularImage {
            imageFilter = .regularImageOnly
        } else {
            imageFilter = .all
        }

        let allowsImage = config.allowSelectImage || config.allowOnlySelectLivePhoto || config.allowOnlySelectRegularImage
        return PTMediaLibSelectionOptions(
            allowSelectImage: allowsImage,
            allowSelectVideo: config.allowSelectVideo,
            allowSelectGif: config.allowSelectGif,
            maxSelectCount: config.maxSelectCount,
            allowEditImage: config.allowEditImage,
            allowMixSelect: config.allowMixSelect,
            allowTakePhotoInLibrary: config.allowTakePhotoInLibrary,
            cameraOptions: PTMediaLibCameraOptions(
                allowTakePhoto: config.cameraConfiguration.allowTakePhoto,
                allowRecordVideo: config.cameraConfiguration.allowRecordVideo,
                maxRecordDuration: config.maxRecordDuration
            ),
            imageFilter: imageFilter,
            minVideoSelectCount: config.minVideoSelectCount,
            maxVideoSelectCount: config.maxVideoSelectCount,
            minSelectVideoDuration: config.minSelectVideoDuration,
            maxSelectVideoDuration: config.maxSelectVideoDuration,
            minSelectVideoDataSize: config.minSelectVideoDataSize,
            maxSelectVideoDataSize: config.maxSelectVideoDataSize,
            downloadVideoBeforeSelecting: config.downloadVideoBeforeSelecting,
            allowEditVideo: config.allowEditVideo,
            saveNewImageAfterEdit: config.saveNewImageAfterEdit,
            allowSelectOriginal: config.allowSelectOriginal,
            alwaysRequestOriginal: config.alwaysRequestOriginal,
            showSelectBtnWhenSingleSelect: config.showSelectBtnWhenSingleSelect,
            sortAscending: PTMediaLibUIConfig.share.sortAscending,
            cameraCellAtTop: PTMediaLibUIConfig.share.shortIsTop,
            iCloudRequestTimeout: config.iCloudRequestTimeout
        )
    }
}

@MainActor
@objcMembers
public class PTMediaLibConfig:NSObject {
    public static let share = PTMediaLibConfig()

    // English: A picker can own this mutable configuration; share remains the legacy default.
    // Español: Un selector puede poseer esta configuración mutable; share conserva el valor heredado.
    // 中文：每个 Picker 可以持有独立可变配置，share 继续作为旧版默认入口。
    public override init() {
        super.init()
    }
        
    public typealias KBUnit = CGFloat
    
    @PTClampedPropertyWrapper(range: 1...5) public var videoDownloadBorderWidth:CGFloat = 1.5
    
    /// Whether to callback directly after taking a photo. Defaults to false.
    public var callbackDirectlyAfterTakingPhoto = false

    /// Photo sorting method, the preview interface is not affected by this parameter. Defaults to true.
    public var sortAscending = true

    /// Allow select Gif, it only controls whether it is displayed in Gif form.
    /// If value is false, the Gif logo is not displayed. Defaults to true.
    public var allowSelectGif = true

    /// Save the edited image to the album after editing. Defaults to true.
    public var saveNewImageAfterEdit = true

    /// Allow select full image. Defaults to true.
    public var allowSelectOriginal = true
    /// Always return the original photo.
    /// - warning: Only valid when `allowSelectOriginal = false`, Defaults to false.
    public var alwaysRequestOriginal = false

    /// The configuration for camera.
    public var cameraConfiguration = PTCameraConfig()

    private var pri_allowTakePhotoInLibrary = true
    /// Allow take photos in the album. Defaults to true.
    /// - warning: If allowTakePhoto and allowRecordVideo are both false, it will not be displayed.
    public var allowTakePhotoInLibrary: Bool {
        get {
            pri_allowTakePhotoInLibrary && (cameraConfiguration.allowTakePhoto || cameraConfiguration.allowRecordVideo)
        }
        set {
            pri_allowTakePhotoInLibrary = newValue
        }
    }
    
    ///允许选择图片
    public var allowSelectImage = true
    ///允许选择视频
    public var allowSelectVideo = true
    ///只允许选择LivePhoto
    public var allowOnlySelectLivePhoto = false
    ///只允许选择Photo
    open var allowOnlySelectRegularImage = false

    /// Whether to use custom camera. Defaults to true.
    public var useCustomCamera = true

    public var maxPreviewCount = 9
    public var allowMixSelect = true
    private var pri_maxSelectCount = 9
    /// Anything superior than 1 will enable the multiple selection feature. Defaults to 9.
    public var maxSelectCount: Int {
        get {
            pri_maxSelectCount
        }
        set {
            pri_maxSelectCount = max(1, newValue)
        }
    }
    private var pri_minVideoSelectCount = 0
    /// A count for video min selection. Defaults to 0.
    /// - warning: Only valid in mix selection mode. (i.e. allowMixSelect = true)
    public var minVideoSelectCount: Int {
        get {
            min(maxSelectCount, max(pri_minVideoSelectCount, 0))
        }
        set {
            pri_minVideoSelectCount = newValue
        }
    }

    private var pri_maxVideoSelectCount = 0
    /// A count for video max selection. Defaults to 0.
    /// - warning: Only valid in mix selection mode. (i.e. allowMixSelect = true)
    public var maxVideoSelectCount: Int {
        get {
            if pri_maxVideoSelectCount <= 0 {
                return maxSelectCount
            } else {
                return max(minVideoSelectCount, min(pri_maxVideoSelectCount, maxSelectCount))
            }
        }
        set {
            pri_maxVideoSelectCount = newValue
        }
    }

    /// In single selection mode, whether to display the selection button. Defaults to false.
    public var showSelectBtnWhenSingleSelect = false
    public var didDeselectAsset: ((PHAsset) -> Void)?
    public var canSelectAsset: ((PHAsset) -> Bool)?
    /// This block will be called when selecting an asset.
    public var didSelectAsset: ((PHAsset) -> Void)?

    private var pri_maxRecordDuration: Int = 20
    /// Maximum recording duration. Defaults to 20, minimum is 1.
    public var maxRecordDuration: Int {
        get {
            pri_maxRecordDuration
        }
        set {
            pri_maxRecordDuration = max(1, newValue)
        }
    }
    
#if POOTOOLS_FILTERCAMERA
    /// Allow to choose the maximum duration of the video. Defaults to 120.
    public var maxSelectVideoDuration: PTCameraFilterConfig.Second = 120
    /// Allow to choose the minimum duration of the video. Defaults to 0.
    public var minSelectVideoDuration: PTCameraFilterConfig.Second = 0
#else
    /// Allow to choose the maximum duration of the video. Defaults to 120.
    public var maxSelectVideoDuration: Int = 120
    /// Allow to choose the minimum duration of the video. Defaults to 0.
    public var minSelectVideoDuration: Int = 0
#endif
    /// Allow to choose the maximum data size of the video. Defaults to infinite.
    public var maxSelectVideoDataSize: PTMediaLibConfig.KBUnit = .greatestFiniteMagnitude
    
    /// Allow to choose the minimum data size of the video. Defaults to 0 KB.
    public var minSelectVideoDataSize: PTMediaLibConfig.KBUnit = 0
    public var downloadVideoBeforeSelecting = false
    // English: Configure the maximum wait for an iCloud video before the picker reports a timeout.
    // Español: Configura la espera máxima de un vídeo de iCloud antes de informar un tiempo de espera agotado.
    // 中文：配置 iCloud 视频在选择器报告超时前的最大等待时间。
    public var iCloudRequestTimeout: TimeInterval = 20
    /// After selecting a image/video in the thumbnail interface, enter the editing interface directly. Defaults to false.
    /// - discussion: Editing image is only valid when allowEditImage is true and maxSelectCount is 1.
    /// Editing video is only valid when allowEditVideo is true and maxSelectCount is 1.
    public var editAfterSelectThumbnailImage = false
    private var pri_allowEditImage = true
    public var allowEditImage: Bool {
        get {
            pri_allowEditImage
        }
        set {
            pri_allowEditImage = newValue
        }
    }
    /// - warning: The video can only be edited when no photos are selected, or only one video is selected, and the selection callback is executed immediately after editing is completed.
    private var pri_allowEditVideo = false
    public var allowEditVideo: Bool {
        get {
            pri_allowEditVideo
        }
        set {
            pri_allowEditVideo = newValue
        }
    }
    public var cropVideoAfterSelectThumbnail = true
}

@MainActor
public class PTMediaLibUIConfig:NSObject {
    public static let share = PTMediaLibUIConfig()

    private var localizedTextOverrides: [String: String] = [:]

    // English: UI settings can be scoped to one picker instance while retaining shared compatibility.
    // Español: Los ajustes de UI pueden limitarse a una instancia del selector y mantener la compatibilidad compartida.
    // 中文：UI 配置可以按 Picker 实例隔离，同时保留 shared 兼容入口。
    public override init() {
        super.init()
    }
    
    public var sortAscending = false
    public var style: PTPhotoBrowserStyle = .embedAlbumList
    public var animateSelectBtnWhenSelectInThumbVC = false
    public var showInvalidMask = true
    public var shortIsTop:Bool = true
    
    /*
     Lib
     */
    public var alertTitle: String {
        get { localizedText("PT Alert Opps") }
        set { localizedTextOverrides["PT Alert Opps"] = newValue }
    }
    public var alertDoingTitle: String {
        get { localizedText("PT Alert Doning") }
        set { localizedTextOverrides["PT Alert Doning"] = newValue }
    }
    public var takePhotoError: String {
        get { localizedText("PT Photo picker can not take photo") }
        set { localizedTextOverrides["PT Photo picker can not take photo"] = newValue }
    }
    public var cameraError: String {
        get { localizedText("PT Photo picker bad") }
        set { localizedTextOverrides["PT Photo picker bad"] = newValue }
    }
    public var saveImageError: String {
        get { localizedText("PT Photo picker save image error") }
        set { localizedTextOverrides["PT Photo picker save image error"] = newValue }
    }
    public var saveVideoError: String {
        get { localizedText("PT Photo picker save video error") }
        set { localizedTextOverrides["PT Photo picker save video error"] = newValue }
    }
    public var downloadTimeOutError: String {
        get { localizedText("PT Photo picker time out") }
        set { localizedTextOverrides["PT Photo picker time out"] = newValue }
    }
    public var mediaCoutError: String {
        get { localizedText("PT Photo picker select cout more than") }
        set { localizedTextOverrides["PT Photo picker select cout more than"] = newValue }
    }
    public var videoTimeMoreError: String {
        get { localizedText("PT Photo picker video time more than") }
        set { localizedTextOverrides["PT Photo picker video time more than"] = newValue }
    }
    public var videoTimeLessError: String {
        get { localizedText("PT Photo picker video time less than") }
        set { localizedTextOverrides["PT Photo picker video time less than"] = newValue }
    }
    public var videoSizeMoreError: String {
        get { localizedText("PT Photo picker video size more than") }
        set { localizedTextOverrides["PT Photo picker video size more than"] = newValue }
    }
    public var videoSizeLessError: String {
        get { localizedText("PT Photo picker video size less than") }
        set { localizedTextOverrides["PT Photo picker video size less than"] = newValue }
    }
    public var mediaCount: String {
        get { localizedText("PT Photo picker selected count") }
        set { localizedTextOverrides["PT Photo picker selected count"] = newValue }
    }
    public var mediaCountMax: String {
        get { localizedText("PT Photo picker video select more than max") }
        set { localizedTextOverrides["PT Photo picker video select more than max"] = newValue }
    }
    public var mediaCountMin: String {
        get { localizedText("PT Photo picker video select less than min") }
        set { localizedTextOverrides["PT Photo picker video select less than min"] = newValue }
    }
    public var backImage:UIImage = "❌".emojiToImage(emojiFont: .appfont(size: 20))
    public var submitImage:UIImage = "✅".emojiToImage(emojiFont: .appfont(size: 20))
    public var arrowDownImage:UIImage = "🔽".emojiToImage(emojiFont: .appfont(size: 10))
    public var albumListNavName: String {
        get { localizedText("PT Photo picker album list title") }
        set { localizedTextOverrides["PT Photo picker album list title"] = newValue }
    }
    public var selectLibTitleFont:UIFont = .appfont(size: 15)
    public var selectLibSubTitleFont:UIFont = .appfont(size: 12)
    /// The theme color of framework.
    /// 框架主题色
    public var themeColor: UIColor = .purple
    public var selectedBorderColor:UIColor = UIColor.purple
    /*
     ImageCell
     */
    public var cellVideoTimeFont:UIFont = .appfont(size: 14)
    public var cellVideoImage:UIImage = UIImage(.video)
    public var cellLivePhotoImage:UIImage = UIImage(.livephoto)
    public var cellEditImage:UIImage = UIImage(.pencil)
    public var cellSelectedIndexFont:UIFont = .appfont(size: 12)
    /*
     AddImageCell
     */
    public var cameraImage:UIImage = "📸".emojiToImage(emojiFont: .appfont(size: 24))

    /*
     AlbumList
     */
    public var ablumListBackImage:UIImage = "❌".emojiToImage(emojiFont: .appfont(size: 20))
    public var albumEmptyImage:UIImage = UIImage(.exclamationmark.triangle)
    public var albumEmptyTitleFont:UIFont = .appfont(size: 20,bold: true)
    public var albumEmptyDescFont:UIFont = .appfont(size: 18)
    public var albumEmptyTitle: String {
        get { localizedText("PT Alert Opps") }
        set { localizedTextOverrides["PT Alert Opps"] = newValue }
    }
    public var albumEmptySubDesc: String {
        get { localizedText("PT Photo picker empty media") }
        set { localizedTextOverrides["PT Photo picker empty media"] = newValue }
    }

    /*
     AlbumCell
     */
    public var albumSelectedImage:UIImage = "✅".emojiToImage(emojiFont: .appfont(size: 15))
    public var albumCellTitleFont:UIFont = .appfont(size: 18,bold: true)
    public var albumCellDescFont:UIFont = .appfont(size: 14)

    /// Resets only localized defaults; non-text UI overrides are left intact.
    public func resetLocalizedTextOverrides() {
        localizedTextOverrides.removeAll(keepingCapacity: true)
    }

    private func localizedText(_ key: String) -> String {
        localizedTextOverrides[key] ?? key.localized()
    }
}

@MainActor
@objcMembers
public class PTCameraConfig: NSObject {
    private var pri_allowTakePhoto = true
    /// Allow taking photos in the camera (Need allowSelectImage to be true). Defaults to true.
    public var allowTakePhoto: Bool {
        get {
            pri_allowTakePhoto && PTMediaLibConfig.share.allowSelectImage
        }
        set {
            pri_allowTakePhoto = newValue
        }
    }
    
    private var pri_allowRecordVideo = true
    /// Allow recording in the camera (Need allowSelectVideo to be true). Defaults to true.
    public var allowRecordVideo: Bool {
        get {
            pri_allowRecordVideo && PTMediaLibConfig.share.allowSelectVideo
        }
        set {
            pri_allowRecordVideo = newValue
        }
    }
        
    /// Video resolution. Defaults to hd1920x1080.
    public var sessionPreset: AVCaptureSession.Preset = .hd1920x1080

        
    /// Camera flahs switch. Defaults to true.
    public var showFlashSwitch = true
    
    /// Whether to support switch camera. Defaults to true.
    public var allowSwitchCamera = true
}

public extension PTCameraConfig {
}

// MARK: chaining

public extension PTCameraConfig {
    @discardableResult
    func allowTakePhoto(_ value: Bool) -> PTCameraConfig {
        allowTakePhoto = value
        return self
    }
    
    @discardableResult
    func allowRecordVideo(_ value: Bool) -> PTCameraConfig {
        allowRecordVideo = value
        return self
    }
                
    @discardableResult
    func showFlashSwitch(_ value: Bool) -> PTCameraConfig {
        showFlashSwitch = value
        return self
    }
    
    @discardableResult
    func allowSwitchCamera(_ value: Bool) -> PTCameraConfig {
        allowSwitchCamera = value
        return self
    }
}
