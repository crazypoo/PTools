//
//  PTChatView.swift
//  LiXinCEO
//
//  Created by 邓杰豪 on 2024/3/31.
//

import UIKit
#if SWIFT_PACKAGE
import ptools
#endif
import SnapKit
import AVFoundation
import Photos

public typealias PTChatHandler = @MainActor (PTChatListModel,IndexPath) -> Void
public typealias PTChatCellHandler = (_ collectionView:UICollectionView,_ sectionModel:PTSection,_ indexPath:IndexPath,_ baseCell:UICollectionViewCell) -> PTChatBaseCell?
public typealias PTChatCustomerCellHeightHandler = (_ dataModel:PTChatListModel,_ indexPath:Int) -> CGFloat
public typealias PTAttCellCallBack = (String,IndexPath,PTChatListModel) -> Void
public typealias PTCellMenuItemsHandler = (_ cellId:String) -> [String]?
public typealias PTCellMenuItemsTapCallBack = (_ indexPath:IndexPath,_ cellModel:PTChatListModel,_ itemName:String,_ itemIndex:Int) -> Void

@objc public enum PTChatScrollPolicy: Int {
    case callerControlled, preservePosition, bottomIfNear, alwaysBottom
}

public struct PTChatReceiptBatchResult: Sendable {
    public internal(set) var changed = Set<String>()
    public internal(set) var unchanged = Set<String>()
    public internal(set) var missing = Set<String>()
    public internal(set) var ambiguous = Set<String>()
    public internal(set) var ineligible = Set<String>()
}

@objc public enum PTChatPaginationState: Int {
    case idle, loading, exhausted, failed
}

@MainActor
public struct PTChatVisibleMessage {
    public let identity: String
    public let messageId: String
    public let visibleFraction: CGFloat
}

@objcMembers
@MainActor
public class PTChatView: UIView {

    private let chatSectionIdentifier = "PTChatView.messages"
    private let messageStore = PTChatMessageStore()
    private var coalescedReloadTask: Task<Void, Never>?
    private var queuedReloadCompletions: [PTCollectionCallback] = []
    private var publishedPositions: [String: IndexPath] = [:]
    public private(set) var configuration: PTChatConfig = .share
    private weak var activeVoiceCell: PTChatVoiceCell?
    private var visibilityRefreshTask: Task<Void, Never>?
    private var foregroundActive = true
    private var lastAdaptiveLayoutSignature: String?

    ///消息数组
    public var chatDataArr:[PTChatListModel] = [PTChatListModel]() {
        didSet { messageStore.replace(chatDataArr); requestTimeoutReschedule() }
    }
    private var sendTimeoutTask: Task<Void, Never>?
    private var timeoutRescheduleTask: Task<Void, Never>?
    private var visibilityTask: Task<Void, Never>?
    private var visibleSince: [String: TimeInterval] = [:]
    private var reportedVisible = Set<String>()
    public var scrollPolicy: PTChatScrollPolicy = .callerControlled
    public var paginationEnabled = false
    public private(set) var paginationState: PTChatPaginationState = .idle
    private var paginationGeneration: UInt64 = 0
    public var visibilityEnabled = false { didSet { refreshVisibleMessages() } }
    public var visibilityActive = true { didSet { refreshVisibleMessages() } }
    public var minimumVisibleFraction: CGFloat = 0.5
    public var minimumVisibleDuration: TimeInterval = 0.3
    @nonobjc public var visibilityFilter: ((PTChatListModel) -> Bool)?
    @nonobjc public var visibleMessagesHandler: (([PTChatVisibleMessage]) -> Void)?
    @nonobjc public var visibleMessageSetChanged: ((Set<String>) -> Void)?
    @nonobjc public var sendTimeoutHandler: ((PTChatListModel) -> Void)?
    @nonobjc public var duplicateIdentityHandler: ((String) -> Void)?

    deinit {
        sendTimeoutTask?.cancel()
        timeoutRescheduleTask?.cancel()
        visibilityTask?.cancel()
        visibilityRefreshTask?.cancel()
        coalescedReloadTask?.cancel()
        NotificationCenter.default.removeObserver(self)
    }
    ///重新发送消息回调
    public var resendMessageHandler:PTChatHandler? = nil
    ///头部刷新回调
    public var headerLoadReadyHandler:PTActionTask? = nil
//    ///点击空地方回调
//    public var listTapHandler:PTActionTask? = nil
    ///消息点击回调
    public var tapMessageHandler:PTChatHandler? = nil
    ///头像点击回调
    public var userIconTapHandler:PTChatHandler? = nil
    //MARK: 自定义消息下使用
    ///自定义Cell设置
    public var customerCellHandler:PTChatCellHandler? = nil
    ///自定义Cell高度设置
    public var customerCellHeightHandler:PTChatCustomerCellHeightHandler? = nil
    /// Optional content-only height; legacy full-height handler takes precedence.
    public var customerCellContentHeightHandler: PTChatCustomerCellHeightHandler? = nil
    ///富文本Cell的内容点击
    public var attCellUrlTapCallBack:PTAttCellCallBack? = nil
    public var attCellChinaPhoneTapCallBack:PTAttCellCallBack? = nil
    public var attCellHashtagTapCallBack:PTAttCellCallBack? = nil
    public var attCellMentionTapCallBack:PTAttCellCallBack? = nil
    public var attCellCustomTapCallBack:PTAttCellCallBack? = nil
    public var messageDownloadedHandler:PTChatHandler? = nil

    ///Cell的Menu
    public var cellMenuItemsHandler:PTCellMenuItemsHandler? = nil
    public var cellMenuItemsTapCallBack:PTCellMenuItemsTapCallBack? = nil

    public var listTopOffset:CGFloat = 0 {
        didSet {
            listContentInset(bottomInset: listBottomOffset,topInset: listTopOffset)
        }
    }
    
