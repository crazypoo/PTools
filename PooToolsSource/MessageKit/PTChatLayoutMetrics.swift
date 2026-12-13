import UIKit
import AVFoundation
import Photos
#if SWIFT_PACKAGE
import ptools
#endif

public struct PTChatLayoutCacheKey: Hashable, Sendable {
    public let content: String
    public let contentVersion: UInt64
    public let width: CGFloat
    public let font: String
    public let localeIdentifier: String

    public init(content: String, contentVersion: UInt64, width: CGFloat,
                font: String, localeIdentifier: String) {
        self.content = content
        self.contentVersion = contentVersion
        self.width = width
        self.font = font
        self.localeIdentifier = localeIdentifier
    }
}

public struct PTChatLayoutContext {
    public let containerWidth: CGFloat
    public let visibleRect: CGRect
    public let layoutDirection: UIUserInterfaceLayoutDirection
    public let contentSizeCategory: UIContentSizeCategory
    public let configurationRevision: UInt64

    public init(containerWidth: CGFloat, visibleRect: CGRect,
                layoutDirection: UIUserInterfaceLayoutDirection,
                contentSizeCategory: UIContentSizeCategory, configurationRevision: UInt64) {
        self.containerWidth = containerWidth.isFinite && containerWidth > 0 ? containerWidth : 320
        self.visibleRect = visibleRect
        self.layoutDirection = layoutDirection
        self.contentSizeCategory = contentSizeCategory
        self.configurationRevision = configurationRevision
    }
}

@MainActor
public extension PTChatConfig {
    @nonobjc func isVideoContent(_ content: Any?) -> Bool {
        if content is AVPlayerItem || content is AVAsset { return true }
        if let asset = content as? PHAsset { return asset.mediaType == .video }
        let raw = (content as? URL)?.absoluteString ?? (content as? String)
        guard let raw else { return false }
        switch raw.nsString.contentTypeForUrl() {
        case .MOV, .MP4, .ThreeGP: return true
        default: return false
        }
    }

    @nonobjc func contentSize(for model: PTChatListModel, containerWidth: CGFloat) -> CGSize {
        let available = availableContentWidth(containerWidth: containerWidth)
        func fitted(_ width: CGFloat, _ height: CGFloat) -> CGSize {
            let width = max(1, width)
            let ratio = min(1, available / width)
            return CGSize(width: width * ratio, height: max(1, ceil(height * ratio)))
        }
        switch model.messageType {
        case .Text:
            let metrics = textMetrics(for: model.msgContent as? String ?? "",
                                      outgoing: model.isOutgoing(ownerId: imOwnerId),
                                      containerWidth: containerWidth,
                                      contentVersion: model.contentRevision)
            return CGSize(width: metrics.width, height: metrics.height)
        case .Media:
            return isVideoContent(model.msgContent)
                ? fitted(mediaMessageVideoWidth, mediaMessageVideoHeight)
                : fitted(imageMessageImageWidth, imageMessageImageHeight)
        case .Map: return fitted(mapMessageImageWidth, mapMessageImageHeight)
        case .Voice: return CGSize(width: min(available, audioMessageImageWidth), height: 38)
        case .File:
            let width = min(available, PTChatFileCell.FileConentWidth)
            let icon = fileIconSide(contentWidth: width)
            let nameWidth = max(1, width - icon - PTChatFileCell.FileCellConentFixbel * 3)
            let url = model.msgContent as? URL ?? (model.msgContent as? String).flatMap { URL(string: $0) }
            let nameHeight = url.map {
                UIView.sizeFor(string: $0.lastPathComponent, font: fileNameFont,
                               lineSpacing: fileContentSpace, width: nameWidth).height
            } ?? 0
            let height = max(PTChatFileCell.FileCellHeight,
                             nameHeight + fileSizeFont.pointSize + 2 + PTChatFileCell.FileCellConentFixbel * 2)
            return CGSize(width: width, height: height)
        default: return CGSize(width: available, height: contentBaseHeight)
        }
    }

    @nonobjc func fileIconSide(contentWidth: CGFloat) -> CGFloat {
        max(1, min(PTChatFileCell.FileCellImageHeight, contentWidth * 0.28))
    }
}
