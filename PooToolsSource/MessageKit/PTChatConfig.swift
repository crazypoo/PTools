//
//  PTChatConfig.swift
//  PooTools
//
//  Created by 邓杰豪 on 2024/3/31.
//

import UIKit
import MapKit
#if SWIFT_PACKAGE
import ptools
import PToolsSymbols
#endif

public extension UIImage {
    @objc func resizeImage() -> UIImage {
        let width = size.width
        let height = size.height
        guard width.isFinite, height.isFinite, width > 1, height > 1 else {
            return self
        }

        let horizontalInset = min(width * 0.35, (width - 1) / 2)
        let verticalInset = min(height * 0.35, (height - 1) / 2)
        return resizableImage(withCapInsets: UIEdgeInsets(top: verticalInset,
                                                          left: horizontalInset,
                                                          bottom: verticalInset,
                                                          right: horizontalInset))
    }
}

public final class PTMessageTextCustomAttTagModel {
    ///Example: \\xxxxx\\b
    public var tag:String = ""
    public var tagColor:DynamicColor = .systemGray
    public var tagSelectedColor:DynamicColor = .systemGray
    public init() {}
}

@objc public enum PTChatReadStatusVisibility: Int {
    case legacyAll, outgoingOnly, lastOutgoingOnly
}

@objc public enum PTChatReadStatusDisplayMode: Int {
    case text, icon, iconAndText, hidden
}

public struct PTChatTextMetrics {
    public let width: CGFloat
    public let height: CGFloat
    public let lineCount: Int
}

@MainActor
public struct PTChatReceiptPresentation {
    public let text: String?
    public let image: UIImage?
    public let color: UIColor
    public let font: UIFont
    public let height: CGFloat
    public let spacing: CGFloat
    public let accessibilityText: String?
    public var isHidden: Bool { height == 0 }

    public init(text: String?, image: UIImage?, color: UIColor, font: UIFont,
                height: CGFloat, spacing: CGFloat = 0, accessibilityText: String? = nil) {
        self.text = text; self.image = image; self.color = color; self.font = font
        self.height = height.isFinite ? max(0, height) : 0
        self.spacing = self.height > 0 && spacing.isFinite ? max(0, spacing) : 0
        self.accessibilityText = accessibilityText ?? text
    }
}

@MainActor
@objcMembers
public class PTChatConfig: NSObject {
    public static let share = PTChatConfig()
    
    // English: Base chat configuration shared by every message cell.
    // Español: Configuración base del chat compartida por cada celda de mensaje.
    // 中文：所有消息 Cell 共用的基础聊天配置。
    ///文本內容實際顯示最大的Width
    @MainActor public static var ChatContentShowMaxWidth: CGFloat {
        contentMaxWidth(containerWidth: 320)
    }

    // English: Calculate bubble width from the actual collection container, not the main screen.
    // Español: Calcula el ancho de la burbuja usando el contenedor real de la colección, no la pantalla principal.
    // 中文：根据 CollectionView 的真实容器宽度计算气泡最大宽度，不再读取主屏幕尺寸。
    public static func contentMaxWidth(containerWidth: CGFloat) -> CGFloat {
        share.availableContentWidth(containerWidth: containerWidth)
    }

    public func availableContentWidth(containerWidth: CGFloat) -> CGFloat {
        let width = containerWidth.isFinite && containerWidth > 0 ? containerWidth : 320
        return max(1, width - messageUserIconSize - userIconFixelSpace - PTChatBaseCell.dataContentWaitImageInset - PTChatBaseCell.waitImageRightInset - PTChatBaseCell.waitImageSize - PTChatBaseCell.dataContentUserIconInset)
    }
    ///設置持有人ID
    public var imOwnerId:String = ""
    @PTClampedPropertyWrapper(range:10...120) public var messageExpTime: Int = 60

    class public func timeExp(expTime:Date) -> Bool {
        
        let newExpTime = expTime.addingTimeInterval(TimeInterval(PTChatConfig.share.messageExpTime))
        let current = Date()
        if current >= newExpTime {
            return true
        } else {
            return false
        }
    }
    
