//
//  PTChatSystemMessageCell.swift
//  LiXinCEO
//
//  Created by 邓杰豪 on 2024/3/31.
//

import UIKit
#if canImport(PToolsUIFoundation)
import PToolsUIFoundation
#endif
import SnapKit
#if SWIFT_PACKAGE
import ptools
#endif

@MainActor
public class PTChatSystemMessageCell: PTBaseNormalCell {
    public static let ID = "PTChatSystemMessageCell"
    public var chatConfiguration: PTChatConfig = .share
    
    public var cellModel:PTChatListModel! {
        didSet {
            guard let cellModel else {
                timeLabel.attributedText = nil
                return
            }
            let timeText = cellModel.messageTimeStamp.conversationTimeSet() ?? ""
            var timeAtt:PTRichText = """
                    \(wrap: .embedding("""
                    \(timeText,.foreground(chatConfiguration.chatTimeColor),.font(chatConfiguration.chatTimeFont),.paragraph(.alignment(.center),.lineSpacing(CGFloat(truncating: chatConfiguration.chatSystemTimeLineSpace))))
                    """))
                    """
            if let msgContent = cellModel.msgContent as? String,!msgContent.stringIsEmpty() {
                let contentAtt:PTRichText = """
                        \(wrap: .embedding("""
                        \("\n\(msgContent)",.foreground(chatConfiguration.chatSystemMessageColor),.font(chatConfiguration.chatSystemMessageFont),.paragraph(.alignment(.center),.lineSpacing(CGFloat(truncating: chatConfiguration.chatSystemContentLineSpace))))
                        """))
                        """
                timeAtt += contentAtt

            }
            
            timeLabel.attributedText = timeAtt.value
        }
    }
    
    lazy var timeLabel:UILabel = {
        let view = UILabel()
        view.numberOfLines = 0
        return view
    }()
    
    public override init(frame: CGRect) {
        super.init(frame: frame)
        
        contentView.addSubviews([timeLabel])
        timeLabel.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }
    
    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        contentView.addSubviews([timeLabel])
        timeLabel.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }
}
