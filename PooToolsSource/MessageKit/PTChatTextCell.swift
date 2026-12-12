//
//  PTChatTextCell.swift
//  LiXinCEO
//
//  Created by 邓杰豪 on 2024/3/31.
//

import UIKit
#if SWIFT_PACKAGE
import ptools
import PooToolsCustomerLabel
#endif
#if canImport(PToolsUIFoundation)
import PToolsUIFoundation
#endif
import SnapKit

public typealias PTAttLabelCallBack = (String) -> Void

@MainActor
public class PTChatTextCell: PTChatBaseCell {
    public static let ID = "PTChatTextCell"
    
    public var hashtagCallback: PTAttLabelCallBack?
    public var mentionCallback: PTAttLabelCallBack?
    public var chinaPhoneCallback: PTAttLabelCallBack?
    public var urlCallback: PTAttLabelCallBack?
    public var customCallback: PTAttLabelCallBack?

    public var cellModel: PTChatListModel! {
        didSet {
            guard let cellModel else { return }
            setBaseSubviews(cellModel: cellModel)
            dataContentSets(cellModel: cellModel)
        }
    }
    
    fileprivate var activeLabel: PTActiveLabel = {
        let view = PTActiveLabel()
        view.urlMaximumLength = 20
        return view
    }()
            
    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupView()
    }
    
    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupView()
    }

    private var lastContentContainerWidth: CGFloat = 0
    private var lastContentLayoutDirection: UIUserInterfaceLayoutDirection?
    private var lastLayoutRevision: UInt64?

    public override func prepareForReuse() {
        super.prepareForReuse()
        activeLabel.text = nil
        cellModel = nil
        lastContentContainerWidth = 0
        lastContentLayoutDirection = nil
        lastLayoutRevision = nil
        hashtagCallback = nil; mentionCallback = nil; chinaPhoneCallback = nil
        urlCallback = nil; customCallback = nil
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        guard let model = cellModel, contentView.bounds.width > 0 else { return }
        let width = PTChatBaseCell.adaptiveContainerWidth(for: contentView)
        guard abs(width - lastContentContainerWidth) > 0.5 || lastContentLayoutDirection != effectiveUserInterfaceLayoutDirection || lastLayoutRevision != chatConfiguration.layoutConfigurationRevision else { return }
        updateTextLayout(for: model)
    }

    private func updateTextLayout(for model: PTChatListModel) {
        let width = PTChatBaseCell.adaptiveContainerWidth(for: contentView)
        lastContentContainerWidth = width
        lastContentLayoutDirection = effectiveUserInterfaceLayoutDirection
        lastLayoutRevision = chatConfiguration.layoutConfigurationRevision
        let metrics = chatConfiguration.textMetrics(for: model.msgContent as? String ?? "",
            outgoing: model.isOutgoing(ownerId: chatConfiguration.imOwnerId), containerWidth: width)
        setupConstraints(for: model, contentHeight: metrics.height, contentWidth: metrics.width,
                         contentNumberOfLines: metrics.lineCount)
    }

    private func setupView() {
        dataContent.addSubview(activeLabel)
    }
    
    private func setupConstraints(for cellModel: PTChatListModel, contentHeight: CGFloat, contentWidth: CGFloat, contentNumberOfLines: Int) {
        let maxContentWidth = chatConfiguration.availableContentWidth(containerWidth: PTChatBaseCell.adaptiveContainerWidth(for: contentView))
        dataContent.snp.remakeConstraints { make in
            make.top.equalTo(senderNameLabel.snp.bottom)
            make.height.equalTo(contentHeight)
            if self.isMessageOnRight(cellModel) {
                make.right.equalTo(userIcon.snp.left).offset(-PTChatBaseCell.dataContentUserIconInset)
            } else {
                make.left.equalTo(userIcon.snp.right).offset(PTChatBaseCell.dataContentUserIconInset)
            }
            if contentNumberOfLines <= 1 && contentWidth <= maxContentWidth {
                make.width.equalTo(contentWidth)
            } else {
                make.width.equalTo(maxContentWidth)
            }
        }

        activeLabel.snp.remakeConstraints { make in
            make.edges.equalTo(dataContent).inset(UIEdgeInsets(
                top: 0,
                left: cellModel.isOutgoing(ownerId: self.chatConfiguration.imOwnerId) ? self.chatConfiguration.textOwnerContentEdges.left : self.chatConfiguration.textOtherContentEdges.left,
                bottom: 0,
                right: cellModel.isOutgoing(ownerId: self.chatConfiguration.imOwnerId) ? self.chatConfiguration.textOwnerContentEdges.right : self.chatConfiguration.textOtherContentEdges.right
            ))
        }
    }

    private func configureActiveLabel(_ label: PTActiveLabel, with cellModel: PTChatListModel, msgContent: String, font: UIFont, titleColor: UIColor) {
        label.customize { label in
            label.textAlignment = .left
            label.text = msgContent
            label.numberOfLines = 0
            label.lineSpacing = self.chatConfiguration.textLineSpace
            label.font = font
            label.textColor = titleColor
            label.hashtagColor = self.chatConfiguration.hashtagColor
            label.hashtagSelectedColor = self.chatConfiguration.hashtagSelectedColor
            label.mentionColor = self.chatConfiguration.mentionColor
            label.mentionSelectedColor = self.chatConfiguration.mentionSelectedColor
            label.URLColor = self.chatConfiguration.urlColor
            label.URLSelectedColor = self.chatConfiguration.urlSelectedColor
            label.chinaCellPhoneColor = self.chatConfiguration.chinaCellPhoneColor
            label.chinaCellPhoneSelectedColor = self.chatConfiguration.chinaCellPhoneSelectedColor

            label.handleMentionTap { [weak self] text in
                self?.mentionCallback?(text)
            }
            label.handleHashtagTap { [weak self] text in
                self?.hashtagCallback?(text)
            }
            label.handleURLTap { [weak self] url in
                self?.urlCallback?(url.absoluteString)
            }
            label.handleChinaCellPhoneTap { [weak self] phone in
                self?.chinaPhoneCallback?(phone)
            }
        }
    }

    private func handleCustomTags(for label: PTActiveLabel, with cellModel: PTChatListModel) {
        let customEntries = self.chatConfiguration.customerTagModels.compactMap { tagModel -> (PTMessageTextCustomAttTagModel, PTActiveType)? in
            guard !tagModel.tag.isEmpty else { return nil }
            return (tagModel, .custom(pattern: tagModel.tag))
        }
        label.enabledTypes = [.mention, .hashtag, .url, .chinaCellPhone, .snsId] + customEntries.map(\.1)
        label.customColor = [:]
        label.customSelectedColor = [:]
        for (tagModel, type) in customEntries {
            label.customColor[type] = tagModel.tagColor
            label.customSelectedColor[type] = tagModel.tagSelectedColor
            label.handleCustomTap(for: type) { [weak self] text in
                self?.customCallback?(text)
            }
        }
    }

    func dataContentSets(cellModel: PTChatListModel) {
        let msgContent = cellModel.msgContent as? String ?? ""
        
        let isOwner = cellModel.isOutgoing(ownerId: self.chatConfiguration.imOwnerId)
        let dataContentFont = isOwner ? self.chatConfiguration.textMeMessageFont : self.chatConfiguration.textOtherMessageFont
        let titleColor = isOwner ? self.chatConfiguration.textMeMessageColor : self.chatConfiguration.textOtherMessageColor
        dataContentStatusView.setBackgroundImage(isOwner ? self.chatConfiguration.chatMeBubbleImage.resizeImage() : self.chatConfiguration.chatOtherBubbleImage.resizeImage(), for: .normal)
        dataContentStatusView.setBackgroundImage(isOwner ? self.chatConfiguration.chatMeHighlightedBubbleImage.resizeImage() : self.chatConfiguration.chatOtherHighlightedBubbleImage.resizeImage(), for: .highlighted)
//        dataContentStatusView.contentEdgeInsets = isOwner ? self.chatConfiguration.textOwnerContentEdges : self.chatConfiguration.textOtherContentEdges

        updateTextLayout(for: cellModel)

        configureActiveLabel(activeLabel, with: cellModel, msgContent: msgContent, font: dataContentFont, titleColor: titleColor)
        handleCustomTags(for: activeLabel, with: cellModel)
        
        resetSubviewsFrame(cellModel: cellModel)
    }
}
