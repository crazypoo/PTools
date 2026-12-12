//
//  PTChatBaseCell.swift
//  LiXinCEO
//
//  Created by 邓杰豪 on 2024/4/1.
//

import UIKit
import SnapKit
#if SWIFT_PACKAGE
import ptools
#endif

public typealias PTChatBaseCellHandler = (_ dataModel: PTChatListModel) -> Void

@objcMembers
@MainActor
open class PTChatBaseCell: PTBaseNormalCell {
    
    // Constants
    public static var timeTopSpace: CGFloat { PTChatConfig.share.timeTopSpace }
    public static let waitImageSize: CGFloat = 20
    public static let waitImageRightInset: CGFloat = 10
    public static let dataContentWaitImageInset: CGFloat = 5
    public static let dataContentUserIconInset: CGFloat = 5.5

    // English: Return the width available to message content in the consuming view's visible pane.
    // Español: Devuelve el ancho disponible para el contenido del mensaje en el panel visible de la vista consumidora.
    // 中文：返回消息内容在实际宿主可视面板中的可用宽度。
    public class func adaptiveContainerWidth(for view: UIView) -> CGFloat {
        let region = PTAdaptiveVisibleRegionResolver.region(for: view)
        return region.visibleRect.width > 0 ? region.visibleRect.width : (view.bounds.width > 0 ? view.bounds.width : 320)
    }
    
    // Handlers
    public var sendExp: PTChatBaseCellHandler?
    public var sendMessageError: PTChatBaseCellHandler?
    
    private var expirationTask: Task<Void, Never>?
    private var lastAdaptiveLayoutSignature: String?
    internal var isLastOutgoingReceipt = true
    internal var listManagesSendTimeout = false {
        didSet {
            if listManagesSendTimeout {
                expirationTask?.cancel()
                expirationTask = nil
            }
        }
    }
    
    /// Injected by PTChatView before binding; standalone cells keep the legacy singleton.
    public var chatConfiguration: PTChatConfig = .share
    private var boundAvatar: String?
    private var receiptLayoutSignature: String?
    // Data model
    public var outputModel: PTChatListModel!
    public private(set) var resourceState: PTChatResourceState = .idle
    @nonobjc internal var resourceStateHandler: ((PTChatResourceState) -> Void)?
    open func updateResourceState(_ state: PTChatResourceState) {
        guard resourceState != state else { return }
        resourceState = state
        switch state {
        case .loading: dataContent.accessibilityHint = chatConfiguration.resourceLoadingAccessibilityText
        case .failed: dataContent.accessibilityHint = chatConfiguration.resourceFailedAccessibilityText
        default: dataContent.accessibilityHint = nil
        }
        resourceStateHandler?(state)
    }
    /// Explicit host-driven resource retry; never changes the message send status.
    @discardableResult open func retryResourceLoad() -> Bool { false }

    private var messageGestures: [UIGestureRecognizer] = []
    internal func replaceMessageGestures(_ gestures: [UIGestureRecognizer]) {
        for gesture in messageGestures { dataContent.removeGestureRecognizer(gesture) }
        messageGestures = gestures
        dataContent.addGestureRecognizers(gestures)
    }
    private weak var lifecycleModel: PTChatListModel?

    /// Hooks for custom cells. Do not load content in layout-only or receipt-only hooks.
    open func didBindMessage(_ model: PTChatListModel) {}
    open func didUpdateMessage(_ model: PTChatListModel) {}
    open func didUnbindMessage(_ model: PTChatListModel) {}
    @nonobjc open func didChangeMessageLayout(_ context: PTChatLayoutContext) {}
    open func didEndMessageDisplay() {}
    open func willDisplayMessage() {}

    public func isMessageOnRight(_ model: PTChatListModel) -> Bool {
        let outgoing = model.isOutgoing(ownerId: chatConfiguration.imOwnerId)
        return chatConfiguration.mirrorsMessageDirectionInRTL && effectiveUserInterfaceLayoutDirection == .rightToLeft
            ? !outgoing : outgoing
    }

    private func bindLifecycle(_ model: PTChatListModel) {
        if lifecycleModel === model { return }
        if let previous = lifecycleModel {
            didUnbindMessage(previous)
            dataContent.pt_unbindEditMenu()
        }
        lifecycleModel = model
        didBindMessage(model)
    }
    