    public var listBottomOffset:CGFloat = 0 {
        didSet {
            listContentInset(bottomInset: listBottomOffset,topInset: listTopOffset)
        }
    }
    
    ///消息列表
    public lazy var listCollection:PTCollectionView = {
        let collectionConfig = PTCollectionViewConfig()
        collectionConfig.viewType = .Custom
        collectionConfig.refreshWithoutAnimation = true
        collectionConfig.topRefresh = true

        let view = PTCollectionView(viewConfig: collectionConfig)
        view.registerClassCells(classs: [PTChatSystemMessageCell.ID:PTChatSystemMessageCell.self,PTChatTextCell.ID:PTChatTextCell.self,PTChatMediaCell.ID:PTChatMediaCell.self,PTChatMapCell.ID:PTChatMapCell.self,PTChatVoiceCell.ID:PTChatVoiceCell.self,PTChatTypingIndicatorCell.ID:PTChatTypingIndicatorCell.self,PTChatFileCell.ID:PTChatFileCell.self])
        // English: Resolve custom message groups from the collection layout environment so Duo panes use their real width.
        // Español: Resuelve los grupos personalizados desde el entorno de layout para que los paneles Duo usen su ancho real.
        // 中文：从 Collection 布局环境解析自定义消息分组，让 Duo pane 使用真实可用宽度。
        view.customerLayoutWithEnvironment = { [weak self] sectionIndex, sectionModel, environment in
            let config = self?.configuration ?? PTChatConfig.share
            let lastReceiptID = self?.lastOutgoingReceiptID
            let customerCellHeightHandler = self?.customerCellHeightHandler
            let customerCellContentHeightHandler = self?.customerCellContentHeightHandler
            let environmentWidth = environment.container.contentSize.width
            let containerWidth: CGFloat
            if environmentWidth.isFinite, environmentWidth > 0 {
                containerWidth = environmentWidth
            } else if let collectionView = self?.listCollection.contentCollectionView {
                containerWidth = PTChatBaseCell.adaptiveContainerWidth(for: collectionView)
            } else {
                containerWidth = 320
            }
            let contentMaxWidth = config.availableContentWidth(containerWidth: containerWidth)
            return UICollectionView.waterFallLayout(data: sectionModel.rows,
                                                    screenWidth: containerWidth,
                                                    rowCount: 1,
                                                    itemOriginalX: 0,
                                                    topContentSpace: config.chatTopFixel,
                                                    bottomContentSpace: config.chatBottomFixel,
                                                    itemSpace: 0) { index, model in
                guard let rowModel = model as? PTRows,
                      let cellModel = rowModel.dataModel as? PTChatListModel else {
                    return 44
                }
                var cellHeight:CGFloat = 0
                
                let timeHeight = (config.showTimeLabel ? (config.chatTimeFont.pointSize + 15) : 0)
                let nameHeight = (config.showSenderName ? (config.senderNameFont.pointSize + 10) : 0)
                let readStatusHeight = config.readStatusHeight(for: cellModel,
                    isLastOutgoing: lastReceiptID == cellModel.diffId)
                let spaceHeight = config.timeTopSpace * 2
                
                switch cellModel.messageType {
                case .Text:
                    let metrics = config.textMetrics(for: cellModel.msgContent as? String ?? "",
                        outgoing: cellModel.isOutgoing(ownerId: config.imOwnerId), containerWidth: containerWidth)
                    cellHeight = config.messageHeight(for: cellModel, contentHeight: metrics.height,
                                                       isLastOutgoing: lastReceiptID == cellModel.diffId)
                case .Map:
                    let mapHeight = config.mapMessageImageHeight
                    cellHeight = timeHeight + nameHeight + mapHeight + spaceHeight + readStatusHeight + config.userIconTopSpacing
                case .Media:
                    var imageHeight = config.imageMessageImageHeight
                    if let mediaString = cellModel.msgContent as? String {
                        switch mediaString.nsString.contentTypeForUrl() {
                        case .MOV, .MP4, .ThreeGP:
                            imageHeight = config.mediaMessageVideoHeight
                        default:
                            imageHeight = config.imageMessageImageHeight
                        }
                    } else if let mediaURL = cellModel.msgContent as? URL {
                        switch mediaURL.absoluteString.nsString.contentTypeForUrl() {
                        case .MOV, .MP4, .ThreeGP:
                            imageHeight = config.mediaMessageVideoHeight
                        default:
                            imageHeight = config.imageMessageImageHeight
                        }
                    } else if let avItem = cellModel.msgContent as? AVPlayerItem {
                        imageHeight = config.mediaMessageVideoHeight
                    } else if let avAsset = cellModel.msgContent as? AVAsset {
                        imageHeight = config.mediaMessageVideoHeight
                    } else if let asset = cellModel.msgContent as? PHAsset {
                        switch asset.mediaType {
                        case .image:
                            imageHeight = config.imageMessageImageHeight
                        case .video:
                            imageHeight = config.mediaMessageVideoHeight
                        default:
                            imageHeight = config.imageMessageImageHeight
                        }
                    }
                    cellHeight = timeHeight + nameHeight + imageHeight + spaceHeight + readStatusHeight + config.userIconTopSpacing
                case .Voice:
                    let voiceHeight:CGFloat = 38
                    cellHeight = timeHeight + nameHeight + voiceHeight + spaceHeight + readStatusHeight + config.userIconTopSpacing
                case .File:
                    var url:URL?
                    if let contentString = cellModel.msgContent as? String {
                        url = URL(string: contentString)
                    } else if let contentURL = cellModel.msgContent as? URL {
                        url = contentURL
                    }
                    
                    var contentHeight:CGFloat = PTChatFileCell.FileCellHeight
                    if let findURL = url {
                        let nameHeight = UIView.sizeFor(string: findURL.lastPathComponent, font: config.fileNameFont,lineSpacing: config.fileContentSpace,width: PTChatFileCell.FileConentWidth - PTChatFileCell.FileCellImageHeight - PTChatFileCell.FileCellConentFixbel * 3).height
                        let fileSizeHeight = config.fileSizeFont.pointSize + 2 + PTChatFileCell.FileCellConentFixbel * 2
                        let total = nameHeight + fileSizeHeight
                        if total >= contentHeight {
                            contentHeight = total
                        }
                    }
                    cellHeight = timeHeight + contentHeight + nameHeight + config.timeTopSpace * 3 + readStatusHeight + config.userIconTopSpacing
                case .SystemMessage:
                    let timeHeight = UIView.sizeFor(string: cellModel.messageTimeStamp.timeToDate().dateFormat(formatString: "yyyy-MM-dd HH:mm:ss"), font: config.chatTimeFont,lineSpacing: 2,width: contentMaxWidth).height
                    var contentHeight:CGFloat = 0
                    if let contentString = cellModel.msgContent as? String {
                        contentHeight = UIView.sizeFor(string: contentString, font: config.chatSystemMessageFont,lineSpacing: 2,width: contentMaxWidth).height
                    }
                    cellHeight = timeHeight + contentHeight + 20
                case .Typing:
                    cellHeight = 44
                case .CustomerMessage:
                    if let fullHeight = customerCellHeightHandler?(cellModel,index) { cellHeight = fullHeight }
                    else if let height = customerCellContentHeightHandler?(cellModel,index) {
                        cellHeight = config.messageHeight(for: cellModel, contentHeight: height,
                            isLastOutgoing: lastReceiptID == cellModel.diffId)
                    } else { cellHeight = 44 }
                }
                return cellHeight
            }
        }
        view.cellInCollection = { [weak self] collectionView, sectionModel, indexPath in
            guard let self,
                  let rows = sectionModel.rows,
                  rows.indices.contains(indexPath.item) else {
                return nil
            }

            let itemRow = rows[indexPath.item]
            guard let cellModel = itemRow.dataModel as? PTChatListModel else {
                return nil
            }

            let baseCell = collectionView.dequeueReusableCell(withReuseIdentifier: itemRow.ID, for: indexPath)
            if let cell = baseCell as? PTChatBaseCell {
                cell.chatConfiguration = self.configuration
                cell.listManagesSendTimeout = self.configuration.managesSendTimeouts
                cell.isLastOutgoingReceipt = self.lastOutgoingReceiptID == cellModel.diffId
            }
            if itemRow.ID == PTChatSystemMessageCell.ID, let cell = baseCell as? PTChatSystemMessageCell {
                cell.chatConfiguration = self.configuration
                cell.cellModel = cellModel
                return cell
            }
            if itemRow.ID == PTChatTypingIndicatorCell.ID, let cell = baseCell as? PTChatTypingIndicatorCell {
                cell.typingBubble.typingIndicator.dotColor = self.configuration.dotColor
                cell.typingBubble.startAnimating()
                return cell
            }

            if cellModel.messageType == .CustomerMessage {
                guard let cell = self.customerCellHandler?(collectionView, sectionModel, indexPath, baseCell) else {
                    return nil
                }
                cell.listManagesSendTimeout = self.configuration.managesSendTimeouts
                cell.isLastOutgoingReceipt = self.lastOutgoingReceiptID == cellModel.diffId
                cell.refreshReadStatus(cellModel: cellModel)
                cell.dataContent.gestureRecognizers?.forEach { cell.dataContent.removeGestureRecognizer($0) }
                let longTap = self.cellLongTap(cell: cell, itemId: itemRow.ID, cellModel: cellModel, indexPath: indexPath)
                cell.dataContent.addGestureRecognizers([longTap])
                return cell
            }

            guard let cell = baseCell as? PTChatBaseCell else {
                return nil
            }

            cell.listManagesSendTimeout = self.configuration.managesSendTimeouts
            cell.isLastOutgoingReceipt = self.lastOutgoingReceiptID == cellModel.diffId
            cell.sendMessageError = { [weak self] errorModel in
                self?.resendMessage(cellModel: errorModel, indexPath: indexPath)
            }
            cell.sendExp = { [weak self, weak cell] expModel in
                guard expModel.messageStatus == .Sending,
                      self?.message(withIdentity: expModel.diffId) === expModel else { return }
                expModel.messageStatus = .Error
                if cell?.outputModel === expModel { cell?.checkCellSendStatus(cellModel: expModel) }
            }
            if itemRow.ID == PTChatTextCell.ID, let textCell = cell as? PTChatTextCell {
                textCell.cellModel = cellModel
                textCell.chinaPhoneCallback = { [weak self] text in
                    guard let self, let current = self.currentIndexPath(for: cellModel) else { return }
                    self.attCellChinaPhoneTapCallBack?(text, current, cellModel)
                }
                textCell.mentionCallback = { [weak self] text in
                    guard let self, let current = self.currentIndexPath(for: cellModel) else { return }
                    self.attCellMentionTapCallBack?(text, current, cellModel)
                }
                textCell.urlCallback = { [weak self] text in
                    guard let self, let current = self.currentIndexPath(for: cellModel) else { return }
                    self.attCellUrlTapCallBack?(text, current, cellModel)
                }
                textCell.hashtagCallback = { [weak self] text in
                    guard let self, let current = self.currentIndexPath(for: cellModel) else { return }
                    self.attCellHashtagTapCallBack?(text, current, cellModel)
                }
                textCell.customCallback = { [weak self] text in
                    guard let self, let current = self.currentIndexPath(for: cellModel) else { return }
                    self.attCellCustomTapCallBack?(text, current, cellModel)
                }
            } else if itemRow.ID == PTChatMediaCell.ID, let mediaCell = cell as? PTChatMediaCell {
                mediaCell.cellModel = cellModel
                mediaCell.mediaPlayButtonTapCallback = { [weak self] in
                    PTMainActorBridge.perform { [weak self] in
                        guard let self, let current = self.currentIndexPath(for: cellModel) else { return }
                        self.tapMessageHandler?(cellModel, current)
                    }
                }
                mediaCell.mediaDownloadFinishCallback = { [weak self] in
                    PTMainActorBridge.perform { [weak self] in
                        guard let self, let current = self.currentIndexPath(for: cellModel) else { return }
                        self.messageDownloadedHandler?(cellModel, current)
                    }
                }
            } else if itemRow.ID == PTChatMapCell.ID, let mapCell = cell as? PTChatMapCell {
                mapCell.cellModel = cellModel
            } else if itemRow.ID == PTChatVoiceCell.ID, let voiceCell = cell as? PTChatVoiceCell {
                voiceCell.requestPlayback = { [weak self, weak voiceCell] in
                    guard let self, let voiceCell else { return }
                    if self.activeVoiceCell !== voiceCell { self.activeVoiceCell?.stopPlaying() }
                    self.activeVoiceCell = voiceCell
                }
                voiceCell.cellModel = cellModel
            } else if itemRow.ID == PTChatFileCell.ID, let fileCell = cell as? PTChatFileCell {
                fileCell.cellModel = cellModel
            }


            // English: Remove interactions from the previous model before installing the current model's gestures.
            // Español: Elimina las interacciones del modelo anterior antes de instalar los gestos del modelo actual.
            // 中文：先移除上一个模型的交互，再安装当前模型的手势。
            cell.dataContent.gestureRecognizers?.forEach { cell.dataContent.removeGestureRecognizer($0) }
            var gestures: [UIGestureRecognizer] = []
            let longTap = self.cellLongTap(cell: cell, itemId: itemRow.ID, cellModel: cellModel, indexPath: indexPath)
            if itemRow.ID != PTChatTextCell.ID {
                let tap = UITapGestureRecognizer { [weak self, weak cell] _ in
                    guard let self, let cell, cell.outputModel === cellModel,
                          let current = self.currentIndexPath(for: cellModel) else { return }
                    if itemRow.ID == PTChatMediaCell.ID, let mediaCell = cell as? PTChatMediaCell {
                        if mediaCell.isImage || mediaCell.videoCacheURL != nil {
                            self.tapMessageHandler?(cellModel, current)
                        } else if mediaCell.needLoadVideo, let needLoadURL = mediaCell.loadMediaURL {
                            mediaCell.mediaDownloadFunction(urlReal: needLoadURL)
                        } else {
                            self.tapMessageHandler?(cellModel, current)
                        }
                    } else {
                        self.tapMessageHandler?(cellModel, current)
                    }
                }
                gestures = [tap, longTap]
            } else {
                gestures = [longTap]
            }
            cell.dataContent.addGestureRecognizers(gestures)

            cell.userIcon.removeTargerAndAction()
            cell.userIcon.addActionHandlers { [weak self] _ in
                guard let self, let current = self.currentIndexPath(for: cellModel) else { return }
                self.userIconTapHandler?(cellModel, current)
            }
            return cell
        }
        view.collectionViewDidScroll = { [weak self] _ in self?.refreshVisibleMessages() }
        view.collectionWillDisplay = { [weak self] _, _, _, _ in self?.requestVisibilityRefresh() }
        view.collectionDidEndDisplay = { [weak self] _, cell, _, _ in
            guard let self else { return }
            if let voice = cell as? PTChatVoiceCell, self.configuration.stopVoiceOnEndDisplay {
                voice.stopPlaying()
                if self.activeVoiceCell === voice { self.activeVoiceCell = nil }
            }
            self.requestVisibilityRefresh()
        }
        view.headerRefreshTask = { [weak self] in
            PTMainActorBridge.perform { [weak self] in
                guard let self else { return }
                if self.paginationEnabled && self.beginPagination() == nil {
                    self.listCollection.endRefresh()
                    return
                }
                self.headerLoadReadyHandler?()
            }
        }
        return view
    }()

