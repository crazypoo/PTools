//
//  PTFusionCell.swift
//  PooTools_Example
//
//  Created by jax on 2022/10/11.
//  Copyright © 2022 crazypoo. All rights reserved.
//

import UIKit
import SnapKit
#if canImport(PToolsUIFoundation)
import PToolsUIFoundation
#endif

// ✅ Swift 6 优化：显式标记 @MainActor 确保 UI 回调在主线程安全执行
public typealias PTCellSwitchBlock = @MainActor (_ rowText: String, _ sender: UIControl) -> Void
public typealias PTSectionMoreBlock = @MainActor (_ rowText: String, _ sender: PTActionLayoutButton) -> Void

fileprivate extension UIView {
    /// 绘制简单横线
    func drawLine() -> UIView {
        let lineView = UIView()
        lineView.backgroundColor = UIColor(hexString: "#E8E8E8")
        return lineView
    }
}

private struct PTFusionRenderSignature: Equatable {
    let layout: PTFusionLayoutConfig
    let geometry: String
    let text: String
    let images: String
    let accessory: String
}

private func ptFusionValueToken<T>(_ value: T) -> String {
    String(describing: value)
}

private func ptFusionSourceToken(_ value: Any?) -> String {
    guard let value else { return "nil" }
    if let image = value as? UIImage {
        let identifier = ptFusionValueToken(ObjectIdentifier(image))
        let width = ptFusionValueToken(image.size.width)
        let height = ptFusionValueToken(image.size.height)
        return "image:" + identifier + ":" + width + "x" + height
    }
    if let url = value as? URL { return "url:\(url.absoluteString)" }
    if let string = value as? String { return "string:\(string)" }
    if let data = value as? Data {
        return "data:" + ptFusionValueToken(data.count) + ":" + ptFusionValueToken(data.hashValue)
    }
    return String(reflecting: value)
}

public final class PTFusionContentView: UIView {
    
    public var switchValueChangeBlock: PTCellSwitchBlock?

    public var textActionRegistry: PTTextActionRegistry? {
        didSet {
            guard oldValue !== textActionRegistry else { return }
            lastRenderSignature = nil
            applyText(cellModel)
        }
    }

    public var textInteractionMode: PTTextInteractionMode = .hybrid {
        didSet {
            guard oldValue != textInteractionMode else { return }
            lastRenderSignature = nil
            applyText(cellModel)
        }
    }
    
    // MARK: - View Pool（一次创建）
    private var cellModel = PTFusionCellModel()
    private var lastRenderSignature: PTFusionRenderSignature?
    private var bindingID: String?
    private var bindingGeneration: UInt64 = 0
    private let leftIcon = UIImageView()
    private let rightIcon = UIImageView()
    private let titleLabel = UILabel()
    private let contentLabel = UILabel()
    
    // ✅ Swift 6 优化：添加 [weak self] 彻底修复强引用循环（内存泄漏）
    private lazy var systemSwitch: UISwitch = {
        let view = UISwitch()
        view.addSwitchAction { [weak self] sender in
            guard let self else { return }
            self.switchValueChangeBlock?(self.cellModel.name, sender)
        }
        return view
    }()
    
    // ✅ Swift 6 优化：添加 [weak self] 修复强引用循环
    private lazy var customSwitch: PTSwitch = {
        let view = PTSwitch()
        view.valueChangeCallBack = { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.switchValueChangeBlock?(self.cellModel.name, self.customSwitch)
            }
        }
        return view
    }()
    
    public var activeSwitch: UIControl? {
        if !systemSwitch.isHidden { return systemSwitch }
        if !customSwitch.isHidden { return customSwitch }
        return nil
    }
    
    public let moreButton = PTActionLayoutButton()
    private let disclosure = UIImageView()
    
    private let leftSpacingView = UIView()
    private let rightSpacingView = UIView()

    public lazy var topLineView: UIView = {
        let view = drawLine()
        view.isHidden = true
        return view
    }()
    
    public lazy var bottomLineView: UIView = {
        let view = drawLine()
        view.isHidden = true
        return view
    }()
    
    public lazy var topImaginaryLineView: PTImaginaryLineView = {
        let view = PTImaginaryLineView()
        view.isHidden = true
        return view
    }()
    
    public lazy var bottomImaginaryLineView: PTImaginaryLineView = {
        let view = PTImaginaryLineView()
        view.isHidden = true
        return view
    }()

    // MARK: - Constraints（缓存）
    private var titleLeftToIcon: Constraint?
    private var titleLeftToSpacing: Constraint?

    private var moreWidthConstraint: Constraint?
    private var moreTopConstraint: Constraint?
    private var moreBottomConstraint: Constraint?
    private var moreRightConstraint: Constraint?
    
    private var leftSpacingWidthConstraint: Constraint?
    private var rightSpacingWidthConstraint: Constraint?

    // MARK: - Init
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupUI()
    }
}