    /// 顶部偏移
    public var chatTopFixel:CGFloat = 0
    /// 底部偏移
    public var chatBottomFixel:CGFloat = 0
    //MARK: System message
    ///系統時間字體大小
    public var chatTimeFont:UIFont = .appfont(size: 13)
    ///系統時間字體顏色
    public var chatTimeColor:UIColor = UIColor(hexString: "919191") ?? .secondaryLabel
    ///系統时间的左右间距
    @PTClampedPropertyWrapper(range:5...20) public var chatTimeContentFixel:CGFloat = 5
    ///系統時間背景颜色
    public var chatTimeBackgroundColor:UIColor = UIColor(hexString: "cacaca") ?? .tertiarySystemFill
    ///系統內容字體大小
    public var chatSystemMessageFont:UIFont = .appfont(size: 13)
    ///系統內容字體顏色
    public var chatSystemMessageColor:UIColor = UIColor(hexString: "919191") ?? .secondaryLabel
    ///系統時間文字間隔
    public var chatSystemTimeLineSpace:NSNumber = 2
    ///系統內容文字間隔
    public var chatSystemContentLineSpace:NSNumber = 2


    //MARK: Message base
    ///消息頭像大小
    @PTClampedPropertyWrapper(range:44...88) open var messageUserIconSize: CGFloat = 44
    ///是否顯示時間
    public var showTimeLabel:Bool = true
    ///是否顯示用戶名
    public var showSenderName:Bool = true
    ///用戶名字字體
    public var senderNameFont:UIFont = .appfont(size: 13)
    ///用戶名字顏色
    public var senderNameColor:UIColor = UIColor(hexString: "919191") ?? .secondaryLabel
    public var senderNameBackgroundColor:UIColor = .clear
    public var receiverNameColor:UIColor = UIColor(hexString: "919191") ?? .secondaryLabel
    public var receiverNameBackgroundColor:UIColor = .clear
    public var userIconTopSpacing:CGFloat = 0
    ///頭像到邊的距離
    public var userIconFixelSpace:CGFloat = 10
    ///自己消息的聊天氣泡
    public var chatMeBubbleImage:UIImage = UIColor.white.createImageWithColor().transformImage(size: CGSize(width: 55, height: 55))
    ///自己消息的聊天Hightlight氣泡
    public var chatMeHighlightedBubbleImage:UIImage = DynamicColor.white.lightened(amount: 0.8).createImageWithColor().transformImage(size: CGSize(width: 55, height: 55))
    ///別人消息的聊天氣泡
    public var chatOtherBubbleImage:UIImage = UIColor.systemBlue.createImageWithColor().transformImage(size: CGSize(width: 55, height: 55))
    ///別人消息的聊天Hightlight氣泡
    public var chatOtherHighlightedBubbleImage:UIImage = DynamicColor.systemBlue.lightened(amount: 0.8).createImageWithColor().transformImage(size: CGSize(width: 55, height: 55))
    ///等待消息的圖片
    public var chatWaitImage:UIImage = "📀".emojiToImage(emojiFont: .appfont(size: 20))
    ///異常消息的圖片
    public var chatWaitErrorImage:UIImage = "‼️".emojiToImage(emojiFont: .appfont(size: 20))
    ///已讀未讀開關
    public var showReadStatus:Bool = true
    ///已讀未讀字體
    public var readStatusFont:UIFont = .appfont(size: 13)
    ///已讀未讀顏色
    public var readStatusColor:UIColor = UIColor(hexString: "919191") ?? .secondaryLabel
    public var readStatusName:String = "Read"
    public var unreadStatusName:String = "unread"
    // Legacy defaults remain unchanged. Modern callers opt into outgoingOnly.
    public var readStatusVisibility: PTChatReadStatusVisibility = .legacyAll
    public var readStatusDisplayMode: PTChatReadStatusDisplayMode = .text
    public var readStatusReadColor: UIColor?
    public var readStatusUnreadColor: UIColor?
    public var readStatusUnknownColor: UIColor?
    public var readStatusReadImage: UIImage? = PTSymbolResolver.image(.checkmarkCircleFill)
    public var readStatusUnreadImage: UIImage? = PTSymbolResolver.image(.checkmarkCircle)
    public var readStatusSpacing: CGFloat = 0
    public var readStatusVerticalPadding: CGFloat = 10
    public var showReadTime = false
    public var showReadCount = false
    public var showUnknownReadStatus = false
    public var unknownReadStatusName = "Sent"
    public var hideReadStatusWhenSending = true
    public var hideReadStatusWhenFailed = true
    public var readStatusScalesWithDynamicType = false
    /// Wrap rather than truncate long receipt text. Dynamic Type also enables wrapping.
    public var readStatusWrapsText = false
    /// Opt in to list-owned expiration. Legacy direct-cell consumers keep their timer.
    public var managesSendTimeouts = false
    public var retryInPlace = false
    public var stopVoiceOnEndDisplay = true
    public var sendingAccessibilityText = "Sending"
    public var sendFailedAccessibilityText = "Send failed. Retry"
    public var resourceLoadingAccessibilityText = "Loading attachment"
    public var resourceFailedAccessibilityText = "Attachment unavailable"
    public var readStatusUseSemanticColors = false
    public var skipsUnchangedMessageReconfigure = false
    /// Legacy physical-right outgoing alignment remains the default.
    public var mirrorsMessageDirectionInRTL = false
    public private(set) var layoutConfigurationRevision: UInt64 = 0
    public private(set) var textMeasurementCount: UInt64 = 0
    public private(set) var textMeasurementCacheHits: UInt64 = 0
    public func resetMeasurementDiagnostics() { textMeasurementCount = 0; textMeasurementCacheHits = 0 }
    @nonobjc public var readStatusTextProvider: ((PTChatReadStatus) -> String)?
    @nonobjc public var readStatusEligibility: ((PTChatListModel) -> Bool)?
    @nonobjc public var readStatusPresentationProvider: ((PTChatListModel) -> PTChatReceiptPresentation?)?

