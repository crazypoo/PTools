//
//  PTTestChatViewController.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 2024/4/3.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit
import MapKit
import PooTools

@MainActor
private final class PTChatDemoCardCell: PTChatBaseCell {
    static let demoReuseID = "PTChatDemoCardCell"
    private let demoTitleLabel = UILabel()
    override init(frame: CGRect) {
        super.init(frame: frame)
        demoTitleLabel.numberOfLines = 2
        demoTitleLabel.font = .systemFont(ofSize: 15, weight: .medium)
        dataContent.addSubview(demoTitleLabel)
        demoTitleLabel.snp.makeConstraints { make in make.edges.equalToSuperview().inset(12) }
    }
    required init?(coder: NSCoder) { fatalError("Programmatic demo cell") }

    func bind(_ model: PTChatListModel) {
        setBaseSubviews(cellModel: model)
        demoTitleLabel.text = model.msgContent as? String
        demoTitleLabel.textColor = .label
        dataContentStatusView.backgroundColor = .secondarySystemBackground
        dataContentStatusView.layer.cornerRadius = 12
        dataContent.snp.remakeConstraints { make in
            make.top.equalTo(senderNameLabel.snp.bottom)
            make.height.equalTo(82)
            make.width.equalTo(min(210, chatConfiguration.availableContentWidth(
                containerWidth: PTChatBaseCell.adaptiveContainerWidth(for: contentView))))
            if model.isOutgoing(ownerId: chatConfiguration.imOwnerId) {
                make.right.equalTo(userIcon.snp.left).offset(-PTChatBaseCell.dataContentUserIconInset)
            } else {
                make.left.equalTo(userIcon.snp.right).offset(PTChatBaseCell.dataContentUserIconInset)
            }
        }
        resetSubviewsFrame(cellModel: model)
    }
}

class PTTestChatViewController: PTBaseViewController {
        
    override func prefersLargeTitle() -> Bool {
        return true
    }
    
    fileprivate var pageNumber:Int = 0
    fileprivate var olderChatTimeSteam:String = ""