// MARK: - UI Setup
private extension PTFusionContentView {
        
    func setupUI() {
        addSubviews([
            leftSpacingView, rightSpacingView, topLineView, bottomLineView,
            topImaginaryLineView, bottomImaginaryLineView, leftIcon, rightIcon,
            titleLabel, contentLabel, systemSwitch, customSwitch, moreButton, disclosure
        ])
        
        titleLabel.numberOfLines = 0
        contentLabel.numberOfLines = 0
        
        leftSpacingView.snp.makeConstraints { make in
            make.left.top.bottom.equalToSuperview()
            leftSpacingWidthConstraint = make.width.equalTo(0).constraint
        }
        
        rightSpacingView.snp.makeConstraints { make in
            make.right.top.bottom.equalToSuperview()
            rightSpacingWidthConstraint = make.width.equalTo(0).constraint
        }
        
        topLineView.snp.makeConstraints { make in
            make.top.left.right.equalToSuperview()
            make.height.equalTo(0)
        }
        
        bottomLineView.snp.makeConstraints { make in
            make.bottom.left.right.equalToSuperview()
            make.height.equalTo(0)
        }
        
        topImaginaryLineView.snp.makeConstraints { make in
            make.edges.equalTo(self.topLineView)
        }
        
        bottomImaginaryLineView.snp.makeConstraints { make in
            make.edges.equalTo(self.bottomLineView)
        }
        
        leftIcon.snp.makeConstraints { make in
            make.left.top.bottom.equalToSuperview()
            make.width.equalTo(leftIcon.snp.height)
        }
        
        rightIcon.snp.makeConstraints { make in
            make.right.equalToSuperview().offset(-16)
            make.top.bottom.equalToSuperview()
            make.width.equalTo(rightIcon.snp.height)
        }
        
        titleLabel.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview()
            titleLeftToIcon = make.left.equalTo(leftIcon.snp.right).offset(12).constraint
            titleLeftToSpacing = make.left.equalTo(leftSpacingView.snp.right).constraint
        }
        titleLeftToSpacing?.deactivate()
        titleLeftToIcon?.activate()

        contentLabel.snp.makeConstraints { make in
            make.left.equalTo(titleLabel.snp.right).offset(8)
            make.top.bottom.equalToSuperview()
            make.right.lessThanOrEqualTo(rightIcon.snp.left).offset(-8)
        }
        
        systemSwitch.snp.makeConstraints { make in
            make.centerY.equalToSuperview()
            make.right.equalToSuperview().inset(16)
        }
        
        customSwitch.snp.makeConstraints { make in
            make.centerY.equalToSuperview()
            make.right.equalToSuperview().inset(16)
            make.size.equalTo(CGSize.SwitchSize)
        }
        
        moreButton.snp.makeConstraints { make in
            moreRightConstraint = make.right.equalToSuperview().inset(16).constraint
            moreTopConstraint = make.top.equalToSuperview().constraint
            moreBottomConstraint = make.bottom.equalToSuperview().constraint
            moreWidthConstraint = make.width.equalTo(0).constraint
        }
        
        disclosure.snp.makeConstraints { make in
            make.centerY.equalToSuperview()
            make.right.equalToSuperview().offset(-16)
            make.size.equalTo(16)
        }
    }
}

// MARK: - Data & Layout Configuration
extension PTFusionContentView {
    
    public func configure(model: PTFusionCellModel) {
        let nextSignature = makeRenderSignature(model)
        let previousSignature = lastRenderSignature
        let bindingChanged = bindingID != model.diffId
        if bindingChanged {
            bindingID = model.diffId
            bindingGeneration &+= 1
            cancelImageLoads()
        }
        cellModel = model

        // Keep the model reference current for callbacks even when no visual
        // field changed. Then only commit the dirty domains for this binding.
        if previousSignature?.layout != nextSignature.layout ||
            previousSignature?.geometry != nextSignature.geometry {
            applyLayout(cellModel: model)
        }
        if previousSignature?.accessory != nextSignature.accessory {
            applySwitch(model)
        }
        if previousSignature?.text != nextSignature.text {
            applyText(model)
        }
        if bindingChanged || previousSignature?.images != nextSignature.images {
            applyImages(model)
        }
        lastRenderSignature = nextSignature
    }

