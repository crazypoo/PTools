//
//  PTChatMediaCell.swift
//  LiXinCEO
//
//  Created by 邓杰豪 on 2024/4/1.
//

import UIKit
#if SWIFT_PACKAGE
import ptools
import PooToolsNetWork
import PooToolsProgressBar
#endif
import AVFoundation
import SnapKit
import Photos

@MainActor
public class PTChatMediaCell: PTChatBaseCell {
    public static let ID = "PTChatMediaCell"

    public var videoCacheURL:URL? = nil
    public var loadMediaURL:URL? = nil
    public var needLoadVideo:Bool = false
    
    public var mediaPlayButtonTapCallback:PTActionTask?
    public var mediaDownloadFinishCallback:PTActionTask?

    private var loadGeneration = 0
    private var downloadGeneration = 0
    private var downloadTask: Task<Void, Never>?
    public private(set) var downloadState: PTChatResourceState = .idle
    private static let thumbnailBroker = PTChatResourceBroker<UIImage>(maximumActive: 2, budget: PTChatResourceBudget.shared)
    private var thumbnailToken: UUID?

    public var cellModel: PTChatListModel! {
        didSet {
            guard let cellModel else { return }
            updateCellModel(cellModel: cellModel)
        }
    }
    
    // 使用懒加载避免不必要的初始化
    private lazy var contentImageView: UIImageView = {
        let view = UIImageView()
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        view.viewCorner(radius: self.chatConfiguration.imageMessageImageCorner) // 提前设置圆角
        return view
    }()
    
    private lazy var mediaPlayImageView: UIButton = {
        let view = UIButton(type:.custom)
        view.setImage(self.chatConfiguration.mediaPlayButton, for: .normal)
        view.isHidden = true
        return view
    }()
    