    // UI Components
    open lazy var userIcon: UIButton = {
        createButton(cornerRadius: self.chatConfiguration.messageUserIconSize / 2, clipsToBounds: true)
    }()
    
    open lazy var messageTimeLabel: UILabel = {
        createLabel(font: self.chatConfiguration.chatTimeFont,
                    textColor: self.chatConfiguration.chatTimeColor,
                    backgroundColor: self.chatConfiguration.chatTimeBackgroundColor,
                    isHidden: !self.chatConfiguration.showTimeLabel)
    }()
    
    open lazy var senderNameLabel: UILabel = {
        createLabel(font: self.chatConfiguration.senderNameFont,
                    textColor: self.chatConfiguration.senderNameColor,
                    isHidden: !self.chatConfiguration.showSenderName)
    }()
    
    open lazy var waitImageView: UIButton = {
        createButton(image: self.chatConfiguration.chatWaitImage, userInteractionEnabled: false, isHidden: true)
    }()

    open lazy var readStatusLabel: UIButton = {
        let button = createButton(titleFont: self.chatConfiguration.readStatusFont,
                                  normalTitleColor: self.chatConfiguration.readStatusColor,
                                  selectedTitleColor: self.chatConfiguration.readStatusColor,
                                  normalTitle: self.chatConfiguration.unreadStatusName,
                                  selectedTitle: self.chatConfiguration.readStatusName)
        button.isHidden = !self.chatConfiguration.showReadStatus
        return button
    }()
    
    open lazy var dataContent: UIView = {
        let view = UIView()
        view.isUserInteractionEnabled = true
        return view
    }()
    
    open lazy var dataContentStatusView: UIButton = {
        createButton(userInteractionEnabled: false)
    }()
    