    public override init(frame: CGRect) {
        super.init(frame: frame)
        installActivityObservers()
        listContentInset()
        addSubviews([listCollection])
        listCollection.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }

    public convenience init(configuration: PTChatConfig) {
        self.init(frame: .zero)
        self.configuration = configuration
        listCollection.invalidateRuntimeLayout()
    }

    /// Reapply a distinct configuration (or mutated instance) to layout and visible cells.
    public func applyConfiguration(_ configuration: PTChatConfig) {
        let anchor = captureScrollAnchor()
        self.configuration = configuration
        configuration.clearMessageLayoutCache()
        listCollection.invalidateRuntimeLayout()
        listCollection.reloadVisibleContent { [weak self] in
            self?.restoreScrollAnchor(anchor)
            self?.refreshVisibleMessages()
        }
        requestTimeoutReschedule()
    }

    @discardableResult
    public func beginPagination() -> NSNumber? {
        guard paginationState != .loading, paginationState != .exhausted else { return nil }
        paginationGeneration &+= 1
        paginationState = .loading
        return NSNumber(value: paginationGeneration)
    }

    public func finishPagination(generation: NSNumber, hasMore: Bool, succeeded: Bool) {
        guard paginationState == .loading, generation.uint64Value == paginationGeneration else { return }
        paginationState = succeeded ? (hasMore ? .idle : .exhausted) : .failed
        listCollection.endRefresh()
    }