    /// 清理复用状态，但保留事件桥接，避免每次复用重复添加按钮事件。
    func resetForReuse() {
        bindingGeneration &+= 1
        bindingID = nil
        cancelImageLoads()
        cellModel = PTFusionCellModel()
        lastRenderSignature = nil
        titleLabel.attributedText = nil
        contentLabel.attributedText = nil

        [leftIcon, rightIcon, disclosure].forEach { imageView in
            imageView.cancelImageLoad()
            imageView.image = nil
            imageView.isHidden = true
        }

        systemSwitch.isHidden = true
        customSwitch.isHidden = true
        systemSwitch.setOn(false, animated: false)
        customSwitch.isOn = false
        moreButton.isHidden = true
        moreButton.setTitle("", state: .normal)
        moreButton.setImage(nil, state: .normal)

        topLineView.isHidden = true
        bottomLineView.isHidden = true
        topImaginaryLineView.isHidden = true
        bottomImaginaryLineView.isHidden = true
    }
        
    private func applyLayout(cellModel: PTFusionCellModel) {
        leftIcon.isHidden = !cellModel.layoutState.showLeftIcon
        rightIcon.isHidden = !cellModel.layoutState.showRightIcon
        titleLabel.isHidden = !cellModel.layoutState.showTitle
        contentLabel.isHidden = !cellModel.layoutState.showContent
        
        if case let .Switch(value) = cellModel.accessoryType,
           case .Framework = value {
            customSwitch.snp.updateConstraints { make in
                make.right.equalToSuperview().inset(cellModel.rightSpace)
                make.size.equalTo(CGSize(width: cellModel.switchControlWidth, height: CGSize.SwitchSize.height))
            }
        }
        
        switch cellModel.layoutState.accessory {
        case .Switch:
            disclosure.isHidden = true
            moreButton.isHidden = true
        case .DisclosureIndicator:
            disclosure.isHidden = false
            moreButton.isHidden = true
        case .More:
            disclosure.isHidden = true
            moreButton.isHidden = false
        case .NoneAccessoryView:
            disclosure.isHidden = true
            moreButton.isHidden = true
        }
                 
        moreButton.layoutStyle = cellModel.moreLayoutStyle
        moreButton.midSpacing = cellModel.moreDisclosureIndicatorSpace
        moreButton.imageSize = cellModel.moreDisclosureIndicatorSize
        moreButton.setTitleFont(cellModel.moreFont, state: .normal)
        moreButton.setTitleColor(cellModel.moreColor, state: .normal)
        moreButton.setTitle(cellModel.moreString, state: .normal)
        moreButton.setImage(cellModel.moreDisclosureIndicator, state: .normal)
        
        // ✅ Swift 6：安全调用可选型约束更新
        moreRightConstraint?.update(inset: cellModel.rightSpace)
        moreTopConstraint?.update(inset: cellModel.imageTopOffset)
        moreBottomConstraint?.update(inset: cellModel.imageBottomOffset)
        moreWidthConstraint?.update(offset: cellModel.cachedMoreWidth)
        
        disclosure.snp.updateConstraints { make in
            make.right.equalToSuperview().inset(cellModel.rightSpace)
            make.size.equalTo(cellModel.moreDisclosureIndicatorSize)
        }

        let targetView: UIView = {
            switch cellModel.layoutState.accessory {
            case .Switch(let value):
                switch value {
                case .Framework: return customSwitch
                case .System: return systemSwitch
                }
            case .DisclosureIndicator: return disclosure
            case .More: return moreButton
            case .NoneAccessoryView: return rightSpacingView
            }
        }()
        
        leftIcon.snp.updateConstraints { make in
            make.left.equalToSuperview().inset(cellModel.leftSpace)
            make.top.equalToSuperview().inset(cellModel.imageTopOffset)
            make.bottom.equalToSuperview().inset(cellModel.imageBottomOffset)
        }
        
        leftSpacingWidthConstraint?.update(offset: cellModel.leftSpace)
        rightSpacingWidthConstraint?.update(offset: cellModel.rightSpace)
        
        if cellModel.layoutState.showLeftIcon {
            titleLeftToSpacing?.deactivate()
            titleLeftToIcon?.activate()
            titleLeftToIcon?.update(offset: cellModel.contentLeftSpace)
        } else {
            titleLeftToIcon?.deactivate()
            titleLeftToSpacing?.activate()
        }
        
        rightIcon.snp.remakeConstraints { make in
            make.right.equalTo(targetView.snp.left).offset(-cellModel.contentRightSpace)
            make.top.equalToSuperview().inset(cellModel.imageTopOffset)
            make.bottom.equalToSuperview().inset(cellModel.imageBottomOffset)
            make.width.equalTo(rightIcon.snp.height)
        }
                 
        var rightTargetSpacing: CGFloat = 0
        if cellModel.layoutState.showRightIcon {
            rightTargetSpacing = cellModel.contentToRightImageSpacing
        } else {
            switch cellModel.layoutState.accessory {
            case .NoneAccessoryView:
                rightTargetSpacing = 0
            default:
                rightTargetSpacing = cellModel.contentRightSpace
            }
        }
        
        let contentRightTarget: UIView = {
            if cellModel.layoutState.showRightIcon {
                return rightIcon
            } else {
                switch cellModel.layoutState.accessory {
                case .Switch(let value):
                    switch value {
                    case .Framework: return customSwitch
                    case .System: return systemSwitch
                    }
                case .DisclosureIndicator: return disclosure
                case .More: return moreButton
                case .NoneAccessoryView: return rightSpacingView
                }
            }
        }()
        
        contentLabel.snp.remakeConstraints { make in
            make.left.equalTo(titleLabel.snp.right).offset(8)
            make.top.bottom.equalToSuperview()
            make.right.equalTo(contentRightTarget.snp.left).offset(-rightTargetSpacing)
        }
        
        switch cellModel.haveLine {
        case .NO:
            bottomLineView.isHidden = true
            bottomImaginaryLineView.isHidden = true
        case .Normal:
            bottomLineView.isHidden = false
            bottomImaginaryLineView.isHidden = true
        case .Imaginary:
            bottomLineView.isHidden = true
            bottomImaginaryLineView.isHidden = false
        }
        
        switch cellModel.haveTopLine {
        case .NO:
            topLineView.isHidden = true
            topImaginaryLineView.isHidden = true
        case .Normal:
            topLineView.isHidden = false
            topImaginaryLineView.isHidden = true
        case .Imaginary:
            topLineView.isHidden = true
            topImaginaryLineView.isHidden = false
        }
        
        topLineView.backgroundColor = cellModel.topLineColor
        topLineView.snp.updateConstraints { make in
            make.height.equalTo(cellModel.topLineHeight)
            make.left.equalToSuperview().inset(cellModel.leftSpace)
            make.right.equalToSuperview().inset(cellModel.rightSpace)
        }
        topImaginaryLineView.lineColor = cellModel.topLineColor
        
        bottomLineView.backgroundColor = cellModel.bottomLineColor
        bottomLineView.snp.updateConstraints { make in
            make.height.equalTo(cellModel.bottomLineHeight)
            make.left.equalToSuperview().inset(cellModel.leftSpace)
            make.right.equalToSuperview().inset(cellModel.rightSpace)
        }
        bottomImaginaryLineView.lineColor = cellModel.bottomLineColor
    }
    
