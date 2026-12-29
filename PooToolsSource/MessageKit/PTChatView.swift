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
    private var messageIndexDirty = false
    private var stateScope = UUID()
    private var scopeAwaitingData = false
    private var pendingStateTask: Task<Void, Never>?
    private var pendingStateMutations: [PTChatStateMutation] = []
    private var pendingStateCallbacks: [(count: Int, callback: ((PTChatStateTransactionResult) -> Void)?)] = []
    @nonobjc public private(set) var diagnostics = PTChatDiagnosticsSnapshot()
    @nonobjc public var diagnosticHandler: ((PTChatDiagnosticEvent) -> Void)?
    @nonobjc public var currentStateScope: UUID { stateScope }
    public func resetDiagnostics() { diagnostics = PTChatDiagnosticsSnapshot(); configuration.resetMeasurementDiagnostics() }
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
        didSet { scopeAwaitingData = false; messageIndexDirty = true; requestTimeoutReschedule() }
    }
    private var sendTimeoutTask: Task<Void, Never>?
    private var timeoutRescheduleTask: Task<Void, Never>?
    private var visibilityTask: Task<Void, Never>?
    private var dwellTracker = PTChatDwellTracker()
    private var keyboardScreenFrame: CGRect?
    public var scrollPolicy: PTChatScrollPolicy = .callerControlled
    public var paginationEnabled = false
    public private(set) var paginationState: PTChatPaginationState = .idle
    private var paginationGeneration: UInt64 = 0
    private var paginationCommitGeneration: UInt64?
    private var paginationPageToken: PTChatPageToken?
    private var paginationSeenTokens = Set<PTChatPageToken>()
    private var paginationRefreshToken: PTRefreshToken?
    private var customBindingGeneration: UInt64 = 0
    private var customBindingGenerations: [String: UInt64] = [:]
    public var visibilityEnabled = false { didSet { refreshVisibleMessages() } }
    public var visibilityActive = true { didSet { refreshVisibleMessages() } }
    public var minimumVisibleFraction: CGFloat = 0.5
    public var minimumVisibleDuration: TimeInterval = 0.3
    @nonobjc public var visibilityFilter: ((PTChatListModel) -> Bool)?
    @nonobjc public var visibleMessagesHandler: (([PTChatVisibleMessage]) -> Void)?
    @nonobjc public var visibleMessageSetChanged: ((Set<String>) -> Void)?
    @nonobjc public var sendTimeoutHandler: ((PTChatListModel) -> Void)?
    @nonobjc public var duplicateIdentityHandler: ((String) -> Void)?
    /// Typed custom-message registration layered over the legacy handler/cell APIs.
    @nonobjc public let customMessageRegistry = PTChatCustomMessageRegistry()
    /// Windowing is opt-in. The view never trims `chatDataArr` automatically.
    public var messageWindowPolicy: PTChatMessageWindowPolicy = .unbounded
    @nonobjc public var messageWindowReadback: ((PTChatMessageWindowPlan) -> Void)?

    deinit {
        sendTimeoutTask?.cancel()
        timeoutRescheduleTask?.cancel()
        visibilityTask?.cancel()
        visibilityRefreshTask?.cancel()
        coalescedReloadTask?.cancel()
        pendingStateTask?.cancel()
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
            let traits = environment.traitCollection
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
                
                switch cellModel.messageType {
                case .Text, .Map, .Media, .Voice, .File:
                    let size = config.contentSize(for: cellModel, containerWidth: containerWidth)
                    cellHeight = config.messageHeight(for: cellModel, contentHeight: size.height,
                                                       isLastOutgoing: lastReceiptID == cellModel.diffId, containerWidth: containerWidth, traits: traits)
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
                    if let self,
                       self.isRegisteredCustomMessage(cellModel),
                       let fullHeight = customerCellHeightHandler?(cellModel,index) { cellHeight = fullHeight }
                    else if let self, !self.hasKnownCustomType(cellModel) {
                        let size = config.contentSize(for: cellModel, containerWidth: containerWidth)
                        cellHeight = config.messageHeight(for: cellModel, contentHeight: size.height,
                                                          isLastOutgoing: lastReceiptID == cellModel.diffId,
                                                          containerWidth: containerWidth, traits: traits)
                    }
                    else if let height = customerCellContentHeightHandler?(cellModel,index) {
                        cellHeight = config.messageHeight(for: cellModel, contentHeight: height,
                            isLastOutgoing: lastReceiptID == cellModel.diffId, containerWidth: containerWidth, traits: traits)
                    } else { cellHeight = 44 }
                }
                return cellHeight.isFinite && cellHeight > 0 ? cellHeight : 44
            }
        }
        view.cellInCollection = { [weak self] collectionView, sectionModel, indexPath in
            guard let self,
                  let rows = sectionModel.rows,
                  rows.indices.contains(indexPath.item) else {
                return nil
            }

            let itemRow = rows[indexPath.item]
            self.diagnostics.messageBindings += 1
            guard let cellModel = itemRow.dataModel as? PTChatListModel else {
                return nil
            }

            let baseCell = collectionView.dequeueReusableCell(withReuseIdentifier: itemRow.ID, for: indexPath)
            if let cell = baseCell as? PTChatBaseCell {
                cell.chatConfiguration = self.configuration
                cell.listManagesSendTimeout = self.configuration.managesSendTimeouts
                cell.isLastOutgoingReceipt = self.lastOutgoingReceiptID == cellModel.diffId
                self.installMessageStateHandlers(on: cell)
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

            if cellModel.messageType == .CustomerMessage && self.isRegisteredCustomMessage(cellModel) {
                guard let cell = self.customerCellHandler?(collectionView, sectionModel, indexPath, baseCell) else {
                    return nil
                }
                cell.chatConfiguration = self.configuration
                cell.listManagesSendTimeout = self.configuration.managesSendTimeouts
                cell.isLastOutgoingReceipt = self.lastOutgoingReceiptID == cellModel.diffId
                if cell.outputModel !== cellModel { cell.setBaseSubviews(cellModel: cellModel) }
                cell.refreshReadStatus(cellModel: cellModel)
                self.installMessageStateHandlers(on: cell)
                cell.checkCellSendStatus(cellModel: cellModel)
                let context = self.bindCustomMessage(cellModel)
                let longTap = self.cellLongTap(cell: cell, itemId: itemRow.ID, cellModel: cellModel,
                                               indexPath: indexPath, customContext: context)
                cell.replaceMessageGestures([longTap])
                return cell
            }

            guard let cell = baseCell as? PTChatBaseCell else {
                return nil
            }

            cell.listManagesSendTimeout = self.configuration.managesSendTimeouts
            cell.isLastOutgoingReceipt = self.lastOutgoingReceiptID == cellModel.diffId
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
            if let tap = gestures.first as? UITapGestureRecognizer { tap.require(toFail: longTap) }
            cell.replaceMessageGestures(gestures)

            cell.userIcon.removeTargetAndAction()
            cell.userIcon.addActionHandlers { [weak self] _ in
                guard let self, let current = self.currentIndexPath(for: cellModel) else { return }
                self.userIconTapHandler?(cellModel, current)
            }
            return cell
        }
        view.collectionViewDidScroll = { [weak self] _ in self?.refreshVisibleMessages() }
        view.collectionWillDisplay = { [weak self] _, cell, _, _ in
            (cell as? PTChatBaseCell)?.willDisplayMessage()
            self?.requestVisibilityRefresh()
        }
        view.collectionDidEndDisplay = { [weak self] _, cell, _, _ in
            (cell as? PTChatBaseCell)?.didEndMessageDisplay()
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
                    // A duplicate release callback must not end the active pull.
                    if let header = self.listCollection.contentCollectionView.pt.header,
                       let token = header.currentRefreshToken,
                       token != self.paginationRefreshToken {
                        header.endRefreshing(using: token)
                    }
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
            PTGCDManager.shared.runOnMain {
                self?.restoreScrollAnchor(anchor)
                self?.refreshVisibleMessages()
            }
        }
        requestTimeoutReschedule()
    }

    @discardableResult
    public func beginPagination() -> NSNumber? {
        beginPagination(pageToken: paginationPageToken)
    }

    @discardableResult
    public func beginPagination(pageToken: PTChatPageToken?) -> NSNumber? {
        guard paginationState != .loading, paginationState != .exhausted else { return nil }
        if let pageToken, paginationSeenTokens.contains(pageToken) {
            diagnostics.paginationTokenConflicts += 1
            diagnosticHandler?(.paginationTokenConflict)
            return nil
        }
        paginationGeneration &+= 1
        paginationCommitGeneration = nil
        paginationPageToken = pageToken
        paginationRefreshToken = listCollection.contentCollectionView.pt.header?.currentRefreshToken
        // Only a successfully committed cursor is consumed. A failed request
        // must be retryable with the same opaque token and a new generation.
        paginationState = .loading
        return NSNumber(value: paginationGeneration)
    }

    public func finishPagination(generation: NSNumber, hasMore: Bool, succeeded: Bool,
                                nextPageToken: PTChatPageToken? = nil) {
        finishPagination(generation: generation, hasMore: hasMore, succeeded: succeeded,
                         nextPageToken: nextPageToken, preservingPageToken: false)
    }

    private func endPaginationRefresh() {
        guard let token = paginationRefreshToken else { return }
        paginationRefreshToken = nil
        listCollection.contentCollectionView.pt.header?.endRefreshing(using: token)
    }

    private func finishPagination(generation: NSNumber, hasMore: Bool, succeeded: Bool,
                                  nextPageToken: PTChatPageToken?, preservingPageToken: Bool) {
        guard paginationState == .loading, generation.uint64Value == paginationGeneration else { return }
        paginationCommitGeneration = nil
        if succeeded, hasMore, !preservingPageToken {
            if let nextPageToken, nextPageToken == paginationPageToken || paginationSeenTokens.contains(nextPageToken) {
                diagnostics.paginationTokenConflicts += 1
                diagnosticHandler?(.paginationTokenConflict)
                paginationState = .failed
                endPaginationRefresh()
                return
            }
            if let current = paginationPageToken { paginationSeenTokens.insert(current) }
            paginationPageToken = nextPageToken
        } else if succeeded, !hasMore {
            if let current = paginationPageToken { paginationSeenTokens.insert(current) }
            paginationPageToken = nil
        }
        paginationState = succeeded ? (hasMore ? .idle : .exhausted) : .failed
        endPaginationRefresh()
    }

    public func cancelPagination() {
        paginationGeneration &+= 1
        paginationCommitGeneration = nil
        paginationPageToken = nil
        paginationSeenTokens.removeAll()
        paginationState = .idle
        endPaginationRefresh()
    }

    public var currentPaginationGeneration: NSNumber { NSNumber(value: paginationGeneration) }
    @nonobjc public var currentPaginationPageToken: PTChatPageToken? { paginationPageToken }

    @nonobjc @discardableResult public func commitHistoryPage(_ page: PTChatMessagePage,
        generation: NSNumber, scope: UUID, completion: PTCollectionCallback? = nil) -> Bool {
        guard page.requestToken == paginationPageToken else {
            diagnostics.paginationTokenConflicts += 1
            diagnosticHandler?(.paginationTokenConflict)
            return false
        }
        let models = page.messages.map(PTChatListModel.init(value:))
        guard commitHistoryPage(models, generation: generation, scope: scope,
                                hasMore: page.hasMore, nextPageToken: page.nextToken,
                                completion: completion) else { return false }
        return true
    }

    /// Modern pagination path: reject a stale/duplicate response before it inserts any messages.
    @nonobjc @discardableResult public func commitHistoryPage(_ messages: [PTChatListModel],
        generation: NSNumber, scope: UUID, hasMore: Bool,
        nextPageToken: PTChatPageToken? = nil,
        preservingPageToken: Bool = false,
        completion: PTCollectionCallback? = nil) -> Bool {
        guard scope == stateScope, !scopeAwaitingData, paginationState == .loading,
              generation.uint64Value == paginationGeneration,
              paginationCommitGeneration == nil else { return false }
        if hasMore, !preservingPageToken, let nextPageToken,
           nextPageToken == paginationPageToken || paginationSeenTokens.contains(nextPageToken) {
            finishPagination(generation: generation, hasMore: true, succeeded: true,
                             nextPageToken: nextPageToken)
            return false
        }
        paginationCommitGeneration = generation.uint64Value
        // A history page may overlap the current first page. Merge by local ID
        // first and server ID second; do not silently drop a conflicting row.
        ensureMessageIndex()
        var unique: [PTChatListModel] = []
        for model in messages {
            let localCandidates = messageStore.localMatches(model.localID)
            let remoteCandidates = PTChatMessageStore.validExternal(model.serverID)
                ? messageStore.externalMatches(model.serverID) : []
            if localCandidates.count > 1 || remoteCandidates.count > 1 {
                diagnostics.identityConflicts += 1
                diagnosticHandler?(.identityMappingConflict)
                continue
            }
            let localMatch = localCandidates.first
            let remoteMatch = remoteCandidates.first
            if let existing = localMatch ?? remoteMatch {
                if let remoteMatch, remoteMatch.localID != model.localID {
                    diagnostics.identityConflicts += 1
                    diagnosticHandler?(.identityMappingConflict)
                }
                if localMatch != nil, remoteMatch != nil, localMatch !== remoteMatch {
                    diagnostics.identityConflicts += 1
                    diagnosticHandler?(.identityMappingConflict)
                }
                mergeHistoryModel(model, into: existing)
                continue
            }
            if unique.contains(where: { $0.localID == model.localID ||
                (PTChatMessageStore.validExternal(model.serverID) && $0.serverID == model.serverID) }) {
                diagnostics.identityConflicts += 1
                diagnosticHandler?(.identityMappingConflict)
                continue
            }
            unique.append(model)
        }
        prependMessages(unique) { [weak self] view in
            guard let self, self.stateScope == scope, self.paginationGeneration == generation.uint64Value,
                  self.paginationState == .loading else { return }
            self.finishPagination(generation: generation, hasMore: hasMore, succeeded: true,
                                  nextPageToken: nextPageToken, preservingPageToken: preservingPageToken)
            guard self.paginationState == (hasMore ? .idle : .exhausted) else { return }
            completion?(view)
        }
        return true
    }

    private func mergeHistoryModel(_ incoming: PTChatListModel, into existing: PTChatListModel) {
        guard incoming.conversationID.isEmpty || existing.conversationID.isEmpty ||
                incoming.conversationID == existing.conversationID else {
            diagnostics.identityConflicts += 1
            diagnosticHandler?(.identityMappingConflict)
            return
        }
        if existing.serverID.isEmpty, !incoming.serverID.isEmpty {
            existing.serverID = incoming.serverID
        } else if !existing.serverID.isEmpty, !incoming.serverID.isEmpty,
                  existing.serverID != incoming.serverID {
            diagnostics.identityConflicts += 1
            diagnosticHandler?(.identityMappingConflict)
        }
        if existing.conversationID.isEmpty { existing.conversationID = incoming.conversationID }
        if existing.messageTimeStamp <= 0 { existing.messageTimeStamp = incoming.messageTimeStamp }
        if existing.attachmentValue == nil {
            existing.attachmentValue = incoming.attachmentValue
        } else if let incomingAttachment = incoming.attachmentValue {
            existing.attachmentValue = PTChatMessageMerger.mergeAttachment(local: existing.attachmentValue,
                                                                             remote: incomingAttachment)
        }
        if incoming.attempt >= existing.attempt {
            _ = existing.applyRemoteSendStatus(incoming.messageStatus,
                                                attempt: incoming.attempt,
                                                timestamp: incoming.messageTimeStamp)
        }
        _ = existing.applyReadReceipt(incoming.readReceipt)
        if existing.deliveryStatus.rawValue < incoming.deliveryStatus.rawValue {
            existing.deliveryStatus = incoming.deliveryStatus
        }
        // Do not replace a local pending payload with a history placeholder.
        if existing.msgContent == nil || existing.messageStatus != .Sending {
            if incoming.msgContent != nil {
                existing.msgContent = incoming.msgContent
                existing.messageType = incoming.messageType
            }
        }
    }

    private func installActivityObservers() {
        NotificationCenter.default.addObserver(self, selector: #selector(chatActivityChanged(_:)),
                                               name: UIApplication.willResignActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(chatActivityChanged(_:)),
                                               name: UIApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(chatMemoryWarning(_:)),
                                               name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(chatContentSizeChanged(_:)),
                                               name: UIContentSizeCategory.didChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(chatKeyboardChanged(_:)),
                                               name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(chatKeyboardChanged(_:)),
                                               name: UIResponder.keyboardWillHideNotification, object: nil)
    }

    @objc private func chatKeyboardChanged(_ notification: Notification) {
        // Keyboard notifications are process-wide. In a multi-scene app an
        // unrelated scene must not change this chat's visible-message region.
        // UIKit does not expose a public keyboard-scene userInfo key. The
        // keyboard notification object is the UIScreen containing the
        // keyboard; use that public contract instead of a private/nonexistent
        // UIResponder member.
        guard keyboardNotificationAffectsChatWindow(notification) else { return }
        keyboardScreenFrame = notification.name == UIResponder.keyboardWillHideNotification ? nil
            : (notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue
        requestVisibilityRefresh()
    }

    private func keyboardNotificationAffectsChatWindow(_ notification: Notification) -> Bool {
        guard let chatWindow = window else { return false }
        guard let chatScreen = chatWindow.windowScene?.screen else { return true }
        if let keyboardScreen = notification.object as? UIScreen {
            return keyboardScreen === chatScreen
        }
        guard let value = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue else {
            return true
        }

        let keyboardFrame = value.cgRectValue
        guard !keyboardFrame.isNull, !keyboardFrame.isEmpty else { return true }
        let chatFrame = chatWindow.convert(chatWindow.bounds, to: chatScreen.coordinateSpace)
        let keyboardCenter = CGPoint(x: keyboardFrame.midX, y: keyboardFrame.midY)
        return chatFrame.intersects(keyboardFrame) || chatFrame.contains(keyboardCenter)
    }

    @objc private func chatContentSizeChanged(_ notification: Notification) {
        configuration.clearMessageLayoutCache()
        refreshReadStatusConfiguration()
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
        for case let cell as PTChatBaseCell in listCollection.contentCollectionView.visibleCells {
            if foregroundActive && window != nil { cell.willDisplayMessage() }
            else { cell.didEndMessageDisplay() }
        }
        refreshVisibleMessages()
        requestTimeoutReschedule()
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { activeVoiceCell?.stopPlaying() }
        for case let cell as PTChatBaseCell in listCollection.contentCollectionView.visibleCells {
            if window != nil && foregroundActive { cell.willDisplayMessage() }
            else { cell.didEndMessageDisplay() }
        }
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
        let anchor = lastAdaptiveLayoutSignature != nil ? captureScrollAnchor() : nil
        lastAdaptiveLayoutSignature = signature

        // English: Size the message list to the local visible pane so cells and sender metadata share one coordinate space.
        // Español: Ajusta la lista de mensajes al panel visible local para compartir un solo sistema de coordenadas.
        // 中文：让消息列表使用局部可视面板，使 Cell 和发送者信息处于同一坐标系。
        listCollection.snp.remakeConstraints { make in
            make.left.equalToSuperview().offset(visibleRect.minX)
            make.right.equalToSuperview().inset(max(0, bounds.width - visibleRect.maxX))
            make.top.bottom.equalToSuperview()
        }
        invalidateChatLayout()
        if let anchor {
            Task { @MainActor [weak self] in
                guard let self, self.lastAdaptiveLayoutSignature == signature,
                      abs(self.listCollection.contentCollectionView.contentOffset.y - anchor.offsetAtCapture) < 1,
                      !self.listCollection.contentCollectionView.isDragging else { return }
                self.restoreScrollAnchor(anchor)
            }
        }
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
    
    @discardableResult
    public func registerCustomMessage(typeID: String, cellIdentifier: String) -> PTChatCustomMessageRegistrationResult {
        customMessageRegistry.register(typeID: typeID, cellIdentifier: cellIdentifier)
    }

    private func customCellIdentifier(for model: PTChatListModel) -> String? {
        guard model.messageType == .CustomerMessage else { return nil }
        if let rawType = model.customMessageType, !rawType.isEmpty {
            return customMessageRegistry.registration(for: rawType)?.cellIdentifier
        }
        let legacy = model.customerCellId.trimmingCharacters(in: .whitespacesAndNewlines)
        return legacy.isEmpty ? nil : legacy
    }

    private func isRegisteredCustomMessage(_ model: PTChatListModel) -> Bool {
        customCellIdentifier(for: model) != nil
    }

    private func hasKnownCustomType(_ model: PTChatListModel) -> Bool {
        guard let rawType = model.customMessageType, !rawType.isEmpty else { return isRegisteredCustomMessage(model) }
        return customMessageRegistry.registration(for: rawType) != nil
    }

    private func bindCustomMessage(_ model: PTChatListModel) -> PTChatCustomMessageContext? {
        guard let rawType = model.customMessageType, !rawType.isEmpty,
              isRegisteredCustomMessage(model) else { return nil }
        customBindingGeneration &+= 1
        customBindingGenerations[model.localID] = customBindingGeneration
        return PTChatCustomMessageContext(stableID: model.localID, scopeID: stateScope,
                                          bindingGeneration: customBindingGeneration,
                                          typeID: PTChatCustomMessageTypeID(rawValue: rawType))
    }

    @nonobjc public func customMessageContext(for identity: String) -> PTChatCustomMessageContext? {
        ensureMessageIndex()
        let localMatches = messageStore.localMatches(identity)
        guard localMatches.count == 1, let model = localMatches.first,
              let rawType = model.customMessageType, !rawType.isEmpty,
              isRegisteredCustomMessage(model),
              let generation = customBindingGenerations[model.localID] else { return nil }
        return PTChatCustomMessageContext(stableID: model.localID, scopeID: stateScope,
                                          bindingGeneration: generation,
                                          typeID: PTChatCustomMessageTypeID(rawValue: rawType))
    }

    private func isCurrentCustomContext(_ context: PTChatCustomMessageContext?, model: PTChatListModel) -> Bool {
        guard let context else { return true }
        let localMatches = messageStore.localMatches(model.localID)
        return context.scopeID == stateScope && context.stableID == model.localID &&
            customBindingGenerations[model.localID] == context.bindingGeneration &&
            localMatches.count == 1 && localMatches.first === model
    }

    func cellLongTap(cell:PTChatBaseCell,itemId:String,cellModel:PTChatListModel,indexPath:IndexPath,
                     customContext: PTChatCustomMessageContext? = nil) ->UILongPressGestureRecognizer {
        let longTap = UILongPressGestureRecognizer { [weak self, weak cell] sender in
            if let longGes = sender as? UILongPressGestureRecognizer,
               let self,
               let cell, cell.outputModel === cellModel,
               self.isCurrentCustomContext(customContext, model: cellModel),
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
    
    private func installMessageStateHandlers(on cell: PTChatBaseCell) {
        cell.sendMessageError = { [weak self] model in
            guard let self, let path = self.currentIndexPath(for: model) else { return }
            self.resendMessage(cellModel: model, indexPath: path)
        }
        cell.sendExp = { [weak self, weak cell] model in
            guard let self, self.message(withIdentity: model.diffId) === model,
                  model.messageStatus == .Sending else { return }
            model.messageStatus = .Error
            if cell?.outputModel === model { cell?.checkCellSendStatus(cellModel: model) }
        }
        cell.resourceStateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .loading: self.diagnostics.resourceStarts += 1
            case .ready: self.diagnostics.resourceReady += 1
            case .failed: self.diagnostics.resourceFailures += 1
            case .cancelled: self.diagnostics.resourceCancellations += 1
            case .idle: break
            }
            self.diagnosticHandler?(.resourceState(state))
        }
    }

    @discardableResult public func retryResource(identity: String) -> Bool {
        guard let model = message(withIdentity: identity) else { return false }
        for case let cell as PTChatBaseCell in listCollection.contentCollectionView.visibleCells
            where cell.outputModel === model { return cell.retryResourceLoad() }
        return false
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
        guard self.configuration.managesSendTimeouts, foregroundActive, !scopeAwaitingData else { return }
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
            diagnosticHandler?(.sendTimeout(count: expired.count))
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
        guard visibilityEnabled, visibilityActive, foregroundActive, !scopeAwaitingData, let window,
              UIApplication.shared.applicationState == .active,
              window.windowScene?.activationState == .foregroundActive || window.windowScene == nil else { return [] }
        ensureMessageIndex()
        let collection = listCollection.contentCollectionView
        var viewport = collection.bounds.inset(by: collection.adjustedContentInset)
            .intersection(collection.convert(window.bounds, from: window))
        var ancestor: UIView? = collection
        while let view = ancestor {
            guard !view.isHidden, view.alpha > 0.01 else { return [] }
            if view.clipsToBounds {
                viewport = viewport.intersection(collection.convert(view.bounds, from: view))
            }
            ancestor = view.superview
        }
        guard !viewport.isNull, !viewport.isEmpty else { return [] }
        let keyboard = keyboardScreenFrame.map { collection.convert($0, from: window.screen.coordinateSpace) }
        let threshold = minimumVisibleFraction.isFinite ? min(1, max(0, minimumVisibleFraction)) : 0.5
        var result: [PTChatVisibleMessage] = []
        for path in collection.indexPathsForVisibleItems.sorted() {
            guard let cell = collection.cellForItem(at: path),
                  let model = listCollection.getRow(at: path)?.dataModel as? PTChatListModel,
                  messageStore.uniqueStable(model.diffId) === model, model.supportsReadReceipt,
                  visibilityFilter?(model) ?? !model.isOutgoing(ownerId: self.configuration.imOwnerId) else { continue }
            let fraction = PTChatVisibilityGeometry.fraction(of: cell.frame, inside: viewport, occludedBy: keyboard)
            guard fraction > 0, fraction >= threshold else { continue }
            result.append(PTChatVisibleMessage(identity: model.diffId, messageId: model.msgId,
                                               visibleFraction: fraction))
        }
        return result
    }

    /// Call when the host changes conversation or account scope on a reused view.
    public func resetVisibilityTracking() {
        visibilityTask?.cancel()
        visibilityTask = nil
        dwellTracker.reset()
        visibleMessageSetChanged?([])
        requestVisibilityRefresh()
    }

    public func refreshVisibleMessages() {
        visibilityTask?.cancel()
        visibilityTask = nil
        let scope = stateScope
        let candidates = currentVisibleMessages()
        guard stateScope == scope else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let result = dwellTracker.update(Set(candidates.map(\.identity)), now: now,
                                         duration: minimumVisibleDuration)
        if let deadline = result.nextDeadline {
            visibilityTask = PTMainActorBridge.after(max(0.01, deadline - now)) { [weak self] in
                self?.refreshVisibleMessages()
            }
        }
        if result.changed { visibleMessageSetChanged?(result.current) }
        guard stateScope == scope, visibilityActive, visibilityEnabled else { return }
        let qualified = candidates.filter { result.newlyQualified.contains($0.identity) }
        if !qualified.isEmpty { visibleMessagesHandler?(qualified) }
    }

    private struct ScrollAnchor {
        let identity: String
        let delta: CGFloat
        let scope: UUID
        let offsetAtCapture: CGFloat
    }

    private func captureScrollAnchor() -> ScrollAnchor? {
        let collection = listCollection.contentCollectionView
        let top = collection.contentOffset.y + collection.adjustedContentInset.top
        for path in collection.indexPathsForVisibleItems.sorted() {
            guard let row = listCollection.getRow(at: path),
                  let frame = collection.layoutAttributesForItem(at: path)?.frame,
                  frame.maxY > top else { continue }
            return ScrollAnchor(identity: row.diffId, delta: frame.minY - top, scope: stateScope,
                                offsetAtCapture: collection.contentOffset.y)
        }
        return nil
    }

    private func restoreScrollAnchor(_ anchor: ScrollAnchor?) {
        guard let anchor, anchor.scope == stateScope, let row = listCollection.getRow(by: anchor.identity),
              let model = row.dataModel as? PTChatListModel,
              let path = currentIndexPath(for: model) else { return }
        let collection = listCollection.contentCollectionView
        guard !collection.isDragging, !collection.isTracking, !collection.isDecelerating else { return }
        collection.layoutIfNeeded()
        guard let frame = collection.layoutAttributesForItem(at: path)?.frame,
              let y = PTChatScrollGeometry.restoredOffset(frameMinY: frame.minY, delta: anchor.delta,
                contentHeight: collection.contentSize.height, viewportHeight: collection.bounds.height,
                topInset: collection.adjustedContentInset.top, bottomInset: collection.adjustedContentInset.bottom) else { return }
        collection.setContentOffset(CGPoint(x: collection.contentOffset.x, y: y), animated: false)
    }

    @nonobjc public func appendMessages(_ messages: [PTChatListModel], completion: PTCollectionCallback? = nil) {
        chatDataArr.append(contentsOf: messages)
        viewReloadData(loadFinish: completion)
    }

    @nonobjc public func prependMessages(_ messages: [PTChatListModel], completion: PTCollectionCallback? = nil) {
        let anchor = captureScrollAnchor()
        chatDataArr.insert(contentsOf: messages, at: 0)
        submitMessageSnapshot(preservingHistoryAnchor: true) { [weak self] view in
            self?.restoreScrollAnchor(anchor)
            completion?(view)
        }
    }

    @nonobjc public func replaceMessages(_ messages: [PTChatListModel], completion: PTCollectionCallback? = nil) {
        chatDataArr = messages
        viewReloadData(loadFinish: completion)
    }

    /// Returns an explicit opt-in window plan. Applying the returned values is
    /// the host's decision, so pending/visible rows and the anchor are never
    /// lost as a side effect of rendering.
    @nonobjc public func messageWindowPlan(visibleIdentities: Set<String> = [],
                                           pendingIdentities: Set<String> = [],
                                           anchor: PTChatMessageAnchor? = nil) -> PTChatMessageWindowPlan {
        ensureMessageIndex()
        let values = chatDataArr.enumerated().map { index, model in
            model.valueSnapshot(source: .live, sequence: UInt64(index))
        }
        let plan = PTChatMessageWindowPlanner.plan(messages: values, policy: messageWindowPolicy,
                                                   visibleIDs: visibleIdentities,
                                                   pendingIDs: pendingIdentities, anchor: anchor)
        messageWindowReadback?(plan)
        return plan
    }

    @nonobjc public func removeMessage(identity: String, completion: PTCollectionCallback? = nil) {
        chatDataArr.removeAll { $0.diffId == identity }
        viewReloadData(loadFinish: completion)
    }

    private var lastOutgoingReceiptID: String? {
        guard self.configuration.readStatusVisibility == .lastOutgoingOnly else { return nil }
        return chatDataArr.last(where: {
            $0.supportsReadReceipt && $0.isOutgoing(ownerId: self.configuration.imOwnerId) &&
                !self.configuration.receiptPresentation(for: $0, isLastOutgoing: true).isHidden
        })?.diffId
    }

    /// Resolve the current collection location, not the path captured at cell creation.
    private func ensureMessageIndex() {
        guard messageIndexDirty else { return }
        messageStore.replace(chatDataArr)
        messageIndexDirty = false
    }

    private func currentIndexPath(for model: PTChatListModel) -> IndexPath? {
        ensureMessageIndex()
        guard !scopeAwaitingData, messageStore.uniqueStable(model.diffId) === model else { return nil }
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
        ensureMessageIndex()
        return messageStore.uniqueExternal(id)
    }

    /// Returns the unique stable identity, even if the external ID was rebound.
    public func message(withIdentity identity: String) -> PTChatListModel? {
        ensureMessageIndex()
        return messageStore.uniqueStable(identity)
    }

    /// Local identity lookup is independent of the compatibility diffId.
    public func message(withLocalIdentity identity: String) -> PTChatListModel? {
        ensureMessageIndex()
        let matches = messageStore.localMatches(identity)
        guard matches.count == 1, let model = matches.first,
              messageStore.uniqueStable(model.diffId) === model else { return nil }
        return model
    }

    /// Bind a server ID to an existing stable identity without replacing the row.
    @discardableResult
    public func bindMessageID(identity: String, messageID: String) -> PTChatIdentityBindingResult {
        ensureMessageIndex()
        return messageStore.bind(identity: identity, externalID: messageID)
    }

    @nonobjc public func messageStateSnapshots() -> [PTChatMessageStateSnapshot] {
        ensureMessageIndex()
        return messageStore.snapshots
    }

    @nonobjc public var messageIdentityDiagnostics: PTChatIdentityDiagnostics {
        ensureMessageIndex()
        return messageStore.identityDiagnostics
    }

    /// Invalidate pending external mutations when reusing the view for another account/conversation.
    /// The host should also replace its message data when changing scope.
    @nonobjc @discardableResult public func resetMessageScope() -> UUID {
        stateScope = UUID()
        scopeAwaitingData = true
        sendTimeoutTask?.cancel()
        sendTimeoutTask = nil
        timeoutRescheduleTask?.cancel()
        timeoutRescheduleTask = nil
        cancelPagination()
        activeVoiceCell?.stopPlaying()
        activeVoiceCell = nil
        for case let cell as PTChatBaseCell in listCollection.contentCollectionView.visibleCells {
            cell.didEndMessageDisplay()
        }
        publishedPositions.removeAll()
        pendingStateTask?.cancel()
        pendingStateTask = nil
        paginationPageToken = nil
        paginationSeenTokens.removeAll()
        customBindingGenerations.removeAll()
        let callbacks = pendingStateCallbacks
        pendingStateMutations.removeAll()
        pendingStateCallbacks.removeAll()
        resetVisibilityTracking()
        for entry in callbacks {
            entry.callback?(PTChatStateTransactionResult(outcomes: Array(repeating: .staleScope, count: entry.count),
                                                         changedIdentities: [], layoutChanged: false))
        }
        return stateScope
    }

    /// Applies ordered immutable mutations by stable identity, with one presentation commit.
    @discardableResult
    @nonobjc public func applyStateTransaction(_ mutations: [PTChatStateMutation],
                                               scope: UUID? = nil) -> PTChatStateTransactionResult {
        guard scope == nil || (scope == stateScope && !scopeAwaitingData) else {
            return PTChatStateTransactionResult(outcomes: Array(repeating: .staleScope, count: mutations.count),
                                                changedIdentities: [], layoutChanged: false)
        }
        ensureMessageIndex()
        let previousLast = lastOutgoingReceiptID
        var outcomes: [PTChatMutationOutcome] = []
        var changed: [String: PTChatListModel] = [:]
        var before: [String: PTChatMessageStateSnapshot] = [:]
        var beforeHeight: [String: CGFloat] = [:]
        for mutation in mutations {
            let matches = messageStore.stableMatches(mutation.identity)
            guard !matches.isEmpty else { outcomes.append(.missing); continue }
            guard matches.count == 1, let model = matches.first else { outcomes.append(.ambiguous); continue }
            guard model.supportsReadReceipt else { outcomes.append(.ineligible); continue }
            if before[mutation.identity] == nil {
                before[mutation.identity] = model.stateSnapshot
                beforeHeight[mutation.identity] = receiptHeight(for: model, last: previousLast == mutation.identity)
            }
            if model.applyStateChange(mutation.change) {
                outcomes.append(.changed)
                changed[mutation.identity] = model
            } else { outcomes.append(.unchanged) }
        }
        let last = lastOutgoingReceiptID
        let layoutChanged = previousLast != last || changed.contains { identity, model in
            beforeHeight[identity] != receiptHeight(for: model, last: last == identity)
        }
        if !changed.isEmpty {
            for section in listCollection.collectionSectionDatas {
                for row in section.rows ?? [] {
                    if let model = changed[row.diffId], row.dataModel === model { row.diffHash = model.diffHash }
                }
            }
            for case let cell as PTChatBaseCell in listCollection.contentCollectionView.visibleCells {
                guard let model = cell.outputModel, messageStore.uniqueStable(model.diffId) === model else { continue }
                cell.isLastOutgoingReceipt = last == model.diffId
                if let old = before[model.diffId], changed[model.diffId] != nil, old.sendStatus != model.messageStatus {
                    cell.checkCellSendStatus(cellModel: model)
                } else if changed[model.diffId] != nil || (previousLast != last && (previousLast == model.diffId || last == model.diffId)) {
                    cell.refreshReadStatus(cellModel: model)
                    diagnostics.receiptOnlyCellUpdates += 1
                }
            }
            if layoutChanged {
                let anchor = captureScrollAnchor()
                invalidateChatLayout()
                restoreScrollAnchor(anchor)
            }
            requestTimeoutReschedule()
        }
        diagnostics.stateTransactions += 1
        diagnosticHandler?(.stateTransaction(changed: changed.count, ignored: outcomes.filter { $0 != .changed }.count))
        return PTChatStateTransactionResult(outcomes: outcomes, changedIdentities: Set(changed.keys), layoutChanged: layoutChanged)
    }

    /// Queue immutable updates in event order, preserving each caller's completion range.
    @nonobjc public func scheduleStateTransaction(_ mutations: [PTChatStateMutation], scope: UUID,
        completion: ((PTChatStateTransactionResult) -> Void)? = nil) {
        guard scope == stateScope, !scopeAwaitingData else {
            completion?(PTChatStateTransactionResult(outcomes: Array(repeating: .staleScope, count: mutations.count),
                                                     changedIdentities: [], layoutChanged: false))
            return
        }
        pendingStateMutations.append(contentsOf: mutations)
        pendingStateCallbacks.append((mutations.count, completion))
        guard pendingStateTask == nil else { return }
        pendingStateTask = Task { @MainActor [weak self] in
            guard let self, !Task.isCancelled else { return }
            self.pendingStateTask = nil
            let batch = self.pendingStateMutations
            let callbacks = self.pendingStateCallbacks
            self.pendingStateMutations.removeAll(keepingCapacity: true)
            self.pendingStateCallbacks.removeAll(keepingCapacity: true)
            let result = self.applyStateTransaction(batch, scope: scope)
            var offset = 0
            for entry in callbacks {
                let end = offset + entry.count
                let outcomes = Array(result.outcomes[offset..<end])
                let ids = Set(zip(batch[offset..<end], outcomes).compactMap { pair in
                    pair.1 == .changed ? pair.0.identity : nil
                })
                entry.callback?(PTChatStateTransactionResult(outcomes: outcomes,
                    changedIdentities: ids, layoutChanged: result.layoutChanged))
                offset = end
            }
        }
    }

    private func receiptHeight(for model: PTChatListModel, last: Bool) -> CGFloat {
        configuration.readStatusHeight(for: model, isLastOutgoing: last,
            containerWidth: PTChatBaseCell.adaptiveContainerWidth(for: listCollection.contentCollectionView), traits: traitCollection)
    }

    private func invalidateChatLayout() {
        diagnostics.layoutInvalidations += 1
        listCollection.invalidateRuntimeLayout()
        diagnosticHandler?(.layoutInvalidated)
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
        ensureMessageIndex()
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
            let before = receiptHeight(for: model, last: last)
            guard model.applyReadReceipt(receipt, authoritative: authoritative) else {
                result.unchanged.insert(id); continue
            }
            result.changed.insert(id)
            changedModels.append(model)
            layoutChanged = layoutChanged || before != receiptHeight(for: model, last: last)
        }
        diagnostics.receiptBatches += 1
        let diagnostic = PTChatDiagnosticEvent.receiptBatch(changed: result.changed.count, missing: result.missing.count,
            ambiguous: result.ambiguous.count, ignored: result.unchanged.count + result.ineligible.count)
        defer { diagnosticHandler?(diagnostic) }
        guard !result.changed.isEmpty else { return result }
        let newLastID = lastOutgoingReceiptID
        layoutChanged = layoutChanged || lastID != newLastID
        let identities = Set(changedModels.map { ObjectIdentifier($0) })
        for section in listCollection.collectionSectionDatas {
            for row in section.rows ?? [] {
                if let model = row.dataModel as? PTChatListModel, identities.contains(ObjectIdentifier(model)) { row.diffHash = model.diffHash }
            }
        }
        for case let cell as PTChatBaseCell in listCollection.contentCollectionView.visibleCells {
            guard let model = cell.outputModel, messageStore.uniqueStable(model.diffId) === model else { continue }
            guard identities.contains(ObjectIdentifier(model)) ||
                    (lastID != newLastID && (lastID == model.diffId || newLastID == model.diffId)) else { continue }
            cell.isLastOutgoingReceipt = newLastID == model.diffId
            cell.refreshReadStatus(cellModel: model)
            diagnostics.receiptOnlyCellUpdates += 1
        }
        if layoutChanged {
            let anchor = captureScrollAnchor()
            invalidateChatLayout()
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
        invalidateChatLayout()
        restoreScrollAnchor(anchor)
        requestTimeoutReschedule()
    }

    ///刷新数据
    public func viewReloadData(loadFinish:PTCollectionCallback? = nil) {
        submitMessageSnapshot(preservingHistoryAnchor: false, loadFinish: loadFinish)
    }

    private func submitMessageSnapshot(preservingHistoryAnchor: Bool, loadFinish: PTCollectionCallback? = nil) {
        ensureMessageIndex()
        let submissionScope = stateScope
        requestTimeoutReschedule()
        let collection = listCollection.contentCollectionView
        let anchor = scrollPolicy == .preservePosition || scrollPolicy == .bottomIfNear ? captureScrollAnchor() : nil
        let distance = collection.contentSize.height - collection.bounds.height
            + collection.adjustedContentInset.bottom - collection.contentOffset.y
        let shouldScroll = !preservingHistoryAnchor && (scrollPolicy == .alwaysBottom || (scrollPolicy == .bottomIfNear && distance <= 80))
        let finish: PTCollectionCallback = { [weak self] view in
            if let self, self.stateScope == submissionScope {
                self.publishedPositions.removeAll(keepingCapacity: true)
                for (sectionIndex, section) in self.listCollection.collectionSectionDatas.enumerated() {
                    for (rowIndex, row) in (section.rows ?? []).enumerated() {
                        self.publishedPositions[row.diffId] = IndexPath(item: rowIndex, section: sectionIndex)
                    }
                }
                if self.configuration.readStatusVisibility == .lastOutgoingOnly {
                    self.refreshReadStatusConfiguration()
                }
                if shouldScroll && !collection.isDragging && !collection.isDecelerating { view.scrollToBottom(animated: false) }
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
                    diagnostics.duplicateIdentities += 1
                    diagnosticHandler?(.identityConflict)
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
                    let cellIdentifier = self.customCellIdentifier(for: value)
                    if let cellIdentifier {
                        return PTRows(ID: cellIdentifier, diffId: diffIdentifier, diffHash: value.diffHash, dataModel: value)
                    }
                    // Unknown typed custom messages deliberately downgrade to
                    // the built-in text renderer instead of disappearing.
                    guard value.customMessageType != nil else { return nil }
                    return PTRows(ID: PTChatTextCell.ID, diffId: diffIdentifier,
                                  diffHash: value.diffHash, dataModel: value)
                }
            }
            diagnostics.listSubmissions += 1
            diagnosticHandler?(.listSubmission(rows: rows.count))
            let section = PTSection(identifier: chatSectionIdentifier, rows: rows)
            sections.append(section)
            listCollection.showCollectionDetail(collectionData: sections,
                reconfigureUnchanged: !configuration.skipsUnchangedMessageReconfigure, finishTask: finish)
        } else {
            diagnostics.listSubmissions += 1
            diagnosticHandler?(.listSubmission(rows: 0))
            listCollection.clearAllData(finishTask: finish)
        }
    }
    
    fileprivate func resendMessage(cellModel:PTChatListModel,indexPath:IndexPath) {
        ensureMessageIndex()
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
        let scope = stateScope
        self.viewReloadData { [weak self] _ in
            guard let self, self.stateScope == scope, let path = self.currentIndexPath(for: currentModel) else { return }
            if !inPlace { self.listCollection.contentCollectionView.scrollToBottom() }
            self.resendMessageHandler?(currentModel, path)
        }
    }
    
    func listContentInset(bottomInset:CGFloat = 0,topInset:CGFloat = 0) {
        let collection = listCollection.contentCollectionView
        collection.contentInsetAdjustmentBehavior = .never
        // The refresh header owns its temporary inset; chat layout supplies only the base.
        if let header = collection.pt.header {
            header.updateBaseContentInsetTop(topInset)
        } else if collection.contentInset.top != topInset {
            collection.contentInset.top = topInset
        }
        if collection.contentInset.bottom != bottomInset {
            collection.contentInset.bottom = bottomInset
        }
    }
}