    public func cancelPagination() {
        paginationGeneration &+= 1
        paginationState = .idle
        listCollection.endRefresh()
    }

    public var currentPaginationGeneration: NSNumber { NSNumber(value: paginationGeneration) }

    private func installActivityObservers() {
        NotificationCenter.default.addObserver(self, selector: #selector(chatActivityChanged(_:)),
                                               name: UIApplication.willResignActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(chatActivityChanged(_:)),
                                               name: UIApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(chatMemoryWarning(_:)),
                                               name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
    }

    @objc private func chatMemoryWarning(_ notification: Notification) {
        configuration.clearMessageLayoutCache()
        PTChatMapCell.clearSnapshotCache()
        PTChatFileCell.clearFileInfoCache()
        listCollection.clearLayoutCaches()
    }

    @objc private func chatActivityChanged(_ notification: Notification) {
        foregroundActive = notification.name == UIApplication.didBecomeActiveNotification
        if !foregroundActive { activeVoiceCell?.stopPlaying() }
        refreshVisibleMessages()
        requestTimeoutReschedule()
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { activeVoiceCell?.stopPlaying() }
        requestTimeoutReschedule()
        refreshVisibleMessages()
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        requestVisibilityRefresh()
        guard !bounds.isEmpty else { return }
        let region = PTAdaptiveVisibleRegionResolver.region(for: self)
        let horizontalVisibleRect = CGRect(x: region.visibleRect.minX,
                                            y: bounds.minY,
                                            width: region.visibleRect.width,
                                            height: bounds.height).intersection(bounds)
        let visibleRect = horizontalVisibleRect.isEmpty ? bounds : horizontalVisibleRect
        let signature = "\(region.signature)|\(visibleRect.integral)"
        guard signature != lastAdaptiveLayoutSignature else { return }
        lastAdaptiveLayoutSignature = signature

        // English: Size the message list to the local visible pane so cells and sender metadata share one coordinate space.
        // Español: Ajusta la lista de mensajes al panel visible local para compartir un solo sistema de coordenadas.
        // 中文：让消息列表使用局部可视面板，使 Cell 和发送者信息处于同一坐标系。
        listCollection.snp.remakeConstraints { make in
            make.left.equalToSuperview().offset(visibleRect.minX)
            make.right.equalToSuperview().inset(max(0, bounds.width - visibleRect.maxX))
            make.top.bottom.equalToSuperview()
        }
        listCollection.invalidateRuntimeLayout()
    }
    
    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        installActivityObservers()
        listContentInset()
        addSubviews([listCollection])
        listCollection.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }
    