    private struct TextMeasureKey: Hashable {
        let text: String
        let contentVersion: UInt64
        let font: String
        let pointSize: CGFloat
        let width: CGFloat
        let localeIdentifier: String
        let spacing: CGFloat
        let left: CGFloat
        let right: CGFloat
        let top: CGFloat
        let bottom: CGFloat
        let minimum: CGFloat
    }
    private var textMetricsCache: [TextMeasureKey: PTChatTextMetrics] = [:]

    public func clearMessageLayoutCache() {
        textMetricsCache.removeAll(keepingCapacity: false)
        layoutConfigurationRevision &+= 1
    }

    /// Shared bounded measurement used by both the built-in cell and list layout.
    @nonobjc public func textMetrics(for text: String, outgoing: Bool,
                                      containerWidth: CGFloat, contentVersion: UInt64 = 0,
                                      locale: Locale = .current) -> PTChatTextMetrics {
        let font = outgoing ? textMeMessageFont : textOtherMessageFont
        let edges = outgoing ? textOwnerContentEdges : textOtherContentEdges
        let available = availableContentWidth(containerWidth: containerWidth)
        let localeIdentifier = locale.identifier
        let key = TextMeasureKey(text: text, contentVersion: contentVersion, font: font.fontName,
                                 pointSize: font.pointSize, width: available,
                                 localeIdentifier: localeIdentifier, spacing: textLineSpace, left: edges.left,
                                 right: edges.right, top: edges.top, bottom: edges.bottom,
                                 minimum: contentBaseHeight)
        if let value = textMetricsCache[key] { textMeasurementCacheHits &+= 1; return value }
        textMeasurementCount &+= 1
        let horizontal = max(0, edges.left + edges.right)
        let measureWidth = max(1, available - horizontal)
        let lines = max(1, text.numberOfLines(font: font, labelShowWidth: measureWidth, lineSpacing: textLineSpace))
        let height = lines <= 1 ? max(contentBaseHeight, ceil(font.lineHeight))
            : max(contentBaseHeight, UIView.sizeFor(string: text, font: font,
                    lineSpacing: textLineSpace, width: measureWidth).height + max(0, edges.top + edges.bottom))
        let measured = UIView.sizeFor(string: text, font: font, lineSpacing: textLineSpace,
                                      height: contentBaseHeight).width + horizontal + 5
        let width = lines <= 1 ? min(available, max(1, measured)) : available
        let value = PTChatTextMetrics(width: width, height: height, lineCount: lines)
        if text.utf8.count <= 4096 {
            if textMetricsCache.count >= 256 { textMetricsCache.removeAll(keepingCapacity: true) }
            textMetricsCache[key] = value
        }
        return value
    }

