//
//  PTChatFileCell.swift
//  LiXinCEO
//
//  Created by 邓杰豪 on 2024/4/2.
//

import UIKit
#if SWIFT_PACKAGE
import ptools
#endif
#if canImport(PToolsUIFoundation)
import PToolsUIFoundation
#endif
import SnapKit

@MainActor
public class PTChatFileCell: PTChatBaseCell {
    public static let ID = "PTChatFileCell"
    public static let FileCellHeight: CGFloat = 88
    public static let FileCellImageHeight: CGFloat = 64
    public static let FileCellConentFixbel: CGFloat = 7.5
    public static let FileConentWidth: CGFloat = 250

    private var fileInfoGeneration = 0
    private static var fileInfoCache: [URL: (size: UInt64, expiry: TimeInterval)] = [:]
    private static var fileInfoWaiters: [URL: [(UInt64) -> Void]] = [:]
    internal static func clearFileInfoCache() { fileInfoCache.removeAll() }

    private static func queryFileSize(_ url: URL, completion: @escaping (UInt64) -> Void) {
        let now = ProcessInfo.processInfo.systemUptime
        if let entry = fileInfoCache[url], entry.expiry > now { completion(entry.size); return }
        if fileInfoWaiters[url] != nil { fileInfoWaiters[url]?.append(completion); return }
        fileInfoWaiters[url] = [completion]
        url.getFileSizeOnline { size in
            Task { @MainActor in
                let callbacks = PTChatFileCell.fileInfoWaiters.removeValue(forKey: url) ?? []
                if size > 0 {
                    if PTChatFileCell.fileInfoCache.count >= 128 { PTChatFileCell.fileInfoCache.removeAll() }
                    PTChatFileCell.fileInfoCache[url] = (size, ProcessInfo.processInfo.systemUptime + 60)
                }
                callbacks.forEach { $0(size) }
            }
        }
    }

    public var cellModel: PTChatListModel! {
        didSet {
            guard let cellModel else { return }
            fileInfoGeneration += 1
            setBaseSubviews(cellModel: cellModel)
            dataContentSets(cellModel: cellModel)
        }
    }
    
    fileprivate lazy var fileImageView: UIImageView = {
        let view = UIImageView()
        view.image = self.chatConfiguration.fileImage
        return view
    }()
    
    fileprivate lazy var fileNameInfo: UILabel = {
        let view = UILabel()
        view.numberOfLines = 0
        return view
    }()
    
    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupSubviews()
    }

    public required init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder)
        setupSubviews()
    }

    public override func prepareForReuse() {
        super.prepareForReuse()
        fileInfoGeneration += 1
        fileNameInfo.attributedText = nil
        cellModel = nil
    }

    // 提前设置视图和约束，避免重复添加子视图
    private func setupSubviews() {
        dataContent.addSubviews([fileImageView, fileNameInfo])

        fileImageView.snp.makeConstraints { make in
            make.right.equalToSuperview().inset(PTChatFileCell.FileCellConentFixbel)
            make.size.equalTo(PTChatFileCell.FileCellImageHeight)
            make.centerY.equalToSuperview()
        }

        fileNameInfo.snp.makeConstraints { make in
            make.left.equalToSuperview().inset(PTChatFileCell.FileCellConentFixbel)
            make.top.bottom.equalToSuperview().inset(PTChatFileCell.FileCellConentFixbel)
            make.right.equalTo(fileImageView.snp.left).offset(-PTChatFileCell.FileCellConentFixbel)
        }
    }

    fileprivate func dataContentSets(cellModel: PTChatListModel) {
        // 选择不同的气泡背景
        let config = self.chatConfiguration
        fileImageView.image = config.fileImage
        fileNameInfo.attributedText = nil
        if cellModel.isOutgoing(ownerId: self.chatConfiguration.imOwnerId) {
            dataContentStatusView.setBackgroundImage(config.chatMeBubbleImage.resizeImage(), for: .normal)
            dataContentStatusView.setBackgroundImage(config.chatMeHighlightedBubbleImage.resizeImage(), for: .highlighted)
        } else {
            dataContentStatusView.setBackgroundImage(config.chatOtherBubbleImage.resizeImage(), for: .normal)
            dataContentStatusView.setBackgroundImage(config.chatOtherHighlightedBubbleImage.resizeImage(), for: .highlighted)
        }

        updateFileLayout(cellModel)
        if let url = extractURL(from: cellModel.msgContent) { updateFileInfo(with: url) }
        resetSubviewsFrame(cellModel: cellModel)
    }

    @nonobjc public override func didChangeMessageLayout(_ context: PTChatLayoutContext) {
        if let model = outputModel { updateFileLayout(model) }
    }

    private func updateFileLayout(_ model: PTChatListModel) {
        let size = chatConfiguration.contentSize(for: model, containerWidth: Self.adaptiveContainerWidth(for: contentView))
        fileImageView.snp.updateConstraints { make in make.size.equalTo(chatConfiguration.fileIconSide(contentWidth: size.width)) }
        dataContent.snp.remakeConstraints { make in
            if self.isMessageOnRight(model) {
                make.right.equalTo(userIcon.snp.left).offset(-PTChatBaseCell.dataContentUserIconInset)
            } else {
                make.left.equalTo(userIcon.snp.right).offset(PTChatBaseCell.dataContentUserIconInset)
            }
            make.top.equalTo(senderNameLabel.snp.bottom)
            make.size.equalTo(size)
        }
    }

    // 从 msgContent 中提取 URL
    private func extractURL(from content: Any?) -> URL? {
        switch content {
        case let contentString as String:
            return URL(string: contentString)
        case let contentURL as URL:
            return contentURL
        default:
            return nil
        }
    }

    // 更新文件信息
    private func updateFileInfo(with url: URL) {
        fileInfoGeneration += 1
        let generation = fileInfoGeneration

        if url.isFileURL, FileManager.default.fileExists(atPath: url.path) {
            // 本地文件
            let fileSizeString = FileManager.pt.fileOrDirectorySize(path: url.path)
            setFileInfo(name: url.lastPathComponent, size: fileSizeString)
        } else {
            // 在线文件大小
            Self.queryFileSize(url) { [weak self] fileSize in
                guard let self, self.fileInfoGeneration == generation else { return }
                let fileSizeString = FileManager.pt.covertUInt64ToString(with: fileSize)
                self.setFileInfo(name: url.lastPathComponent, size: fileSizeString)
            }
        }
    }

    // 设置文件信息的富文本
    private func setFileInfo(name: String, size: String) {
        let config = self.chatConfiguration
        let infoAtt: PTRichText = """
        \(wrap: .embedding("""
        \(name, .foreground(config.fileNameColor), .font(config.fileNameFont), .paragraph(.alignment(.left), .lineSpacing(config.fileContentSpace)))
        \(size, .foreground(config.fileSizeColor), .font(config.fileSizeFont), .paragraph(.alignment(.left), .lineSpacing(config.fileContentSpace)))
        """))
        """
        self.fileNameInfo.attributedText = infoAtt.value
    }
}