    public func chatRegisterClass(classs:[String:PTChatBaseCell.Type]) {
        self.listCollection.contentCollectionView.registerClassCells(classs: classs)
    }
    
    func cellLongTap(cell:PTChatBaseCell,itemId:String,cellModel:PTChatListModel,indexPath:IndexPath) ->UILongPressGestureRecognizer {
        let longTap = UILongPressGestureRecognizer { [weak self, weak cell] sender in
            if let longGes = sender as? UILongPressGestureRecognizer,
               let self,
               let cell, cell.outputModel === cellModel,
               self.currentIndexPath(for: cellModel) != nil {
                switch longGes.state {
                case .possible:break
                case .began:
                    cell.dataContentStatusView.isHighlighted = true
                case .changed:break
                case .ended:
                    cell.dataContentStatusView.isHighlighted = false
                    if let menuTitles = self.cellMenuItemsHandler?(itemId), !menuTitles.isEmpty {
                        let items = menuTitles.enumerated().map { index, title in
                            
                            let menuItem = PTEditMenuAction(title: title) { [weak self] in
                                Task { @MainActor [weak self] in
                                    guard let self, let current = self.currentIndexPath(for: cellModel) else { return }
                                    self.cellMenuItemsTapCallBack?(current, cellModel, title, index)
                                }
                            }
                            return menuItem
                        }

                        cell.dataContent.pt_bindEditMenu(actions: items)
                    }
                case .cancelled, .failed:
                    cell.dataContentStatusView.isHighlighted = false
                case .recognized:break
                @unknown default:break
                }
            }
        }
        longTap.minimumPressDuration = 0.5
        return longTap
    }
    
    private func requestTimeoutReschedule() {
        guard timeoutRescheduleTask == nil else { return }
        timeoutRescheduleTask = Task { @MainActor [weak self] in
            guard let self else { return }
            self.timeoutRescheduleTask = nil
            self.rescheduleSendTimeouts()
        }
    }

    /// Re-evaluate deadlines after foreground activation or direct legacy model mutation.
    public func rescheduleSendTimeouts() {
        sendTimeoutTask?.cancel()
        sendTimeoutTask = nil
        guard self.configuration.managesSendTimeouts, foregroundActive else { return }
        let now = Date().timeIntervalSince1970
        let timeout = TimeInterval(self.configuration.messageExpTime)
        var next: TimeInterval?
        var expired: [PTChatListModel] = []
        for model in chatDataArr where model.messageStatus == .Sending && model.supportsReadReceipt {
            let start = model.messageTimeStamp
            guard start.isFinite, start > 0 else { continue }
            let deadline = start + timeout
            if deadline <= now {
                if model.applySendStatus(.Error, attempt: model.sendAttempt) { expired.append(model) }
            } else {
                next = min(next ?? deadline, deadline)
            }
        }
        if !expired.isEmpty {
            let ids = Set(expired.map(\.diffId))
            for model in expired { listCollection.getRow(by: model.diffId)?.diffHash = model.diffHash }
            for case let cell as PTChatBaseCell in listCollection.contentCollectionView.visibleCells {
                if let model = cell.outputModel, ids.contains(model.diffId) {
                    cell.checkCellSendStatus(cellModel: model)
                }
            }
            for model in expired { sendTimeoutHandler?(model) }
            refreshReadStatusConfiguration()
        }
        if let next {
            sendTimeoutTask = PTMainActorBridge.after(max(0, next - now)) { [weak self] in
                self?.rescheduleSendTimeouts()
            }
        }
    }