    private func applyText(_ model: PTFusionCellModel) {
        titleLabel.pt_apply(
            richText: model.cachedTitleAttr,
            actionRegistry: textActionRegistry,
            interactionMode: textInteractionMode
        )
        contentLabel.numberOfLines = model.contentNumberOfLines
        contentLabel.pt_apply(
            richText: model.cachedContentAttr,
            actionRegistry: textActionRegistry,
            interactionMode: textInteractionMode
        )
    }

    private func applyImages(_ model: PTFusionCellModel) {
        leftIcon.contentMode = .scaleAspectFit
        applyImage(model.leftImage, to: leftIcon, iCloudDocumentName: model.iCloudDocument)
        
        rightIcon.contentMode = .scaleAspectFit
        applyImage(model.contentIcon, to: rightIcon, iCloudDocumentName: model.iCloudDocument)
        
        disclosure.contentMode = .scaleAspectFit
        applyImage(model.disclosureIndicatorImage, to: disclosure, iCloudDocumentName: model.iCloudDocument)
    }

    private func makeRenderSignature(_ model: PTFusionCellModel) -> PTFusionRenderSignature {
        let title = model.cachedTitleAttr
        let content = model.cachedContentAttr
        let geometryComponents: [String] = [
            ptFusionValueToken(model.imageTopOffset),
            ptFusionValueToken(model.imageBottomOffset),
            ptFusionValueToken(model.rightSpace),
            ptFusionValueToken(model.contentRightSpace),
            ptFusionValueToken(model.contentToRightImageSpacing),
            ptFusionValueToken(model.leftSpace),
            ptFusionValueToken(model.contentLeftSpace),
            ptFusionValueToken(model.cellCorner),
            ptFusionValueToken(model.topLineHeight),
            ptFusionValueToken(model.bottomLineHeight),
            ptFusionValueToken(model.switchControlWidth),
            ptFusionValueToken(model.moreString),
            ptFusionValueToken(model.moreColor),
            ptFusionValueToken(model.moreFont),
            ptFusionValueToken(model.moreDisclosureIndicatorSpace),
            ptFusionValueToken(model.moreDisclosureIndicatorSize.width),
            ptFusionValueToken(model.moreDisclosureIndicatorSize.height),
            ptFusionValueToken(model.moreLayoutStyle.rawValue),
            ptFusionValueToken(model.haveLine.rawValue),
            ptFusionValueToken(model.haveTopLine.rawValue),
            ptFusionValueToken(model.topLineColor),
            ptFusionValueToken(model.bottomLineColor),
            ptFusionValueToken(model.switchOnTinColor),
            ptFusionValueToken(model.switchThumbTintColor),
            ptFusionValueToken(model.switchTintColor),
            ptFusionValueToken(model.switchBackgroundColor)
        ]
        let geometry = geometryComponents.joined(separator: "|")

        let textComponents: [String] = [
            title.contentHash,
            content.contentHash,
            ptFusionValueToken(model.contentNumberOfLines),
            ptFusionValueToken(model.contentLineBreakMode.rawValue),
            textActionRegistry.map { String(describing: ObjectIdentifier($0)) } ?? "none",
            String(describing: textInteractionMode),
            ptFusionValueToken(titleLabel.numberOfLines),
            ptFusionValueToken(contentLabel.numberOfLines)
        ]
        let text = textComponents.joined(separator: "|")

        let imageComponents: [String] = [
            "iCloud:" + model.iCloudDocument,
            ptFusionSourceToken(model.leftImage),
            ptFusionSourceToken(model.contentIcon),
            ptFusionSourceToken(model.disclosureIndicatorImage)
        ]
        let images = imageComponents.joined(separator: "|")

        let accessoryComponents: [String] = [
            ptFusionValueToken(model.accessoryType),
            ptFusionValueToken(model.switchControlWidth),
            ptFusionValueToken(model.switchOnTinColor),
            ptFusionValueToken(model.switchThumbTintColor),
            ptFusionValueToken(model.switchTintColor),
            ptFusionValueToken(model.switchBackgroundColor)
        ]
        let accessory = accessoryComponents.joined(separator: "|")

        return PTFusionRenderSignature(layout: model.layoutState,
                                       geometry: geometry,
                                       text: text,
                                       images: images,
                                       accessory: accessory)
    }