    // Initializers
    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupSubviews()
    }
    
    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupSubviews()
    }
    
    deinit {
        expirationTask?.cancel()
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        guard let model = outputModel, !contentView.bounds.isEmpty else { return }
        let region = PTAdaptiveVisibleRegionResolver.region(for: contentView)
        let signature = "\(region.signature)|\(contentView.bounds.integral)|\(effectiveUserInterfaceLayoutDirection.rawValue)|\(traitCollection.preferredContentSizeCategory.rawValue)|\(chatConfiguration.layoutConfigurationRevision)"
        guard signature != lastAdaptiveLayoutSignature else { return }
        lastAdaptiveLayoutSignature = signature
        setupTimeLabelConstraints()
        setupUserIconConstraints(cellModel: model)
        setupSenderNameConstraints(cellModel: model)
        setupReadStatusLabelConstraints(cellModel: model)
        setupWaitImageViewConstraints(cellModel: model)
        didChangeMessageLayout(PTChatLayoutContext(containerWidth: Self.adaptiveContainerWidth(for: contentView),
            visibleRect: adaptiveVisibleRect(), layoutDirection: effectiveUserInterfaceLayoutDirection,
            contentSizeCategory: traitCollection.preferredContentSizeCategory,
            configurationRevision: chatConfiguration.layoutConfigurationRevision))
    }

    open override func prepareForReuse() {
        super.prepareForReuse()
        if let model = lifecycleModel { didUnbindMessage(model) }
        lifecycleModel = nil
        replaceMessageGestures([])
        dataContent.pt_unbindEditMenu()
        resourceStateHandler = nil
        updateResourceState(.idle)
        expirationTask?.cancel()
        expirationTask = nil
        waitImageView.removeTargerAndAction()
        waitImageView.layer.removeAllAnimations()
        waitImageView.isHidden = true
        waitImageView.isUserInteractionEnabled = false
        outputModel = nil
        userIcon.cancelImageLoad()
        userIcon.setImage(nil, for: .normal)
        boundAvatar = nil
        receiptLayoutSignature = nil
        readStatusLabel.isHidden = true
        readStatusLabel.isSelected = false
        readStatusLabel.setTitle(nil, for: .normal)
        readStatusLabel.setTitle(nil, for: .selected)
        readStatusLabel.setImage(nil, for: .normal)
        readStatusLabel.setImage(nil, for: .selected)
        readStatusLabel.accessibilityLabel = nil
        isLastOutgoingReceipt = true
        listManagesSendTimeout = false
        dataContentStatusView.isHighlighted = false
        sendExp = nil
        sendMessageError = nil
    }
    
    // MARK: - UI Setup Methods
    
    private func setupSubviews() {
        contentView.addSubviews([messageTimeLabel, userIcon, senderNameLabel, waitImageView, dataContent, readStatusLabel])
        setStatusView()
    }
    
    private func setStatusView() {
        dataContent.addSubview(dataContentStatusView)
        dataContentStatusView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }
    
    open func setBaseSubviews(cellModel: PTChatListModel) {
        outputModel = cellModel
        bindLifecycle(cellModel)
        setupUIWithModel(cellModel: cellModel)
    }
    
    open func resetSubviewsFrame(cellModel: PTChatListModel) {
        outputModel = cellModel
        bindLifecycle(cellModel)
        setupUIWithModel(cellModel: cellModel)
        waitImageView.removeTargerAndAction()
        waitImageView.addActionHandlers { [weak self] sender in
            self?.sendMessageError?(cellModel)
        }
        checkCellSendStatus(cellModel: cellModel)
        didUpdateMessage(cellModel)
    }
    
    // MARK: - Common UI Setup Method
    
    private func setupUIWithModel(cellModel: PTChatListModel) {
        // Configure UI elements based on the data model
        lastAdaptiveLayoutSignature = nil
        messageTimeLabel.isHidden = !self.chatConfiguration.showTimeLabel
        messageTimeLabel.font = self.chatConfiguration.chatTimeFont
        senderNameLabel.isHidden = !self.chatConfiguration.showSenderName
        senderNameLabel.font = self.chatConfiguration.senderNameFont
        userIcon.layer.cornerRadius = chatConfiguration.messageUserIconSize / 2
        messageTimeLabel.textColor = chatConfiguration.chatTimeColor
        messageTimeLabel.backgroundColor = chatConfiguration.chatTimeBackgroundColor
        if boundAvatar != cellModel.senderCover {
            userIcon.cancelImageLoad()
            boundAvatar = cellModel.senderCover
            userIcon.loadImage(contentData: cellModel.senderCover)
        }
        messageTimeLabel.text = cellModel.messageTimeStamp.conversationTimeSet(yesterdayString: self.chatConfiguration.yesterDayName)
        
        setupTimeLabelConstraints()
        setupUserIconConstraints(cellModel: cellModel)
        setupSenderNameConstraints(cellModel: cellModel)
        setupReadStatusLabelConstraints(cellModel: cellModel)
        setupWaitImageViewConstraints(cellModel: cellModel)
    }
    
    // MARK: - Layout Setup Methods

    private func setupTimeLabelConstraints() {
        let timeLabelHeight = self.chatConfiguration.showTimeLabel ? (self.chatConfiguration.chatTimeFont.pointSize + 15) : 0
        messageTimeLabel.snp.remakeConstraints { make in
            make.centerX.equalToSuperview()
            let width = self.messageTimeLabel.sizeFor(height: max(1, timeLabelHeight)).width + self.chatConfiguration.chatTimeContentFixel * 2
            make.width.equalTo(min(width, self.chatConfiguration.receiptMaximumWidth(containerWidth: Self.adaptiveContainerWidth(for: self.contentView))))
            make.top.equalToSuperview().inset(self.chatConfiguration.timeTopSpace)
            make.height.equalTo(timeLabelHeight)
        }
        messageTimeLabel.viewCorner(radius: timeLabelHeight / 2)
    }
    
    private func setupUserIconConstraints(cellModel: PTChatListModel) {
        let visibleRect = adaptiveVisibleRect()
        let leadingInset = visibleRect.minX + self.chatConfiguration.userIconFixelSpace
        let trailingInset = max(0, contentView.bounds.width - visibleRect.maxX) + self.chatConfiguration.userIconFixelSpace
        userIcon.snp.remakeConstraints { make in
            make.size.equalTo(self.chatConfiguration.messageUserIconSize)
            make.top.equalTo(messageTimeLabel.snp.bottom).offset(self.chatConfiguration.userIconTopSpacing)
            if self.isMessageOnRight(cellModel) {
                make.right.equalToSuperview().inset(trailingInset)
            } else {
                make.left.equalToSuperview().offset(leadingInset)
            }
        }
    }
    
    private func setupSenderNameConstraints(cellModel: PTChatListModel) {
        senderNameLabel.textAlignment = isMessageOnRight(cellModel) ? .right : .left
        senderNameLabel.text = cellModel.senderName
        senderNameLabel.lineBreakMode = .byTruncatingTail
        senderNameLabel.textColor = cellModel.isOutgoing(ownerId: self.chatConfiguration.imOwnerId) ? self.chatConfiguration.senderNameColor : self.chatConfiguration.receiverNameColor
        senderNameLabel.backgroundColor = cellModel.isOutgoing(ownerId: self.chatConfiguration.imOwnerId) ? self.chatConfiguration.senderNameBackgroundColor : self.chatConfiguration.receiverNameBackgroundColor
        senderNameLabel.snp.remakeConstraints { make in
            make.top.equalTo(userIcon)
            make.rightOrLeftEqualToSuperView(belongToMe: self.isMessageOnRight(cellModel),equalView: userIcon, inset: PTChatBaseCell.dataContentUserIconInset)
            make.width.lessThanOrEqualTo(self.chatConfiguration.availableContentWidth(containerWidth: Self.adaptiveContainerWidth(for: self.contentView)))
            make.height.equalTo(self.chatConfiguration.showSenderName ? (self.chatConfiguration.senderNameFont.pointSize + 10) : 0)
        }
    }
    
    /// Refresh only the receipt chrome, without binding content or restarting media.
    open func refreshReadStatus(cellModel: PTChatListModel) {
        guard outputModel === cellModel else { return }
        setupReadStatusLabelConstraints(cellModel: cellModel)
    }

    private func setupReadStatusLabelConstraints(cellModel: PTChatListModel) {
        let width = Self.adaptiveContainerWidth(for: contentView)
        let presentation = self.chatConfiguration.receiptPresentation(for: cellModel,
            isLastOutgoing: isLastOutgoingReceipt, containerWidth: width, traits: traitCollection)
        let wraps = chatConfiguration.readStatusWrapsText || chatConfiguration.readStatusScalesWithDynamicType
        readStatusLabel.isHidden = presentation.isHidden
        readStatusLabel.isUserInteractionEnabled = chatConfiguration.readStatusVisibility == .legacyAll && !presentation.isHidden
        readStatusLabel.isAccessibilityElement = !presentation.isHidden
        readStatusLabel.accessibilityLabel = presentation.accessibilityText
        readStatusLabel.accessibilityTraits = .staticText
        readStatusLabel.titleLabel?.font = presentation.font
        readStatusLabel.titleLabel?.numberOfLines = wraps ? 0 : 1
        readStatusLabel.titleLabel?.adjustsFontSizeToFitWidth = !wraps
        readStatusLabel.titleLabel?.minimumScaleFactor = chatConfiguration.readStatusScalesWithDynamicType ? 0.9 : 0.7
        readStatusLabel.titleLabel?.lineBreakMode = wraps ? .byCharWrapping : .byTruncatingTail
        readStatusLabel.titleLabel?.adjustsFontForContentSizeCategory = false
        readStatusLabel.contentHorizontalAlignment = isMessageOnRight(cellModel) ? .right : .left
        readStatusLabel.tintColor = presentation.color
        for state: UIControl.State in [.normal, .selected] {
            readStatusLabel.setTitle(presentation.text, for: state)
            readStatusLabel.setTitleColor(presentation.color, for: state)
            readStatusLabel.setImage(presentation.image?.withRenderingMode(.alwaysTemplate), for: state)
        }
        if chatConfiguration.readStatusVisibility == .legacyAll,
           chatConfiguration.readStatusDisplayMode == .text,
           chatConfiguration.readStatusTextProvider == nil,
           chatConfiguration.readStatusPresentationProvider == nil,
           !chatConfiguration.showReadTime, !chatConfiguration.showReadCount, !chatConfiguration.readStatusUseSemanticColors {
            readStatusLabel.setTitle(chatConfiguration.unreadStatusName, for: .normal)
            readStatusLabel.setTitle(chatConfiguration.readStatusName, for: .selected)
            readStatusLabel.setTitleColor(chatConfiguration.readStatusUnreadColor ?? chatConfiguration.readStatusColor, for: .normal)
            readStatusLabel.setTitleColor(chatConfiguration.readStatusReadColor ?? chatConfiguration.readStatusColor, for: .selected)
        }
        let visibleRect = adaptiveVisibleRect()
        let leadingInset = visibleRect.minX + PTChatBaseCell.dataContentUserIconInset
        let trailingInset = max(0, contentView.bounds.width - visibleRect.maxX) + PTChatBaseCell.dataContentUserIconInset
        readStatusLabel.isSelected = cellModel.isRead
        let outgoing = isMessageOnRight(cellModel)
        readStatusLabel.titleLabel?.textAlignment = outgoing ? .right : .left
        let signature = "\(visibleRect.integral)|\(outgoing)|\(presentation.height)|\(presentation.spacing)|\(wraps)"
        guard receiptLayoutSignature != signature else { return }
        receiptLayoutSignature = signature
        readStatusLabel.snp.remakeConstraints { make in
            make.top.equalTo(dataContent.snp.bottom).offset(presentation.spacing)
            let maxWidth = self.chatConfiguration.receiptMaximumWidth(containerWidth: width)
            if wraps { make.width.equalTo(maxWidth) }
            else { make.width.lessThanOrEqualTo(maxWidth) }
            if self.isMessageOnRight(cellModel) {
                make.right.equalToSuperview().inset(trailingInset)
            } else {
                make.left.equalToSuperview().offset(leadingInset)
            }
            make.height.equalTo(presentation.height)
        }
    }

    // English: Resolve the cell-local visible pane and keep normal devices unchanged.
    // Español: Resuelve el panel visible local de la celda y mantiene sin cambios los dispositivos normales.
    // 中文：解析 Cell 的局部可视面板，普通设备仍保持原有布局。
    private func adaptiveVisibleRect() -> CGRect {
        guard !contentView.bounds.isEmpty else { return contentView.bounds }
        let region = PTAdaptiveVisibleRegionResolver.region(for: contentView)
        let visible = region.visibleRect.intersection(contentView.bounds)
        return visible.isEmpty ? contentView.bounds : visible
    }
    
    private func setupWaitImageViewConstraints(cellModel: PTChatListModel) {
        waitImageView.snp.remakeConstraints { make in
            make.size.equalTo(PTChatBaseCell.waitImageSize)
            make.rightOrLeftEqualToDataContent(belongToMe: self.isMessageOnRight(cellModel),equalView: dataContent, inset: PTChatBaseCell.dataContentWaitImageInset)
            make.bottom.equalTo(dataContent)
        }
    }
    
    // MARK: - Status Check and Animation Methods

    open func checkCellSendStatus(cellModel: PTChatListModel) {
        refreshReadStatus(cellModel: cellModel)
        switch cellModel.messageStatus {
        case .Sending:
            waitImageView.isAccessibilityElement = true
            waitImageView.accessibilityTraits = .staticText
            waitImageView.accessibilityLabel = chatConfiguration.sendingAccessibilityText
            waitImageView.setImage(self.chatConfiguration.chatWaitImage, for: .normal)
            startWaitAnimation()
            if !listManagesSendTimeout { startCountDown(from: cellModel.messageTimeStamp.timeToDate()) }
        case .Arrived:
            stopWaitAnimation()
            waitImageView.isHidden = true
            waitImageView.isUserInteractionEnabled = false
            waitImageView.isAccessibilityElement = false
        case .Error:
            stopWaitAnimation()
            waitImageView.isHidden = false
            waitImageView.isUserInteractionEnabled = true
            waitImageView.isAccessibilityElement = true
            waitImageView.accessibilityTraits = .button
            waitImageView.accessibilityLabel = chatConfiguration.sendFailedAccessibilityText
            waitImageView.setImage(self.chatConfiguration.chatWaitErrorImage, for: .normal)
        }
    }
    
    open func startWaitAnimation() {
        waitImageView.isHidden = false
        waitImageView.isUserInteractionEnabled = false
        waitImageView.layer.removeAnimation(forKey: "rotationAnimation")
        if !UIAccessibility.isReduceMotionEnabled {
            waitImageView.layer.add(rotationAnimation(), forKey: "rotationAnimation")
        }
    }
    
    open func stopWaitAnimation() {
        waitImageView.layer.removeAllAnimations()
        waitImageView.isHidden = true
        expirationTask?.cancel()
        expirationTask = nil
    }
    
    private func rotationAnimation() -> CABasicAnimation {
        let rotationAnimation = CABasicAnimation(keyPath: "transform.rotation")
        rotationAnimation.toValue = 2 * Double.pi
        rotationAnimation.duration = 1.5
        rotationAnimation.isRemovedOnCompletion = false
        rotationAnimation.repeatCount = .infinity
        return rotationAnimation
    }
    
    // English: Use one cancellable task for message expiration instead of a repeating run-loop timer.
    // Español: Usa una tarea cancelable para la caducidad del mensaje en lugar de un temporizador repetitivo del run loop.
    // 中文：使用一个可取消任务处理消息过期，避免重复 RunLoop 定时器。
    
    private func startCountDown(from date: Date) {
        expirationTask?.cancel()
        expirationTask = nil
        updateCountDown(to: date)
        guard date.addingTimeInterval(TimeInterval(chatConfiguration.messageExpTime)) > Date() else { return }

        let expirationDate = date.addingTimeInterval(TimeInterval(self.chatConfiguration.messageExpTime))
        let attempt = outputModel?.sendAttempt
        expirationTask = PTMainActorBridge.after(max(0, expirationDate.timeIntervalSinceNow)) { [weak self] in
            guard let self, self.outputModel?.sendAttempt == attempt else { return }
            self.updateCountDown(to: date)
        }
    }

    private func updateCountDown(to date: Date) {
        if date.addingTimeInterval(TimeInterval(chatConfiguration.messageExpTime)) <= Date() {
            expirationTask = nil
            if let outputModel, outputModel.messageStatus == .Sending,
               outputModel.messageTimeStamp.timeToDate() == date {
                sendExp?(outputModel)
            }
        }
    }
    
    // MARK: - Helper Methods

    private func createButton(cornerRadius: CGFloat = 0,
                              clipsToBounds: Bool = false,
                              image: UIImage? = nil,
                              titleFont: UIFont? = nil,
                              normalTitleColor: UIColor? = nil,
                              selectedTitleColor: UIColor? = nil,
                              normalTitle: String? = nil,
                              selectedTitle: String? = nil,
                              userInteractionEnabled: Bool = true,
                              isHidden: Bool = false) -> UIButton {
        let button = UIButton(type: .custom)
        button.clipsToBounds = clipsToBounds
        button.layer.cornerRadius = cornerRadius
        button.setImage(image, for: .normal)
        button.titleLabel?.font = titleFont
        button.setTitleColor(normalTitleColor, for: .normal)
        button.setTitleColor(selectedTitleColor, for: .selected)
        button.setTitle(normalTitle, for: .normal)
        button.setTitle(selectedTitle, for: .selected)
        button.isUserInteractionEnabled = userInteractionEnabled
        button.isHidden = isHidden
        return button
    }

    private func createLabel(font: UIFont, textColor: UIColor, backgroundColor: UIColor? = nil, isHidden: Bool = false) -> UILabel {
        let label = UILabel()
        label.font = font
        label.textColor = textColor
        label.backgroundColor = backgroundColor
        label.isHidden = isHidden
        label.numberOfLines = 0
        label.textAlignment = .center
        return label
    }
}