    @discardableResult
    @nonobjc public func updateSendStatus(messageId: String, status: PTChatMessageStatus,
                                          attempt: UInt64) -> Bool {
        guard let model = message(withID: messageId),
              model.applySendStatus(status, attempt: attempt) else { return false }
        listCollection.getRow(by: model.diffId)?.diffHash = model.diffHash
        for case let cell as PTChatBaseCell in listCollection.contentCollectionView.visibleCells
            where cell.outputModel === model {
            cell.checkCellSendStatus(cellModel: model)
        }
        refreshReadStatusConfiguration()
        requestTimeoutReschedule()
        return true
    }

    private func requestVisibilityRefresh() {
        guard visibilityEnabled, visibilityRefreshTask == nil else { return }
        visibilityRefreshTask = Task { @MainActor [weak self] in
            guard let self else { return }
            self.visibilityRefreshTask = nil
            self.refreshVisibleMessages()
        }
    }

    /// Read-only visibility snapshots. No transport event or receipt mutation is implied.
    @nonobjc public func currentVisibleMessages() -> [PTChatVisibleMessage] {
        guard visibilityEnabled, visibilityActive, foregroundActive, window != nil,
              !isHidden, alpha > 0.01, UIApplication.shared.applicationState == .active else { return [] }
        let collection = listCollection.contentCollectionView
        let viewport = collection.bounds.inset(by: collection.adjustedContentInset)
        let threshold = minimumVisibleFraction.isFinite ? min(1, max(0, minimumVisibleFraction)) : 0.5
        var result: [PTChatVisibleMessage] = []
        for path in collection.indexPathsForVisibleItems.sorted() {
            guard let cell = collection.cellForItem(at: path),
                  let model = listCollection.getRow(at: path)?.dataModel as? PTChatListModel,
                  model.supportsReadReceipt,
                  visibilityFilter?(model) ?? !model.isOutgoing(ownerId: self.configuration.imOwnerId) else { continue }
            let rect = cell.frame
            let intersection = viewport.intersection(rect)
            let area = rect.width * rect.height
            guard area > 0, !intersection.isNull, !intersection.isEmpty else { continue }
            let fraction = min(1, intersection.width * intersection.height / area)
            guard fraction >= threshold else { continue }
            result.append(PTChatVisibleMessage(identity: model.diffId, messageId: model.msgId,
                                               visibleFraction: fraction))
        }
        return result
    }

    /// Call when the host changes conversation or account scope on a reused view.
    public func resetVisibilityTracking() {
        visibilityTask?.cancel()
        visibilityTask = nil
        visibleSince.removeAll()
        reportedVisible.removeAll()
        visibleMessageSetChanged?([])
        requestVisibilityRefresh()
    }

    public func refreshVisibleMessages() {
        visibilityTask?.cancel()
        visibilityTask = nil
        let candidates = currentVisibleMessages()
        let identities = Set(candidates.map(\.identity))
        let previous = Set(visibleSince.keys)
        visibleSince = visibleSince.filter { identities.contains($0.key) }
        reportedVisible.formIntersection(identities)
        let now = ProcessInfo.processInfo.systemUptime
        for item in candidates where visibleSince[item.identity] == nil { visibleSince[item.identity] = now }
        if previous != identities { visibleMessageSetChanged?(identities) }
        let dwell = minimumVisibleDuration.isFinite ? max(0, minimumVisibleDuration) : 0.3
        let qualified = candidates.filter {
            !reportedVisible.contains($0.identity) && now - (visibleSince[$0.identity] ?? now) >= dwell
        }
        reportedVisible.formUnion(qualified.map(\.identity))
        if !qualified.isEmpty { visibleMessagesHandler?(qualified) }
        if let deadline = candidates.filter({ !reportedVisible.contains($0.identity) })
            .compactMap({ visibleSince[$0.identity] }).min() {
            visibilityTask = PTMainActorBridge.after(max(0.01, deadline + dwell - now)) { [weak self] in
                self?.refreshVisibleMessages()
            }
        }
    }

    private struct ScrollAnchor {
        let identity: String
        let delta: CGFloat
    }

    private func captureScrollAnchor() -> ScrollAnchor? {
        let collection = listCollection.contentCollectionView
        let top = collection.contentOffset.y + collection.adjustedContentInset.top
        for path in collection.indexPathsForVisibleItems.sorted() {
            guard let row = listCollection.getRow(at: path),
                  let frame = collection.layoutAttributesForItem(at: path)?.frame,
                  frame.maxY > top else { continue }
            return ScrollAnchor(identity: row.diffId, delta: frame.minY - top)
        }
        return nil
    }

    private func restoreScrollAnchor(_ anchor: ScrollAnchor?) {
        guard let anchor, let row = listCollection.getRow(by: anchor.identity),
              let model = row.dataModel as? PTChatListModel,
              let path = currentIndexPath(for: model) else { return }
        let collection = listCollection.contentCollectionView
        collection.layoutIfNeeded()
        guard let frame = collection.layoutAttributesForItem(at: path)?.frame else { return }
        let minY = -collection.adjustedContentInset.top
        let maxY = max(minY, collection.contentSize.height - collection.bounds.height
                       + collection.adjustedContentInset.bottom)
        let y = frame.minY - anchor.delta - collection.adjustedContentInset.top
        collection.setContentOffset(CGPoint(x: collection.contentOffset.x, y: min(maxY, max(minY, y))),
                                    animated: false)
    }

    @nonobjc public func appendMessages(_ messages: [PTChatListModel], completion: PTCollectionCallback? = nil) {
        chatDataArr.append(contentsOf: messages)
        viewReloadData(loadFinish: completion)
    }

    @nonobjc public func prependMessages(_ messages: [PTChatListModel], completion: PTCollectionCallback? = nil) {
        let anchor = captureScrollAnchor()
        chatDataArr.insert(contentsOf: messages, at: 0)
        viewReloadData { [weak self] view in
            self?.restoreScrollAnchor(anchor)
            completion?(view)
        }
    }