    private func applyImage(_ value: Any?, to imageView: UIImageView, iCloudDocumentName: String) {
        imageView.cancelImageLoad()
        guard let value else {
            imageView.image = nil
            return
        }
        imageView.loadImage(contentData: value, iCloudDocumentName: iCloudDocumentName)
    }

    private func cancelImageLoads() {
        [leftIcon, rightIcon, disclosure].forEach { imageView in
            imageView.cancelImageLoad()
            imageView.image = nil
        }
    }
    
    private func applySwitch(_ model: PTFusionCellModel) {
        systemSwitch.isHidden = true
        customSwitch.isHidden = true
        
        guard case let .Switch(type) = model.accessoryType else { return }
                 
        switch type {
        case .System:
            systemSwitch.onTintColor = model.switchOnTinColor
            systemSwitch.thumbTintColor = model.switchThumbTintColor
            systemSwitch.tintColor = model.switchTintColor
            systemSwitch.backgroundColor = model.switchBackgroundColor
            systemSwitch.isHidden = false
        case .Framework:
            customSwitch.onTintColor = model.switchOnTinColor
            customSwitch.thumbColor = model.switchThumbTintColor
            customSwitch.switchTintColor = model.switchTintColor
            customSwitch.backgroundColor = model.switchBackgroundColor
            customSwitch.isHidden = false
        }
    }
}