    /// A complete content height with the same common chrome used by standard messages.
    @nonobjc public func messageHeight(for model: PTChatListModel, contentHeight: CGFloat,
                                       isLastOutgoing: Bool = true, containerWidth: CGFloat? = nil,
                                       traits: UITraitCollection? = nil) -> CGFloat {
        let time = showTimeLabel ? chatTimeFont.pointSize + 15 : 0
        let name = showSenderName ? senderNameFont.pointSize + 10 : 0
        let receipt = readStatusHeight(for: model, isLastOutgoing: isLastOutgoing, containerWidth: containerWidth, traits: traits)
        let safeContent = contentHeight.isFinite ? max(0, contentHeight) : contentBaseHeight
        return time + max(messageUserIconSize, name + safeContent + receipt)
            + timeTopSpace * 2 + userIconTopSpacing
    }

    /// Pass false for messages outside the last-outgoing selection.
    @nonobjc public func receiptPresentation(for model: PTChatListModel,
                                               isLastOutgoing: Bool = true, containerWidth: CGFloat? = nil,
                                               traits: UITraitCollection? = nil) -> PTChatReceiptPresentation {
        let legacy = readStatusVisibility == .legacyAll
        let font = readStatusScalesWithDynamicType
            ? UIFontMetrics(forTextStyle: .caption1).scaledFont(for: readStatusFont, compatibleWith: traits) : readStatusFont
        let hidden = PTChatReceiptPresentation(text: nil, image: nil, color: readStatusColor,
                                               font: font, height: 0, spacing: 0, accessibilityText: nil)
        guard showReadStatus, readStatusDisplayMode != .hidden, model.supportsReadReceipt,
              readStatusEligibility?(model) ?? true else { return hidden }
        if !legacy {
            guard !imOwnerId.isEmpty, model.isOutgoing(ownerId: imOwnerId),
                  readStatusVisibility != .lastOutgoingOnly || isLastOutgoing else { return hidden }
            if model.messageStatus == .Sending && hideReadStatusWhenSending { return hidden }
            if model.messageStatus == .Error && hideReadStatusWhenFailed { return hidden }
            if model.readStatus == .unknown && !showUnknownReadStatus { return hidden }
        }
        if let custom = readStatusPresentationProvider?(model) { return custom }
        let read = model.readStatus == .read
        let unknown = !legacy && model.readStatus == .unknown
        let displayStatus: PTChatReadStatus = legacy && model.readStatus == .unknown ? .unread : model.readStatus
        var title = readStatusTextProvider?(displayStatus) ?? (unknown ? unknownReadStatusName : (read ? readStatusName : unreadStatusName))
        if read && showReadTime, let time = model.readReceipt.readAt {
            title += " " + DateFormatter.localizedString(from: Date(timeIntervalSince1970: time),
                                                         dateStyle: .none, timeStyle: .short)
        }
        if showReadCount, let count = model.readReceipt.readCount,
           let total = model.readReceipt.recipientCount {
            title += " \(count)/\(total)"
        }
        let fallbackColor: UIColor = readStatusUseSemanticColors
            ? (read ? .label : .secondaryLabel) : readStatusColor
        let color = unknown ? (readStatusUnknownColor ?? fallbackColor)
            : (read ? readStatusReadColor : readStatusUnreadColor) ?? fallbackColor
        let image = unknown ? nil : (read ? readStatusReadImage : readStatusUnreadImage)
        let showImage = readStatusDisplayMode != .text
        let showText = readStatusDisplayMode != .icon || image == nil || unknown
        let spacing = readStatusSpacing.isFinite ? max(0, readStatusSpacing) : 0
        let padding = readStatusVerticalPadding.isFinite ? max(0, readStatusVerticalPadding) : 10
        let visibleImage = showImage ? image : nil
        let iconHeight = visibleImage?.size.height ?? 0
        var textHeight = showText ? font.lineHeight : 0
        if showText, readStatusWrapsText || readStatusScalesWithDynamicType, let containerWidth {
            let iconWidth = visibleImage?.size.width ?? 0
            let width = max(1, receiptMaximumWidth(containerWidth: containerWidth) - iconWidth - (visibleImage == nil ? 0 : 4))
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineBreakMode = .byCharWrapping
            textHeight = max(textHeight, ceil((title as NSString).boundingRect(
                with: CGSize(width: width, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: [.font: font, .paragraphStyle: paragraph], context: nil).height))
        }
        let rowHeight = max(textHeight, iconHeight, showImage && image != nil ? font.pointSize + 4 : 0) + padding
        // Preserve the original pointSize + 10 height for legacy text clients.
        let height = legacy && readStatusDisplayMode == .text && !readStatusScalesWithDynamicType && !readStatusWrapsText
            ? font.pointSize + padding : rowHeight
        return PTChatReceiptPresentation(text: showText ? title : nil,
                                         image: showImage ? image : nil, color: color, font: font,
                                         height: height, spacing: spacing, accessibilityText: title)
    }

    @nonobjc public func readStatusHeight(for model: PTChatListModel,
                                          isLastOutgoing: Bool = true, containerWidth: CGFloat? = nil,
                                          traits: UITraitCollection? = nil) -> CGFloat {
        let presentation = receiptPresentation(for: model, isLastOutgoing: isLastOutgoing, containerWidth: containerWidth, traits: traits)
        return presentation.height + presentation.spacing
    }
    public func receiptMaximumWidth(containerWidth: CGFloat) -> CGFloat {
        let width = containerWidth.isFinite && containerWidth > 0 ? containerWidth : 320
        return max(1, width - PTChatBaseCell.dataContentUserIconInset * 2)
    }
    /// Opt-in built-in receipt translations. Business clients may supply their own provider.
    public func useReadStatusLanguage(_ languageCode: String) {
        let language = languageCode.lowercased().replacingOccurrences(of: "_", with: "-")
        if language.hasPrefix("zh-hant") || language.hasPrefix("zh-tw") || language.hasPrefix("zh-hk") {
            readStatusName = "已讀"; unreadStatusName = "未讀"; unknownReadStatusName = "已傳送"
            sendingAccessibilityText = "傳送中"; sendFailedAccessibilityText = "傳送失敗，重試"
            resourceLoadingAccessibilityText = "正在載入附件"; resourceFailedAccessibilityText = "附件無法載入"
        } else if language.hasPrefix("zh") {
            readStatusName = "已读"; unreadStatusName = "未读"; unknownReadStatusName = "已发送"
            sendingAccessibilityText = "发送中"; sendFailedAccessibilityText = "发送失败，重试"
            resourceLoadingAccessibilityText = "正在加载附件"; resourceFailedAccessibilityText = "附件无法加载"
        } else if language.hasPrefix("es") {
            readStatusName = "Leído"; unreadStatusName = "No leído"; unknownReadStatusName = "Enviado"
            sendingAccessibilityText = "Enviando"; sendFailedAccessibilityText = "Error de envío. Reintentar"
            resourceLoadingAccessibilityText = "Cargando archivo adjunto"; resourceFailedAccessibilityText = "Archivo adjunto no disponible"
        } else {
            readStatusName = "Read"; unreadStatusName = "Unread"; unknownReadStatusName = "Sent"
            sendingAccessibilityText = "Sending"; sendFailedAccessibilityText = "Send failed. Retry"
            resourceLoadingAccessibilityText = "Loading attachment"; resourceFailedAccessibilityText = "Attachment unavailable"
        }
    }

    ///时间到顶的距离,默认5最大100
    @PTClampedPropertyWrapper(range:5...100) open var timeTopSpace: CGFloat = 5

    //MARK: Text message
    ///自己文本顏色
    public var textMeMessageColor:UIColor = .black
    ///自己文本字體
    public var textMeMessageFont:UIFont = .appfont(size: 15)
    ///別人文本顏色
    public var textOtherMessageColor:UIColor = .black
    ///別人文本字體
    public var textOtherMessageFont:UIFont = .appfont(size: 15)
    ///自己文本偏移設置
    public var textOwnerContentEdges:UIEdgeInsets = UIEdgeInsets(top: 20, left: 10, bottom: 20, right: 15)
    ///別人文本偏移設置
    public var textOtherContentEdges:UIEdgeInsets = UIEdgeInsets(top: 20, left: 15, bottom: 20, right: 15)
    ///文本字體間隔
    public var textLineSpace:CGFloat = 2
    ///設置聊天內容框最小Height
    @PTClampedPropertyWrapper(range:38...88) public var contentBaseHeight: CGFloat = 38
    ///#井号话题颜色
    public var hashtagColor:DynamicColor = .systemBlue
    public var hashtagSelectedColor:DynamicColor = .systemBlue
    ///China phone颜色
    public var chinaCellPhoneColor:DynamicColor = .BurntOrangeColor
    public var chinaCellPhoneSelectedColor:DynamicColor = .BurntOrangeColor
    ///URL颜色
    public var urlColor:DynamicColor = .SteelBlueColor
    public var urlSelectedColor:DynamicColor = .SteelBlueColor
    ///@颜色
    public var mentionColor:DynamicColor = .systemRed
    public var mentionSelectedColor:DynamicColor = .systemRed
    ///自定义标签文字内容
    public var customerTagModels:[PTMessageTextCustomAttTagModel] = []
    
    //MARK: Media message
    ///Media的Width大小
    @PTClampedPropertyWrapper(range:88...200) public var imageMessageImageWidth: CGFloat = 200
    ///Media的Height大小
    @PTClampedPropertyWrapper(range:88...200) public var imageMessageImageHeight: CGFloat = 200
    ///Media的Coner大小
    @PTClampedPropertyWrapper(range:0...100) public var imageMessageImageCorner: CGFloat = 5
    ///Media的Width大小
    @PTClampedPropertyWrapper(range:88...200) public var mediaMessageVideoWidth: CGFloat = 200
    ///Media的Height大小
    @PTClampedPropertyWrapper(range:88...200) public var mediaMessageVideoHeight: CGFloat = 200
    public var mediaPlayButton:UIImage = "▶️".emojiToImage(emojiFont: .appfont(size: 40))
    public var mediaDownloadImage:UIImage = "⏬️".emojiToImage(emojiFont: .appfont(size: 40))
    public var mediaDownloadPauseImage:UIImage = "🔁".emojiToImage(emojiFont: .appfont(size: 40))
    public var mediaPlayButtonSize:CGSize = .init(width: 34, height: 34)

    //MARK: Map message
    ///地圖Width大小
    @PTClampedPropertyWrapper(range:88...200) public var mapMessageImageWidth: CGFloat = 200
    ///地圖Height大小
    @PTClampedPropertyWrapper(range:88...200) public var mapMessageImageHeight: CGFloat = 200
    ///地圖Coner大小
    @PTClampedPropertyWrapper(range:0...100) public var mapMessageImageCorner: CGFloat = 5
    ///是否顯示建築
    public var showBuilding:Bool = true
    ///地圖的圖片縮放
    public var span:MKCoordinateSpan = MKCoordinateSpan(latitudeDelta: 0, longitudeDelta: 0)
    ///是否顯示POI
    public var showsPointsOfInterest: Bool = false
    ///地圖Pin
    public var mapCellPinImage:UIImage = "🧭".emojiToImage(emojiFont: .appfont(size: 40))
    
    //MARK: Voice message
    ///音頻Width大小
    @PTClampedPropertyWrapper(range:150...250) public var audioMessageImageWidth: CGFloat = 250
    ///播放按鈕
    public var playButtonImage:UIImage = UIImage(.play).withTintColor(.systemBlue)
    ///暫停按鈕
    public var pauseButtonImage:UIImage = UIImage(.pause).withTintColor(.systemBlue)
    ///時間字體
    public var durationFont:UIFont = .appfont(size: 14)
    ///時間字體顏色
    public var durationColor:UIColor = .systemBlue
    ///Progress顏色
    public var progressColor:UIColor = .systemBlue
    
    //MARK: Typing message
    public var dotColor:UIColor = .lightGray
    
    //MARK: File message
    public var fileNameFont:UIFont = .appfont(size: 18,bold: true)
    public var fileNameColor:UIColor = .black
    public var fileSizeFont:UIFont = .appfont(size: 13)
    public var fileSizeColor:UIColor = .lightGray
    @PTClampedPropertyWrapper(range:0...15) public var fileContentSpace: CGFloat = 2
    public var fileImage:UIImage = "📁".emojiToImage(emojiFont: .appfont(size: 40))
    public var yesterDayName:String = "昨天"
}