    @nonobjc public func replaceMessages(_ messages: [PTChatListModel], completion: PTCollectionCallback? = nil) {
        chatDataArr = messages
        viewReloadData(loadFinish: completion)
    }

    @nonobjc public func removeMessage(identity: String, completion: PTCollectionCallback? = nil) {
        chatDataArr.removeAll { $0.diffId == identity }
        viewReloadData(loadFinish: completion)
    }

    private var lastOutgoingReceiptID: String? {
        guard self.configuration.readStatusVisibility == .lastOutgoingOnly else { return nil }
        return chatDataArr.last(where: {
            $0.supportsReadReceipt && $0.isOutgoing(ownerId: self.configuration.imOwnerId) && $0.messageStatus == .Arrived
        })?.diffId
    }

    /// Resolve the current collection location, not the path captured at cell creation.
    private func currentIndexPath(for model: PTChatListModel) -> IndexPath? {
        guard messageStore.uniqueStable(model.diffId) === model else { return nil }
        if let path = publishedPositions[model.diffId],
           listCollection.getRow(at: path)?.dataModel === model { return path }
        // Legacy callers may update the collection directly; verify the actual snapshot.
        for (sectionIndex, section) in listCollection.collectionSectionDatas.enumerated() {
            if let row = section.rows?.firstIndex(where: { $0.dataModel === model }) {
                let path = IndexPath(item: row, section: sectionIndex)
                if listCollection.getRow(at: path)?.dataModel === model {
                    publishedPositions[model.diffId] = path
                    return path
                }
            }
        }
        return nil
    }

    /// Returns nil for missing or ambiguous external IDs.
    public func message(withID id: String) -> PTChatListModel? {
        messageStore.uniqueExternal(id)
    }

    /// Returns the unique stable identity, even if the external ID was rebound.
    public func message(withIdentity identity: String) -> PTChatListModel? {
        messageStore.uniqueStable(identity)
    }

    /// Local identity lookup is independent of the compatibility diffId.
    public func message(withLocalIdentity identity: String) -> PTChatListModel? {
        let matches = messageStore.localMatches(identity)
        guard matches.count == 1, let model = matches.first,
              messageStore.uniqueStable(model.diffId) === model else { return nil }
        return model
    }

    /// Bind a server ID to an existing stable identity without replacing the row.
    @discardableResult
    public func bindMessageID(identity: String, messageID: String) -> PTChatIdentityBindingResult {
        messageStore.bind(identity: identity, externalID: messageID)
    }

    @nonobjc public func messageStateSnapshots() -> [PTChatMessageStateSnapshot] {
        messageStore.snapshots
    }

    /// Coalesce explicit modern update requests within one MainActor scheduling turn.
    /// Legacy viewReloadData remains immediate. Every queued completion runs once.
    public func scheduleMessageReload(completion: PTCollectionCallback? = nil) {
        if let completion { queuedReloadCompletions.append(completion) }
        guard coalescedReloadTask == nil else { return }
        coalescedReloadTask = Task { @MainActor [weak self] in
            guard let self else { return }
            self.coalescedReloadTask = nil
            let completions = self.queuedReloadCompletions
            self.queuedReloadCompletions.removeAll(keepingCapacity: true)
            self.viewReloadData { view in completions.forEach { $0(view) } }
        }
    }

    /// Apply a remote receipt without restarting content resources.
    @discardableResult
    @nonobjc public func updateReadStatus(messageId: String, status: PTChatReadStatus,
                                          readAt: TimeInterval? = nil) -> Bool {
        updateReadReceipts([messageId: PTChatReadReceipt(status: status, readAt: readAt)]).contains(messageId)
    }

    @discardableResult
    @nonobjc public func updateReadStatus(messageIds: [String], status: PTChatReadStatus) -> Set<String> {
        var receipts: [String: PTChatReadReceipt] = [:]
        for id in messageIds { receipts[id] = PTChatReadReceipt(status: status) }
        return updateReadReceipts(receipts)
    }

    /// Returns only IDs whose state changed; missing/ambiguous IDs remain caller-owned.
    @discardableResult
    @nonobjc public func updateReadReceipts(_ receipts: [String: PTChatReadReceipt],
                                           authoritative: Bool = false) -> Set<String> {
        applyReadReceipts(receipts, authoritative: authoritative).changed
    }

    /// Detailed batch outcome distinguishes absent, ambiguous and unchanged targets.
    @discardableResult
    @nonobjc public func applyReadReceipts(_ receipts: [String: PTChatReadReceipt],
                                          authoritative: Bool = false) -> PTChatReceiptBatchResult {
        let config = configuration
        let lastID = lastOutgoingReceiptID
        var result = PTChatReceiptBatchResult()
        var changedModels: [PTChatListModel] = []
        var layoutChanged = false
        for (id, receipt) in receipts {
            guard !messageStore.externalMatches(id).isEmpty else { result.missing.insert(id); continue }
            guard let model = messageStore.uniqueExternal(id) else {
                result.ambiguous.insert(id); continue
            }
            guard model.supportsReadReceipt else { result.ineligible.insert(id); continue }
            let last = lastID == model.diffId
            let before = config.readStatusHeight(for: model, isLastOutgoing: last)
            guard model.applyReadReceipt(receipt, authoritative: authoritative) else {
                result.unchanged.insert(id); continue
            }
            result.changed.insert(id)
            changedModels.append(model)
            layoutChanged = layoutChanged || before != config.readStatusHeight(for: model, isLastOutgoing: last)
        }
        guard !result.changed.isEmpty else { return result }
        let identities = Set(changedModels.map(\.diffId))
        for section in listCollection.collectionSectionDatas {
            for row in section.rows ?? [] where identities.contains(row.diffId) {
                if let model = row.dataModel as? PTChatListModel { row.diffHash = model.diffHash }
            }
        }
        for case let cell as PTChatBaseCell in listCollection.contentCollectionView.visibleCells {
            guard let model = cell.outputModel, identities.contains(model.diffId) else { continue }
            cell.refreshReadStatus(cellModel: model)
        }
        if layoutChanged {
            let anchor = captureScrollAnchor()
            listCollection.invalidateRuntimeLayout()
            restoreScrollAnchor(anchor)
        }
        return result
    }

