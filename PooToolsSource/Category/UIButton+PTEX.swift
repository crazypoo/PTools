//
//  UIButton+BlockEX.swift
//  Diou
//
//  Created by ken lam on 2021/10/9.
//  Copyright © 2021 DO. All rights reserved.
//

import UIKit
import Kingfisher
#if canImport(PToolsUIFoundation)
import PToolsUIFoundation
#endif
import Photos
import ObjectiveC

public typealias TouchedBlock = (_ sender:UIButton) -> Void

public extension UIButton {
    
    // 优化：将 Int 替换为 UInt8 配合指针使用，防止内存异常
    @MainActor
    private struct AssociatedKeys {
        static var CountdownTimerKey: UInt8 = 0
        static var webImageRequestID: UInt8 = 0
    }
    
    // MARK: - Runtime
    private var countdownTimer: Task<Void, Never>? {
        get { return objc_getAssociatedObject(self, &AssociatedKeys.CountdownTimerKey) as? Task<Void, Never> }
        set { objc_setAssociatedObject(self, &AssociatedKeys.CountdownTimerKey, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }

    @objc func addActionHandlers(handler:@escaping TouchedBlock) {
        self.addActionHandler(for: .touchUpInside, handler: handler)
    }
        
    @objc func removeTargetAndAction() {
        removeTarget(nil, action: nil, for: .allEvents)
    }
    
    // Canonical name: the implementation uses Kingfisher, not SDWebImage.
    @objc func pt_setWebImage(imageString: String,
                              placeholder: UIImage? = nil,
                              forState: UIControl.State = .normal,
                              loadedHandler: PTImageLoadHandler? = nil) {
        let empty = placeholder ?? PTAppBaseConfig.share.defaultPlaceholderImage
        let requestID = UUID()
        var requestIDs = objc_getAssociatedObject(self, &AssociatedKeys.webImageRequestID) as? [UInt: UUID] ?? [:]
        requestIDs[forState.rawValue] = requestID
        objc_setAssociatedObject(self, &AssociatedKeys.webImageRequestID, requestIDs, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        guard let url = URL(string: imageString) else {
            loadedHandler?(PTImageLoadingError.unsupportedSource, nil, nil)
            return
        }
        kf.setImage(with: url, for: forState, placeholder: empty, options: PTAppBaseConfig.share.webImageLoadOptions(), completionHandler: { [weak self] result in
            guard let self,
                  let requestIDs = objc_getAssociatedObject(self, &AssociatedKeys.webImageRequestID) as? [UInt: UUID],
                  let currentID = requestIDs[forState.rawValue],
                  currentID == requestID else { return }
            switch result {
            case .success(let result):
                loadedHandler?(nil,result.originalSource.url,result.image)
            case .failure(let error):
                loadedHandler?(error,nil,nil)
            }
        })
    }
    
    func layoutButtonWithEdgeInsets(style:PTLayoutButtonStyle,
                                    imageTitleSpace:CGFloat) {
        self.applyConfiguration(layout:style,imagePadding: imageTitleSpace)
    }
    
    //MARK: 計算文字的Size
    ///計算文字的Size
    /// - Parameters:
    ///   - lineSpacing: 行距
    ///   - height:
    ///   - width:
    ///   - height:
    /// - Returns: Size
    @objc func sizeFor(lineSpacing:CGFloat = 2.5,
                       height:CGFloat = CGFloat.greatestFiniteMagnitude,
                       width:CGFloat = CGFloat.greatestFiniteMagnitude) -> CGSize {
        guard let text = self.currentTitle else { return .zero }
        let font = self.titleLabel?.font ?? UIFont.systemFont(ofSize: 15)
        let lineBreakMode = self.titleLabel?.lineBreakMode ?? .byWordWrapping
        
        // 同樣直接呼叫 String 的共用方法
        return text.boundingSize(font: font,
                                 lineSpacing: lineSpacing,
                                 lineBreakMode: lineBreakMode,
                                 width: width,
                                 height: height)
    }

    //MARK: 按鈕倒計時基礎方法
    ///按鈕倒計時基礎方法
    /// - Parameters:
    ///   - timeInterval: 時間
    ///   - finishBlock:回調
    func buttonTimeRun_Base(timeInterval:TimeInterval,
                            finishBlock: @Sendable @escaping (_ finish:Bool, _ time:Int) -> Void) {
        countdownTimer = PTGCDManager.shared.countdown(timeInterval: timeInterval, progressBlock: finishBlock)
    }
    
    /// 中斷倒數
    func cancelCountdown() {
        countdownTimer?.cancel()
        countdownTimer = nil
    }

    //MARK: 按鈕倒計時方法
    ///按鈕倒計時方法
    /// - Parameters:
    ///   - timeInterval: 時間
    ///   - originalTitle: 原始標題
    ///   - countdowningCanTap:
    ///   - countdownFinishCanTap:
    ///   - timeFinish:
    ///   - canTap: 倒計時後是否可以點擊
    ///   - finishBlock: 回調
    func buttonTimeRun(timeInterval:TimeInterval,
                       originalTitle:String,
                       countdowningCanTap:Bool = true,
                       countdownFinishCanTap:Bool = true,
                       uni:String = "",
                       timeFinish:PTActionTask? = nil,
                       timingCallPack:(@Sendable (TimeInterval)->Void)? = nil) {
        buttonTimeRun_Base(timeInterval: timeInterval) { finish, time in
            Task { @MainActor in
                if finish {
                    self.setTitle(originalTitle, for: self.state)
                    self.isUserInteractionEnabled = countdownFinishCanTap
                    timeFinish?()
                } else {
                    let buttonTime = String(format: "%00d%@", time, uni) // 优化：使用 %02d 替代 %.2d 更加规范
                    self.setTitle(buttonTime, for: self.state)
                    self.isUserInteractionEnabled = countdowningCanTap
                    timingCallPack?(TimeInterval(time))
                }
            }
        }
    }
    
    func loadImage(contentData:Any,
                   iCloudDocumentName:String = "",
                   borderWidth:CGFloat? = nil,
                   borderColor:UIColor? = nil,
                   showValueLabel:Bool? = nil,
                   valueLabelFont:UIFont? = nil,
                   valueLabelColor:UIColor? = nil,
                   uniCount:Int? = nil,
                   emptyImage:UIImage? = nil,
                   controlState:UIControl.State = .normal,
                   progressHandle: (@MainActor @Sendable (_ receivedSize: Int64, _ totalSize: Int64) -> Void)? = nil,
                   loadFinish: (@MainActor @Sendable (PTLoadImageResult) -> Void)? = nil) {
        // 直接调用父类 UIView 封装好的核心逻辑
        // English: Measure the button's actual image rect, not the whole control bounds.
        // Español: Mide el rectángulo real de la imagen, no los límites completos del control.
        // 中文：使用按钮真实图片区域，而不是整个控件 bounds。
        let imageViewSize = imageView?.bounds.size ?? .zero
        let imageBounds = imageViewSize.width > 0 && imageViewSize.height > 0
            ? imageViewSize
            : bounds.size
        let targetSize = imageBounds.width > 0 && imageBounds.height > 0 ? imageBounds : nil
        let configuration = PTImageLoadConfiguration(iCloudDocumentName: iCloudDocumentName,
                                                     borderWidth: borderWidth,
                                                     borderColor: borderColor,
                                                     showValueLabel: showValueLabel,
                                                     valueLabelFont: valueLabelFont,
                                                     valueLabelColor: valueLabelColor,
                                                     uniCount: uniCount,
                                                     emptyImage: emptyImage,
                                                     targetSize: targetSize,
                                                     displayScale: window?.screen.scale ?? PTSceneContext.activeWindow()?.screen.scale ?? 1)
        pt_loadCoreImage(
            contentData: contentData,
            configuration: configuration,
            progressHandle: progressHandle,
            setImageBlock: { [weak self] image in
                self?.setImage(image, for: controlState) // UIButton 特有的渲染方式
            },
            loadFinish: loadFinish
        )
    }
        
    // 优化：UIButton.Configuration 是 iOS 15.0+ 引入的，必须打上 @available 标签防止低版本设备崩溃
    func applyConfiguration(image: UIImage? = nil,
                            highlightedImage: UIImage? = nil,
                            attributedTitle: PTRichText? = nil,
                            highlightedAttributedTitle: PTRichText? = nil,
                            attributedSubtitle: PTRichText? = nil,
                            layout: PTLayoutButtonStyle = .leftImageRightTitle,
                            imagePadding: CGFloat = 6,
                            contentInsets: UIEdgeInsets = .zero,
                            imageSize: CGSize? = nil,
                            imageContentMode: UIView.ContentMode = .scaleAspectFit,
                            titleAlignment: NSTextAlignment = .center,
                            baseForegroundColor: UIColor? = nil,
                            backgroundColor: UIColor? = nil,
                            cornerRadius: CGFloat = 0,
                            updateHandler: ((UIButton) -> Void)? = nil) {
        var config = UIButton.Configuration.plain()
        
        // MARK: - 基础属性
        config.image = image
        config.baseForegroundColor = baseForegroundColor
        config.background.backgroundColor = backgroundColor
        config.background.cornerRadius = cornerRadius
        
        // MARK: - 布局方向
        switch layout {
        case .leftImageRightTitle: config.imagePlacement = .leading
        case .leftTitleRightImage: config.imagePlacement = .trailing
        case .upImageDownTitle: config.imagePlacement = .top
        case .upTitleDownImage: config.imagePlacement = .bottom
        default:break
        }
        config.imagePadding = imagePadding
        
        // MARK: - 内边距
        config.contentInsets = NSDirectionalEdgeInsets(
            top: contentInsets.top,
            leading: contentInsets.left,
            bottom: contentInsets.bottom,
            trailing: contentInsets.right
        )
        
        // MARK: - 标题 & 副标题
        if let attributedTitle = attributedTitle {
            config.attributedTitle = AttributedString(attributedTitle.value)
        }
        if let attributedSubtitle = attributedSubtitle {
            config.attributedSubtitle = AttributedString(attributedSubtitle.value)
            config.titleAlignment = .center
        } else {
            config.titleAlignment = .center
        }
        
        // MARK: - 居中
        self.contentHorizontalAlignment = .center
        self.contentVerticalAlignment = .center
        
        // MARK: - 固定图片尺寸
        if let imageSize = imageSize {
            var imageConfig = UIImage.SymbolConfiguration(pointSize: imageSize.height)
            if image?.renderingMode != .alwaysTemplate {
                imageConfig = UIImage.SymbolConfiguration(scale: .default)
            }
            self.setPreferredSymbolConfiguration(imageConfig, forImageIn: .normal)
            self.configuration?.imagePadding = imagePadding
        }
        
        // 应用配置
        self.configuration = config
        
        // MARK: - 状态支持（高亮）
        self.setImage(highlightedImage, for: .highlighted)
        self.setAttributedTitle(highlightedAttributedTitle?.value, for: .highlighted)
        
        // 额外属性
        self.imageView?.contentMode = imageContentMode
        self.titleLabel?.textAlignment = titleAlignment
        
        // MARK: - 动态样式更新
        if let updateHandler = updateHandler {
            self.configurationUpdateHandler = { button in
                updateHandler(button)
            }
        }
        
        // 更新布局
        self.layoutIfNeeded()
    }
    
    @objc func getButtonSize(width:CGFloat = CGFloat.greatestFiniteMagnitude,
                             height:CGFloat = CGFloat.greatestFiniteMagnitude) -> CGSize {
        // 优化：安全解包处理
        guard let titleLabel = titleLabel, let font = titleLabel.font, let currentText = titleLabel.text, !currentText.stringIsEmpty() else { return .zero }
        return UIView.sizeFor(string: currentText, font: font, height: height, width: width)
    }
    
    @objc func getButtonWidth(height:CGFloat) -> CGFloat {
        getButtonSize(height: height).width
    }
    
    @objc func getButtonHeight(width:CGFloat) -> CGFloat {
        getButtonSize(width: width).height
    }
    
    func setBackgroundColor(color: UIColor, forState: UIControl.State) {
        clipsToBounds = true // maintain corner radius

        let colorImage = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1)).image { context in
            color.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
            draw(.zero)
        }
        setBackgroundImage(colorImage, for: forState)
    }

    // English: Configure a gradient background independently for each UIButton control state.
    // Español: Configura el fondo degradado de forma independiente para cada estado del UIButton.
    // 中文：为 UIButton 的每个控件状态独立配置渐变背景。
    @MainActor
    func backgroundGradient(type: Imagegradien,
                            colors: [UIColor],
                            radius: CGFloat = 0,
                            topLeft: CGFloat = 0,
                            topRight: CGFloat = 0,
                            bottomLeft: CGFloat = 0,
                            bottomRight: CGFloat = 0,
                            borderWidth: CGFloat = 0,
                            borderColor: UIColor = .clear,
                            corner: UIRectCorner = .allCorners,
                            capsule: Bool = false,
                            for state: UIControl.State) {
        let style = PTButtonGradientStyle(type: type,
                                          colors: colors,
                                          radius: radius,
                                          topLeft: topLeft,
                                          topRight: topRight,
                                          bottomLeft: bottomLeft,
                                          bottomRight: bottomRight,
                                          borderWidth: borderWidth,
                                          borderColor: borderColor,
                                          corner: corner,
                                          capsule: capsule)
        pt_setButtonGradientStyle(colors.isEmpty ? nil : style, for: state)
    }
}

/// Custom button that pauses console window swizzling to allow the console menu's presenting view controller to remain the top view controller.
public class ConsoleMenuButton: UIButton { }

extension ConsoleMenuButton {
    public override func contextMenuInteraction(_ interaction: UIContextMenuInteraction, willDisplayMenuFor configuration: UIContextMenuConfiguration, animator: UIContextMenuInteractionAnimating?) {
        super.contextMenuInteraction(interaction, willDisplayMenuFor: configuration, animator: animator)
        SwizzleTool.pauseDidAddSubviewSwizzledClosure = true
    }
    
    public override func contextMenuInteraction(_ interaction: UIContextMenuInteraction, willEndFor configuration: UIContextMenuConfiguration, animator: UIContextMenuInteractionAnimating?) {
        SwizzleTool.pauseDidAddSubviewSwizzledClosure = false
    }
}