    private lazy var loadingView : PTMediaBrowserLoadingView = {
        let view = PTMediaBrowserLoadingView(type: .LoopDiagram)
        view.viewCanTap = true
        return view
    }()

    
    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupSubviews() // 提前设置视图层次结构和约束
    }
    
    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupSubviews()
    }
    
    deinit {
        downloadTask?.cancel()
        let token = thumbnailToken
        Task { @MainActor in PTChatMediaCell.thumbnailBroker.cancel(token) }
    }

    public override func prepareForReuse() {
        super.prepareForReuse()
        loadGeneration += 1
        downloadGeneration += 1
        downloadTask?.cancel()
        downloadTask = nil
        downloadState = .idle
        Self.thumbnailBroker.cancel(thumbnailToken)
        thumbnailToken = nil
        contentImageView.cancelImageLoad()
        contentImageView.image = PTAppBaseConfig.share.defaultEmptyImage
        mediaPlayImageView.removeTargerAndAction()
        mediaPlayImageView.isHidden = true
        mediaPlayImageView.isUserInteractionEnabled = false
        loadingView.removeFromSuperview()
        videoCacheURL = nil
        loadMediaURL = nil
        needLoadVideo = false
        mediaPlayButtonTapCallback = nil
        mediaDownloadFinishCallback = nil
        cellModel = nil
    }
    
    // 提前设置约束，避免每次都重新设置
    private func setupSubviews() {
        dataContent.addSubviews([contentImageView, mediaPlayImageView])
        
        contentImageView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        
        mediaPlayImageView.snp.makeConstraints { make in
            make.size.equalTo(self.chatConfiguration.mediaPlayButtonSize)
            make.centerX.centerY.equalToSuperview()
        }
    }

    public var isImage: Bool { !chatConfiguration.isVideoContent(cellModel?.msgContent) }

    @nonobjc public override func didChangeMessageLayout(_ context: PTChatLayoutContext) {
        if let model = outputModel { updateConstraintsForCellModel(model) }
    }

    private func updateCellModel(cellModel: PTChatListModel) {
        loadGeneration += 1
        downloadGeneration += 1
        downloadTask?.cancel()
        downloadTask = nil
        downloadState = .idle
        Self.thumbnailBroker.cancel(thumbnailToken)
        thumbnailToken = nil
        contentImageView.cancelImageLoad()
        contentImageView.image = PTAppBaseConfig.share.defaultEmptyImage
        mediaPlayImageView.removeTargerAndAction()
        mediaPlayImageView.isHidden = true
        mediaPlayImageView.isUserInteractionEnabled = false
        loadingView.removeFromSuperview()
        videoCacheURL = nil
        loadMediaURL = nil
        needLoadVideo = false
        setBaseSubviews(cellModel: cellModel)
        contentImageView.viewCorner(radius: chatConfiguration.imageMessageImageCorner)
        mediaPlayImageView.snp.updateConstraints { make in make.size.equalTo(self.chatConfiguration.mediaPlayButtonSize) }
        updateConstraintsForCellModel(cellModel)
        resetSubviewsFrame(cellModel: cellModel)
        checkAndLoadMediaContent(cellModel: cellModel, generation: loadGeneration)
    }

    private func updateConstraintsForCellModel(_ cellModel: PTChatListModel) {
        let size = chatConfiguration.contentSize(for: cellModel, containerWidth: Self.adaptiveContainerWidth(for: contentView))
        dataContent.snp.remakeConstraints { make in
            if self.isMessageOnRight(cellModel) {
                make.right.equalTo(self.userIcon.snp.left).offset(-PTChatBaseCell.dataContentUserIconInset)
            } else {
                make.left.equalTo(self.userIcon.snp.right).offset(PTChatBaseCell.dataContentUserIconInset)
            }
            make.top.equalTo(self.senderNameLabel.snp.bottom)
            make.size.equalTo(size)
        }
    }

    private func checkAndLoadMediaContent(cellModel: PTChatListModel, generation: Int) {
        guard let msgContent = cellModel.msgContent else {
            self.contentImageView.image = PTAppBaseConfig.share.defaultEmptyImage
            updateResourceState(.failed)
            return
        }
        updateResourceState(.loading)
        checkIsVideo(msgContent: msgContent, generation: generation)
    }

    private func checkIsVideo(msgContent: Any, generation: Int) {
        if let contentString = msgContent as? String,let contentURL = URL(string: contentString.urlToUnicodeURLString() ?? "") {
            handleContentURL(contentURL, generation: generation)
        } else if let contentURL = msgContent as? URL {
            handleContentURL(contentURL, generation: generation)
        } else if let avItem = msgContent as? AVPlayerItem {
            needLoadVideo = false
            handleAVPlayerItem(avItem, generation: generation)
        } else if let avAsset = msgContent as? AVAsset {
            needLoadVideo = false
            handleAVAsset(avAsset, generation: generation)
        } else if let asset = msgContent as? PHAsset {
            handlePHAsset(asset)
        } else if msgContent is UIImage || msgContent is Data {
            contentImageView.loadImage(contentData: msgContent,
                targetSize: chatConfiguration.contentSize(for: outputModel, containerWidth: Self.adaptiveContainerWidth(for: contentView)),
                loadFinish: { [weak self] result in
                    guard let self, self.loadGeneration == generation else { return }
                    self.updateResourceState(result.firstImage == nil ? .failed : .ready)
                })
        } else {
            self.contentImageView.image = PTAppBaseConfig.share.defaultEmptyImage
            updateResourceState(.failed)
        }
    }

    private func handleContentURL(_ contentURL: URL, generation: Int) {
        if isImage {
            needLoadVideo = false
            self.mediaPlayImageView.isHidden = true
            self.mediaPlayImageView.isUserInteractionEnabled = false
            self.contentImageView.loadImage(contentData: contentURL,
                                             targetSize: CGSize(width: chatConfiguration.imageMessageImageWidth,
                                                                height: chatConfiguration.imageMessageImageHeight),
                                             loadFinish: { [weak self] result in
                                                 guard let self, self.loadGeneration == generation else { return }
                                                 self.updateResourceState(result.firstImage == nil ? .failed : .ready)
                                             })
        } else {
            needLoadVideo = true
            self.mediaPlayImageView.isHidden = false
            self.mediaPlayImageView.isUserInteractionEnabled = true
            videoUrlLoad(url: contentURL.absoluteString, generation: generation)
        }
    }

    private func handleAVPlayerItem(_ avItem: AVPlayerItem, generation: Int) {
        self.mediaPlayImageView.isHidden = false
        self.mediaPlayImageView.isUserInteractionEnabled = true
        handleAVAsset(avItem.asset, generation: generation)
    }

    private func handleAVAsset(_ avAsset: AVAsset, generation: Int) {
        mediaPlayImageView.isHidden = false
        mediaPlayImageView.isUserInteractionEnabled = false
        let size = chatConfiguration.contentSize(for: outputModel, containerWidth: Self.adaptiveContainerWidth(for: contentView))
        let assetKey = (avAsset as? AVURLAsset)?.url.absoluteString ?? String(describing: ObjectIdentifier(avAsset))
        let key = "\(assetKey)|\(size.width)|\(size.height)"
        thumbnailToken = Self.thumbnailBroker.request(key: key, start: { finish in
            let task = Task { @MainActor in
                let image = await PTVideoThumbnailService.image(for: avAsset, frameNumber: 1, maximumSize: size)
                finish(Task.isCancelled ? nil : image)
            }
            return { task.cancel() }
        }, completion: { [weak self] image in
            guard let self, self.loadGeneration == generation else { return }
            self.thumbnailToken = nil
            self.contentImageView.image = image ?? PTAppBaseConfig.share.defaultEmptyImage
            self.updateResourceState(image == nil ? .failed : .ready)
            self.contentImageView.accessibilityLabel = image == nil ? "Video preview unavailable" : "Video preview"
        })
    }

    private func handlePHAsset(_ asset: PHAsset) {
        self.mediaPlayImageView.isHidden = asset.mediaType != .video
        self.mediaPlayImageView.isUserInteractionEnabled = false
        let generation = loadGeneration
        self.contentImageView.loadImage(contentData: asset,
            targetSize: CGSize(width: chatConfiguration.imageMessageImageWidth,
                               height: chatConfiguration.imageMessageImageHeight),
            loadFinish: { [weak self] result in
                guard let self, self.loadGeneration == generation else { return }
                self.updateResourceState(result.firstImage == nil ? .failed : .ready)
            })
    }

    private func videoUrlLoad(url: String, generation: Int) {
        guard let urlSave = URL(string: url) else {
            contentImageView.image = PTAppBaseConfig.share.defaultEmptyImage
            return
        }

        loadMediaURL = urlSave
        let size = chatConfiguration.contentSize(for: outputModel,
            containerWidth: Self.adaptiveContainerWidth(for: contentView))
        let key = "\(urlSave.absoluteString)|\(size.width)|\(size.height)"
        thumbnailToken = Self.thumbnailBroker.request(key: key, start: { finish in
            let task = Task { @MainActor in
                let image = await PTVideoCoverCache.image(for: urlSave, frameNumber: 1, maximumSize: size)
                finish(Task.isCancelled ? nil : image)
            }
            return { task.cancel() }
        }, completion: { [weak self] image in
            guard let self, self.loadGeneration == generation else { return }
            self.thumbnailToken = nil
            self.contentImageView.image = image ?? PTAppBaseConfig.share.defaultEmptyImage
            self.updateResourceState(image == nil ? .failed : .ready)
        })
        Task { @MainActor [weak self] in
            let cached = await Task.detached(priority: .utility) {
                PTVideoFileCache.shared.cachedFileURL(for: urlSave)
            }.value
            guard let self, self.loadGeneration == generation else { return }
            if self.downloadTask == nil, let cached { self.videoCacheURL = cached }
            self.mediaPlayButtonImageSet()
        }
        mediaPlayButtonImageSet()

        mediaPlayImageView.removeTargerAndAction()
        mediaPlayImageView.addActionHandlers { [weak self] sender in
            guard let self else { return }
            if self.videoCacheURL != nil {
                self.mediaPlayButtonTapCallback?()
            } else {
                self.mediaDownloadFunction(urlReal: urlSave)
            }
        }
    }
    
    public func mediaDownloadFunction(urlReal:URL) {
        let generation = loadGeneration
        guard loadingView.superview == nil else { return }
        downloadGeneration += 1
        let download = downloadGeneration
        loadingView.removeFromSuperview()
        downloadState = .loading
        loadingView.progress = 0
        self.loadingView.hubTapCallback = nil
        self.loadingView.mainActorHubTapCallback = { [weak self] in
            guard let self, self.loadGeneration == generation, self.downloadGeneration == download else { return }
            self.downloadGeneration += 1
            self.downloadTask?.cancel()
            self.downloadTask = nil
            self.downloadState = .cancelled
            self.loadingView.removeFromSuperview()
            self.mediaPlayImageView.setImage(self.chatConfiguration.mediaDownloadPauseImage, for: .normal)
        }
        if loadingView.superview == nil {
            dataContent.addSubview(loadingView)
            loadingView.snp.makeConstraints { make in
                make.edges.equalToSuperview()
            }
        }
        downloadTask = PTVideoFileCache.shared.prepareVideoTask(url: urlReal,progress: { [weak self] _, _, progress in
            guard let self, self.loadGeneration == generation, self.downloadGeneration == download else { return }
            self.loadingView.progress = progress
        }, completion: { [weak self] localURL in
            guard let self, self.loadGeneration == generation, self.downloadGeneration == download else { return }
            self.downloadTask = nil
            self.downloadState = localURL == nil ? .failed : .ready
            self.loadingView.removeFromSuperview()
            self.videoCacheURL = localURL
            self.mediaPlayButtonImageSet()
            if localURL != nil {
                self.mediaDownloadFinishCallback?()
            }
        })
    }
    
    @discardableResult public override func retryResourceLoad() -> Bool {
        if (downloadState == .failed || downloadState == .cancelled), let url = loadMediaURL {
            mediaDownloadFunction(urlReal: url)
            return true
        }
        guard resourceState == .failed || resourceState == .cancelled, let model = outputModel else { return false }
        loadGeneration += 1
        Self.thumbnailBroker.cancel(thumbnailToken)
        thumbnailToken = nil
        contentImageView.cancelImageLoad()
        checkAndLoadMediaContent(cellModel: model, generation: loadGeneration)
        return true
    }

    public override func didEndMessageDisplay() {
        if downloadState == .loading {
            downloadGeneration += 1
            downloadTask?.cancel()
            downloadTask = nil
            downloadState = .cancelled
            loadingView.removeFromSuperview()
            mediaPlayButtonImageSet()
        }
        guard resourceState == .loading else { return }
        loadGeneration += 1
        Self.thumbnailBroker.cancel(thumbnailToken)
        thumbnailToken = nil
        contentImageView.cancelImageLoad()
        updateResourceState(.cancelled)
    }

    public override func willDisplayMessage() {
        if resourceState == .cancelled, let model = outputModel {
            checkAndLoadMediaContent(cellModel: model, generation: loadGeneration)
        }
    }

    func mediaPlayButtonImageSet() {
        if let _ = self.videoCacheURL {
            mediaPlayImageView.setImage(self.chatConfiguration.mediaPlayButton, for: .normal)
        } else {
            mediaPlayImageView.setImage(self.chatConfiguration.mediaDownloadImage, for: .normal)
        }
    }
}