    /// Reapply explicit legacy/global configuration changes to visible status chrome and layout.
    public func refreshReadStatusConfiguration() {
        let anchor = captureScrollAnchor()
        let lastID = lastOutgoingReceiptID
        for case let cell as PTChatBaseCell in listCollection.contentCollectionView.visibleCells {
            guard let model = cell.outputModel else { continue }
            cell.isLastOutgoingReceipt = lastID == model.diffId
            cell.refreshReadStatus(cellModel: model)
        }
        listCollection.invalidateRuntimeLayout()
        restoreScrollAnchor(anchor)
        requestTimeoutReschedule()
    }

    ///刷新数据
    public func viewReloadData(loadFinish:PTCollectionCallback? = nil) {
        requestTimeoutReschedule()
        let collection = listCollection.contentCollectionView
        let anchor = scrollPolicy == .preservePosition || scrollPolicy == .bottomIfNear ? captureScrollAnchor() : nil
        let distance = collection.contentSize.height - collection.bounds.height
            + collection.adjustedContentInset.bottom - collection.contentOffset.y
        let shouldScroll = scrollPolicy == .alwaysBottom || (scrollPolicy == .bottomIfNear && distance <= 80)
        let finish: PTCollectionCallback = { [weak self] view in
            if let self {
                self.publishedPositions.removeAll(keepingCapacity: true)
                for (sectionIndex, section) in self.listCollection.collectionSectionDatas.enumerated() {
                    for (rowIndex, row) in (section.rows ?? []).enumerated() {
                        self.publishedPositions[row.diffId] = IndexPath(item: rowIndex, section: sectionIndex)
                    }
                }
                if self.configuration.readStatusVisibility == .lastOutgoingOnly {
                    self.refreshReadStatusConfiguration()
                }
                if shouldScroll { view.scrollToBottom(animated: false) }
                else { self.restoreScrollAnchor(anchor) }
                self.refreshVisibleMessages()
            }
            loadFinish?(view)
        }
        if !chatDataArr.isEmpty {
            var sections = [PTSection]()
            var seen = Set<String>()
            let models = chatDataArr
            let rows:[PTRows] = models.compactMap { value in
                let diffIdentifier = value.diffId
                guard seen.insert(diffIdentifier).inserted else {
                    #if DEBUG
                    PTNSLogConsole("MessageKit rejected duplicate stable identity (redacted)")
                    #endif
                    duplicateIdentityHandler?(diffIdentifier)
                    return nil
                }
                switch value.messageType {
                case .SystemMessage:
                    return PTRows(ID: PTChatSystemMessageCell.ID, diffId: diffIdentifier, diffHash: value.diffHash, dataModel: value)
                case .Text:
                    return PTRows(ID: PTChatTextCell.ID, diffId: diffIdentifier, diffHash: value.diffHash, dataModel: value)
                case .Media:
                    return PTRows(ID: PTChatMediaCell.ID, diffId: diffIdentifier, diffHash: value.diffHash, dataModel: value)
                case .Map:
                    return PTRows(ID: PTChatMapCell.ID, diffId: diffIdentifier, diffHash: value.diffHash, dataModel: value)
                case .Voice:
                    return PTRows(ID: PTChatVoiceCell.ID, diffId: diffIdentifier, diffHash: value.diffHash, dataModel: value)
                case .Typing:
                    return PTRows(ID: PTChatTypingIndicatorCell.ID, diffId: diffIdentifier, diffHash: value.diffHash, dataModel: value)
                case .File:
                    return PTRows(ID: PTChatFileCell.ID, diffId: diffIdentifier, diffHash: value.diffHash, dataModel: value)
                case .CustomerMessage:
                    guard !value.customerCellId.stringIsEmpty() else { return nil }
                    return PTRows(ID: value.customerCellId, diffId: diffIdentifier, diffHash: value.diffHash, dataModel: value)
                }
            }
            let section = PTSection(identifier: chatSectionIdentifier, rows: rows)
            sections.append(section)
            listCollection.showCollectionDetail(collectionData: sections,
                reconfigureUnchanged: !configuration.skipsUnchangedMessageReconfigure, finishTask: finish)
        } else {
            listCollection.clearAllData(finishTask: finish)
        }
    }
    
    fileprivate func resendMessage(cellModel:PTChatListModel,indexPath:IndexPath) {
        guard messageStore.uniqueStable(cellModel.diffId) === cellModel,
              let currentIndex = chatDataArr.firstIndex(where: { $0 === cellModel }) else {
            return
        }

        let currentModel = chatDataArr[currentIndex]
        guard currentModel === cellModel, currentModel.messageStatus == .Error else { return }
        currentModel.beginSendAttempt()
        let inPlace = self.configuration.retryInPlace
        if !inPlace {
            chatDataArr.remove(at: currentIndex)
            chatDataArr.append(currentModel)
        }
        self.viewReloadData { [weak self] _ in
            guard let self, let path = self.currentIndexPath(for: currentModel) else { return }
            if !inPlace { self.listCollection.contentCollectionView.scrollToBottom() }
            self.resendMessageHandler?(currentModel, path)
        }
    }
    
    func listContentInset(bottomInset:CGFloat = 0,topInset:CGFloat = 0) {
        listCollection.contentCollectionView.contentInsetAdjustmentBehavior = .never
        listCollection.contentCollectionView.contentInset.top = topInset
        listCollection.contentCollectionView.contentInset.bottom = bottomInset
    }
}