// ✅ Swift 6 优化：显式添加 @MainActor 保证遵循该协议的类型在并发下对齐 Actor 隔离
@MainActor
protocol PTFusionCellProtocol: AnyObject {
    var switchValueChangeBlock: PTCellSwitchBlock? { get set }
    var moreActionBlock: PTSectionMoreBlock? { get set }
    var cellModel: PTFusionCellModel? { get set }
    var switchValue: Bool? { get set }
    
    var dataContent: PTFusionContentView { get }
    
    func setupFusionUI(in view: UIView)
}

extension PTFusionCellProtocol {

    func setupFusionUI(in view: UIView) {
        view.addSubview(dataContent)
        dataContent.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        bindEvents()
    }
    
    private func bindEvents() {
        dataContent.switchValueChangeBlock = { [weak self] name, sender in
            self?.switchValueChangeBlock?(name, sender)
        }
        
        dataContent.moreButton.addActionHandlers { [weak self] sender in
            guard let self, let model = self.cellModel else { return }
            self.moreActionBlock?(model.name, sender)
        }
    }
    
    func updateSwitch(_ value: Bool?) {
        guard let value else { return }
        
        switch dataContent.activeSwitch {
        case let v as PTSwitch:
            v.isOn = value
        case let v as UISwitch:
            v.isOn = value
        default:
            break
        }
    }
    
    func updateModel(_ model: PTFusionCellModel?) {
        if let model {
            dataContent.configure(model: model)
        } else {
            dataContent.resetForReuse()
        }
    }

    // English: Keep reuse cleanup identical for normal and swipe Fusion cells.
    // Español: Mantiene idéntica la limpieza de reutilización para las celdas Fusion normales y deslizables.
    // 中文：统一普通 Fusion Cell 与滑动 Fusion Cell 的复用清理逻辑。
    func resetFusionStateForReuse() {
        switchValueChangeBlock = nil
        moreActionBlock = nil
        switchValue = nil
        cellModel = nil
    }
}

@objcMembers
open class PTFusionCell: PTBaseNormalCell, PTFusionCellProtocol {
    public static let ID = "PTFusionCell"
        
    public var switchValueChangeBlock: PTCellSwitchBlock?
    public var moreActionBlock: PTSectionMoreBlock?
    
    open var switchValue: Bool? {
        didSet { updateSwitch(switchValue) }
    }

    open var cellModel: PTFusionCellModel? {
        didSet { updateModel(cellModel) }
    }
        
    public lazy var dataContent: PTFusionContentView = PTFusionContentView()

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupFusionUI(in: contentView)
    }
    
    required public init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder)
        setupFusionUI(in: contentView)
    }

    public override func prepareForReuse() {
        super.prepareForReuse()
        resetFusionStateForReuse()
    }
}

@objcMembers
open class PTFusionSwipeCell: PTBaseSwipeCell, PTFusionCellProtocol {
    public static let ID = "PTFusionSwipeCell"
    
    public var switchValueChangeBlock: PTCellSwitchBlock?
    public var moreActionBlock: PTSectionMoreBlock?
    
    open var switchValue: Bool? {
        didSet { updateSwitch(switchValue) }
    }

    open var cellModel: PTFusionCellModel? {
        didSet { updateModel(cellModel) }
    }
        
    public lazy var dataContent: PTFusionContentView = PTFusionContentView()

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupFusionUI(in: contentView)
    }

    required public init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder)
        setupFusionUI(in: contentView)
    }

    public override func prepareForReuse() {
        super.prepareForReuse()
        resetFusionStateForReuse()
    }
}

public extension UICollectionViewCell {
    func cellContentViewCorners(radius: CGFloat = 0, borderWidth: CGFloat = 0, borderColor: UIColor = .clear, capsule: Bool = false) {
        self.contentView.viewCornerRectCorner(radius: radius, borderWidth: borderWidth, borderColor: borderColor, corner: .allCorners, capsule: capsule)
    }
    
    func cellContentViewCornerRectCorners(cornerRadii: CGFloat = 5, borderWidth: CGFloat = 0, borderColor: UIColor = .clear, corner: UIRectCorner = .allCorners, capsule: Bool = false) {
        self.contentView.viewCornerRectCorner(radius: cornerRadii, borderWidth: borderWidth, borderColor: borderColor, corner: corner, capsule: capsule)
    }
}