    lazy var chatContent:PTChatView = {
        let config = PTChatConfig()
        config.imOwnerId = "46709394"
        config.span = MKCoordinateSpan(latitudeDelta: 0.1, longitudeDelta: 0.1)
        config.managesSendTimeouts = true
        config.skipsUnchangedMessageReconfigure = true
        let view = PTChatView(configuration: config)
        view.chatRegisterClass(classs: [PTChatDemoCardCell.demoReuseID: PTChatDemoCardCell.self])
        view.customerCellContentHeightHandler = { _, _ in 82 }
        view.customerCellHandler = { _, section, path, base in
            guard let card = base as? PTChatDemoCardCell,
                  let model = section.rows?[path.item].dataModel as? PTChatListModel else { return nil }
            card.bind(model)
            return card
        }
        view.listBottomOffset = CGFloat.kTabbarSaveAreaHeight
        view.headerLoadReadyHandler = { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.chatContent.prependMessages(self.testModel()) { _ in
                    self.chatContent.listCollection.endRefresh()
                }
            }
        }
        view.resendMessageHandler = { cellModel,indexPath in
            PTNSLogConsole("\(cellModel)\(indexPath)")
        }
//        view.listTapHandler = {
//            PTNSLogConsole("123123123123")
//        }
        view.cellMenuItemsHandler = { id in
            return ["Mark read", "Duplicate receipt", "Stale unread", "Cycle style"]
        }
        view.cellMenuItemsTapCallBack = { [weak self] _, model, _, index in
            guard let self else { return }
            switch index {
            case 0, 1: self.chatContent.updateReadStatus(messageId: model.msgId, status: .read)
            case 2: self.chatContent.updateReadStatus(messageId: model.msgId, status: .unread)
            default: self.cycleReceiptMode()
            }
        }
        view.attCellUrlTapCallBack = { text,indexPath,cellModel in
            PTNSLogConsole("\(text)")
        }
        view.attCellHashtagTapCallBack = { text,indexPath,cellModel in
            PTNSLogConsole("\(text)")
        }
        view.attCellMentionTapCallBack = { text,indexPath,cellModel in
            PTNSLogConsole("\(text)")
        }
        view.attCellChinaPhoneTapCallBack = { text,indexPath,cellModel in
            PTNSLogConsole("\(text)")
        }
        view.attCellCustomTapCallBack = { text,indexPath,cellModel in
            PTNSLogConsole("\(text)")
        }
        view.tapMessageHandler = { [weak self] cellModel,indexPath in
            guard let self else { return }
            PTNSLogConsole("\(cellModel)\(indexPath)")
            switch cellModel.messageType {
            case .Media:
                let mediaModel = PTMediaBrowserModel()
                mediaModel.imageURL = cellModel.msgContent
                
                let mediaBroswer = PTMediaBrowserConfig.share
                mediaBroswer.actionType = .Save
                mediaBroswer.dynamicBackground = true
                
                let vc = PTMediaBrowserController(mediaData:[mediaModel])
                vc.viewSaveImageBlock = { finish in
                    if finish {
                        PTAlertTipsViewController.tipsAlertShow(title:"",subtitle: "ok",icon: .Done)
                    } else {
                        PTAlertTipsViewController.tipsAlertShow(title:"",subtitle: "error",icon: .Error)
                    }
                }
                vc.viewDismissBlock = { [weak self] in
                    Task { @MainActor [weak self] in
                        self?.changeStatusBar(type: .Dark)
                    }
                }
                vc.modalPresentationStyle = .fullScreen
                self.navigationController?.present(vc, animated: true)
            default:
                break
            }
        }
        view.userIconTapHandler = { cellModel,indexPath in
            PTNSLogConsole("\(cellModel)\(indexPath)")
        }
        return view
    }()
    
    func testModel() ->[PTChatListModel] {
        let systemModel = PTChatListModel()
        systemModel.messageTimeStamp = 1711986851
        systemModel.messageType = .SystemMessage
        systemModel.msgContent = "1231231231231231312312"
        
        let meSendTextModel = PTChatListModel()
        meSendTextModel.messageTimeStamp = 1710947453
        meSendTextModel.messageType = .Text
        meSendTextModel.creatorId = "46709394"
        meSendTextModel.msgContent = "1231231231231231312312"
        meSendTextModel.senderCover = "https://tinhtinhimg.zxkjcn.cn/171143117700603E0FFC28AFB45B1BD21E0BA664E7C4C_image_0.png"
        meSendTextModel.senderName = "自己"
        meSendTextModel.messageStatus = .Error
        
        let othetSendTextModel = PTChatListModel()
        othetSendTextModel.messageTimeStamp = 1710947454
        othetSendTextModel.messageType = .Text
        othetSendTextModel.creatorId = "9999999999999"
        othetSendTextModel.msgContent = "1231231231231231312312"
        othetSendTextModel.senderCover = "https://tinhtinhimg.zxkjcn.cn/171143117700603E0FFC28AFB45B1BD21E0BA664E7C4C_image_0.png"
        othetSendTextModel.senderName = "Test"
        othetSendTextModel.messageStatus = .Arrived

        let othetSendTextErrorModel = PTChatListModel()
        othetSendTextErrorModel.messageTimeStamp = 1710947455
        othetSendTextErrorModel.messageType = .Text
        othetSendTextErrorModel.creatorId = "9999999999999"
        othetSendTextErrorModel.msgContent = "1231231231231231312312"
        othetSendTextErrorModel.senderCover = "https://tinhtinhimg.zxkjcn.cn/171143117700603E0FFC28AFB45B1BD21E0BA664E7C4C_image_0.png"
        othetSendTextErrorModel.senderName = "Test"
        othetSendTextErrorModel.messageStatus = .Sending
        
        let meSendImageModel = PTChatListModel()
        meSendImageModel.messageTimeStamp = 1710947456
        meSendImageModel.messageType = .Media
        meSendImageModel.creatorId = "46709394"
        meSendImageModel.msgContent = "https://tinhtinhimg.zxkjcn.cn/171143117700603E0FFC28AFB45B1BD21E0BA664E7C4C_image_0.png"
        meSendImageModel.senderCover = "https://tinhtinhimg.zxkjcn.cn/171143117700603E0FFC28AFB45B1BD21E0BA664E7C4C_image_0.png"
        meSendImageModel.senderName = "自己"
        meSendImageModel.messageStatus = .Sending

        let otherSendImageModel = PTChatListModel()
        otherSendImageModel.messageTimeStamp = 1710947456
        otherSendImageModel.messageType = .Media
        otherSendImageModel.creatorId = "9999999999999"
        otherSendImageModel.msgContent = "https://tinhtinhimg.zxkjcn.cn/171143117700603E0FFC28AFB45B1BD21E0BA664E7C4C_image_0.png"
        otherSendImageModel.senderCover = "https://tinhtinhimg.zxkjcn.cn/171143117700603E0FFC28AFB45B1BD21E0BA664E7C4C_image_0.png"
        otherSendImageModel.senderName = "Test"
        otherSendImageModel.messageStatus = .Sending

        let meSendMapModel = PTChatListModel()
        meSendMapModel.messageTimeStamp = 1710947457
        meSendMapModel.messageType = .Map
        meSendMapModel.creatorId = "46709394"
        meSendMapModel.msgContent = "22.67277058992048,112.77437690645458"
        meSendMapModel.senderCover = "https://tinhtinhimg.zxkjcn.cn/171143117700603E0FFC28AFB45B1BD21E0BA664E7C4C_image_0.png"
        meSendMapModel.senderName = "自己"
        meSendMapModel.messageStatus = .Error
        
        let meSendAppleMapModel = PTChatListModel()
        meSendAppleMapModel.messageTimeStamp = 1710947457
        meSendAppleMapModel.messageType = .Map
        meSendAppleMapModel.creatorId = "46709394"
        meSendAppleMapModel.msgContent = "{\"lng\":\"112.77437690645458\",\"lat\":\"22.67277058992048\"}"
        meSendAppleMapModel.senderCover = "https://tinhtinhimg.zxkjcn.cn/171143117700603E0FFC28AFB45B1BD21E0BA664E7C4C_image_0.png"
        meSendAppleMapModel.senderName = "自己"
        meSendAppleMapModel.messageStatus = .Error

        let meSendVoiceModel = PTChatListModel()
        meSendVoiceModel.messageTimeStamp = 1711986851
        meSendVoiceModel.messageType = .Voice
        meSendVoiceModel.creatorId = "46709394"
        meSendVoiceModel.msgContent = Bundle.main.url(forResource: "sound1", withExtension: "m4a")!
        meSendVoiceModel.senderCover = "https://tinhtinhimg.zxkjcn.cn/171143117700603E0FFC28AFB45B1BD21E0BA664E7C4C_image_0.png"
        meSendVoiceModel.senderName = "自己"
        meSendVoiceModel.messageStatus = .Sending
        
        let meSendVideoModel = PTChatListModel()
        meSendVideoModel.messageTimeStamp = 1711986851
        meSendVideoModel.messageType = .Media
        meSendVideoModel.creatorId = "46709394"
        meSendVideoModel.msgContent = "https://stream7.iqilu.com/10339/upload_transcode/202002/18/20200218114723HDu3hhxqIT.mp4"
        meSendVideoModel.senderCover = "https://tinhtinhimg.zxkjcn.cn/171143117700603E0FFC28AFB45B1BD21E0BA664E7C4C_image_0.png"
        meSendVideoModel.senderName = "自己"
        meSendVideoModel.messageStatus = .Arrived
    
        let meSendFileModel = PTChatListModel()
        meSendFileModel.messageTimeStamp = 1711986851
        meSendFileModel.messageType = .File
        meSendFileModel.creatorId = "46709394"
        meSendFileModel.msgContent = "https://stream7.iqilu.com/10339/upload_transcode/202002/18/20200218114723HDu3hhxqIT.mp4"
        meSendFileModel.senderCover = "https://tinhtinhimg.zxkjcn.cn/171143117700603E0FFC28AFB45B1BD21E0BA664E7C4C_image_0.png"
        meSendFileModel.senderName = "自己"
        meSendFileModel.messageStatus = .Arrived
        
        let meSendAttModel = PTChatListModel()
        meSendAttModel.messageTimeStamp = 1711986851
        meSendAttModel.messageType = .Text
        meSendAttModel.creatorId = "46709394"
        meSendAttModel.msgContent = "13800138000 http://www.qq.com #QQQQQQQQQQQQQ"
        meSendAttModel.senderCover = "https://tinhtinhimg.zxkjcn.cn/171143117700603E0FFC28AFB45B1BD21E0BA664E7C4C_image_0.png"
        meSendAttModel.senderName = "自己"
        meSendAttModel.messageStatus = .Arrived

        let customAttTag = PTChatListModel()
        customAttTag.messageTimeStamp = 1711986852
        customAttTag.messageType = .Text
        customAttTag.creatorId = "46709394"
        customAttTag.msgContent = "标签 aaaaaaaaaB 支持 克狗扑"
        customAttTag.senderCover = "https://tinhtinhimg.zxkjcn.cn/171143117700603E0FFC28AFB45B1BD21E0BA664E7C4C_image_0.png"
        customAttTag.senderName = "自己"
        customAttTag.messageStatus = .Arrived

        let typingModel = PTChatListModel()
        typingModel.messageType = .Typing
        meSendVideoModel.readStatus = .unread
        meSendFileModel.readReceipt = PTChatReadReceipt(status: .read, readAt: Date().timeIntervalSince1970)
        meSendAttModel.readReceipt = PTChatReadReceipt(status: .read, readCount: 3, recipientCount: 5)
        customAttTag.readStatus = .unknown
        let card = PTChatListModel()
        card.creatorId = "46709394"
        card.messageTimeStamp = Date().timeIntervalSince1970
        card.messageType = .CustomerMessage
        card.customerCellId = PTChatDemoCardCell.demoReuseID
        card.msgContent = "Sample product / order card\nCustom content"
        card.readStatus = .read
        let samples = [systemModel,meSendTextModel,othetSendTextModel,othetSendTextErrorModel,meSendImageModel,otherSendImageModel,meSendMapModel,meSendAppleMapModel,meSendVoiceModel,meSendVideoModel,meSendFileModel,meSendAttModel,customAttTag,card,typingModel]
        samples.forEach { $0.msgId = UUID().uuidString }
        return samples
    }
    
    @objc private func cycleReceiptMode() {
        let config = chatContent.configuration
        switch config.readStatusDisplayMode {
        case .text: config.readStatusDisplayMode = .icon
        case .icon: config.readStatusDisplayMode = .iconAndText
        case .iconAndText: config.readStatusDisplayMode = .hidden
        case .hidden: config.readStatusDisplayMode = .text
        @unknown default: config.readStatusDisplayMode = .text
        }
        chatContent.refreshReadStatusConfiguration()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()

        pt_Title = "MessageKit Lab"
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Receipt", style: .plain,
            target: self, action: #selector(cycleReceiptMode))
        let customerTag = PTMessageTextCustomAttTagModel()
        customerTag.tag = "\\标签\\b"
        
        chatContent.configuration.customerTagModels = [customerTag]
        chatContent.configuration.imOwnerId = "46709394"
        chatContent.configuration.span = MKCoordinateSpan(latitudeDelta: 0.1, longitudeDelta: 0.1)
        chatContent.configuration.readStatusVisibility = .outgoingOnly
        chatContent.configuration.readStatusDisplayMode = .iconAndText
        chatContent.configuration.showReadTime = true
        chatContent.configuration.showReadCount = true
        chatContent.visibilityEnabled = true
        chatContent.visibleMessagesHandler = { messages in
            PTNSLogConsole("Visible receipt candidates: \(messages.count)")
        }

        view.addSubviews([chatContent])
        chatContent.snp.makeConstraints { make in
            make.left.right.bottom.equalToSuperview()
            // English: Let UIKit own the top safe area so large and compact titles share the same scroll origin.
            // Español: Deja que UIKit controle el área segura superior para compartir el mismo origen con títulos grandes y compactos.
            // 中文：让 UIKit 管理顶部安全区，使大标题和收起后的普通标题使用同一个滚动起点。
            make.top.equalTo(view.safeAreaLayoutGuide.snp.top)
        }
        
        chatContent.chatDataArr = testModel()
        chatContent.viewReloadData { cView in
            PTGCDManager.shared.delayOnMain(time: 0.35) {
                cView.scrollToBottom(animated: true)
            }
        }
        
        bindScrollView(chatContent.listCollection.contentCollectionView)
        PTGCDManager.shared.delayOnMain(time: 3) { [weak self] in
            guard let self else { return }
            let ids = self.chatContent.chatDataArr.filter { $0.isOutgoing(ownerId: self.chatContent.configuration.imOwnerId) && $0.readStatus == .unread }.map(\.msgId)
            self.chatContent.updateReadStatus(messageIds: ids, status: .read)
        }
        
        
        PTGCDManager.shared.delayOnMain(time: 5) {
            self.chatContent.chatDataArr.removeAll(where: { $0.messageType == .Typing })
            self.chatContent.viewReloadData()
        }
    }
}
