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
    private static let broker = PTChatResourceBroker<UInt64>(maximumActive: 4, budget: PTChatResourceBudget.shared)
    private var resourceToken: UUID?
    internal static func clearFileInfoCache() { fileInfoCache.removeAll() }

    private static func queryFileSize(_ url: URL, completion: @escaping @MainActor (UInt64?) -> Void) -> UUID? {
        let now = ProcessInfo.processInfo.systemUptime
        if let entry = fileInfoCache[url], entry.expiry > now {
            completion(entry.size)
            return nil
        }
        return broker.request(key: url.absoluteString, start: { finish in
            let task = Task { @MainActor in
                let size: UInt64?
                if url.isFileURL {
                    size = await Task.detached(priority: .utility) {
                        let keys: Set<URLResourceKey> = [.fileSizeKey, .isRegularFileKey]
                        guard let values = try? url.resourceValues(forKeys: keys),
                              values.isRegularFile == true, let bytes = values.fileSize, bytes >= 0 else { return nil as UInt64? }
                        return UInt64(bytes)
                    }.value
                } else if ["http", "https"].contains(url.scheme?.lowercased() ?? "") {
                    var request = URLRequest(url: url)
                    request.httpMethod = "HEAD"
                    request.timeoutInterval = 15
                    if let (_, response) = try? await URLSession.shared.data(for: request),
                       let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                       response.expectedContentLength >= 0 {
                        size = UInt64(response.expectedContentLength)
                    } else { size = nil }
                } else { size = nil }
                guard !Task.isCancelled else { finish(nil); return }
                if let size, !url.isFileURL {
                    if fileInfoCache.count >= 128 { fileInfoCache.removeAll() }
                    fileInfoCache[url] = (size, ProcessInfo.processInfo.systemUptime + 60)
                }
                finish(size)
            }
            return { task.cancel() }
        }, completion: completion)
    }

    public var cellModel: PTChatListModel! {
        didSet {
            guard let cellModel else { return }
            fileInfoGeneration += 1
            Self.broker.cancel(resourceToken)
            resourceToken = nil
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

    deinit {
        let token = resourceToken
        Task { @MainActor in PTChatFileCell.broker.cancel(token) }
    }

    public override func prepareForReuse() {
        super.prepareForReuse()
        fileInfoGeneration += 1
        Self.broker.cancel(resourceToken)
        resourceToken = nil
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
        else { updateResourceState(.failed); fileNameInfo.text = "File unavailable" }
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

        updateResourceState(.loading)
        setFileInfo(name: url.lastPathComponent, size: "…")
        resourceToken = Self.queryFileSize(url) { [weak self] fileSize in
            guard let self, self.fileInfoGeneration == generation else { return }
            self.resourceToken = nil
            self.updateResourceState(fileSize == nil ? .failed : .ready)
            let size = fileSize.map { FileManager.pt.covertUInt64ToString(with: $0) } ?? "—"
            self.setFileInfo(name: url.lastPathComponent, size: size)
            self.fileNameInfo.accessibilityLabel = url.lastPathComponent + ", " + size
        }
    }

    @discardableResult public override func retryResourceLoad() -> Bool {
        guard resourceState == .failed || resourceState == .cancelled, let model = outputModel,
              let url = extractURL(from: model.msgContent) else { return false }
        updateFileInfo(with: url)
        return true
    }

    public override func didEndMessageDisplay() {
        guard resourceState == .loading else { return }
        fileInfoGeneration += 1
        Self.broker.cancel(resourceToken)
        resourceToken = nil
        updateResourceState(.cancelled)
    }

    public override func willDisplayMessage() {
        if resourceState == .cancelled, let model = outputModel, let url = extractURL(from: model.msgContent) {
            updateFileInfo(with: url)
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