// English: MainActor isolation makes the shared chat-cell base safe to capture in UI tasks.
// Español: La aislación MainActor hace segura la captura de la base común de celdas de chat en tareas de UI.
// 中文：共享聊天 Cell 基类由 MainActor 隔离，因此可以安全地被界面任务捕获。
@MainActor
extension PTChatBaseCell: Sendable {}

// MARK: - Convenience Methods for Layout Constraints
extension ConstraintMaker {
    @MainActor func rightOrLeftEqualToSuperView(belongToMe: Bool,equalView:UIView? = nil, inset: CGFloat) {
        if belongToMe {
            if let equalView = equalView {
                self.right.equalTo(equalView.snp.left).offset(-inset)
            } else {
                self.right.equalToSuperview().inset(inset)
            }
        } else {
            if let equalView = equalView {
                self.left.equalTo(equalView.snp.right).offset(inset)
            } else {
                self.left.equalToSuperview().inset(inset)
            }
        }
    }

    @MainActor func rightOrLeftEqualToDataContent(belongToMe: Bool,equalView:UIView, inset: CGFloat) {
        if belongToMe {
            self.right.equalTo(equalView.snp.left).offset(-inset)
        } else {
            self.left.equalTo(equalView.snp.right).offset(inset)
        }
    }
}
