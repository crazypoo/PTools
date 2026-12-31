//
//  PTScrollingPageControl.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 22/11/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import UIKit
#if canImport(PToolsCore)
import PToolsCore
#endif
#if SWIFT_PACKAGE
import ptools
#endif

public typealias ScrollingPageControlBlock = (_ sender: PTScrollingPageControl) -> Void

@objcMembers
@MainActor
open class PTScrollingPageControl: PTBasePageControl {
        
    // MARK: - Internal Visual State
    
    /// 外圈专用的颜色。如果不设置(nil)，则默认跟随 activeTint
    open var ringTint: UIColor? {
        didSet { updateAppearance() }
    }

    /// 内部用于驱动 UI 滚动的视觉进度
    private var visualProgress: CGFloat = 0 {
        didSet {
            guard oldValue != visualProgress else { return }
            layoutFor(visualProgress)
        }
    }
    
    // MARK: - 独有外观属性
    
    open var ringRadius: CGFloat = 10 {
        didSet {
            guard ringRadius.isFinite, ringRadius >= 0 else {
                ringRadius = oldValue
                return
            }
            updateLayout()
            invalidateIntrinsicContentSize()
        }
    }
    
    fileprivate var ringDiameter: CGFloat {
        let diameter = ringRadius * 2
        return diameter.isFinite ? min(max(0, diameter), 1_000_000) : 0
    }

    private var safeIndicatorDiameter: CGFloat {
        let diameter = indicatorDiameter
        return diameter.isFinite ? min(max(0, diameter), 1_000_000) : 0
    }
    
    fileprivate var inactiveLayersContainer: CALayer = {
        let layer = CALayer()
        layer.backgroundColor = UIColor.clear.cgColor
        layer.actions = ["bounds": NSNull(), "frame": NSNull(), "position": NSNull()]
        return layer
    }()
    
    fileprivate var activeLayersContainer: CALayer = {
        let layer = CALayer()
        layer.backgroundColor = UIColor.clear.cgColor
        layer.actions = ["bounds": NSNull(), "frame": NSNull(), "position": NSNull()]
        return layer
    }()
    
    fileprivate lazy var ringLayer: CALayer = { [unowned self] in
        let layer = CALayer()
        layer.backgroundColor = UIColor.clear.cgColor
        layer.borderWidth = 1
        layer.actions = ["bounds": NSNull(), "frame": NSNull(), "position": NSNull()]
        return layer
    }()
    
    fileprivate lazy var inactiveLayerMask: CAShapeLayer = {
        let layer = CAShapeLayer()
        layer.fillRule = .evenOdd
        layer.actions = ["bounds": NSNull(), "frame": NSNull(), "position": NSNull()]
        return layer
    }()
    
    fileprivate lazy var activeLayerMask: CAShapeLayer = {
        let layer = CAShapeLayer()
        layer.actions = ["bounds": NSNull(), "frame": NSNull(), "position": NSNull()]
        return layer
    }()
    
    override open var progressAnimationDuration: CFTimeInterval { 0.35 }
    
    // MARK: - 重写基类模板方法
    
    override open func commonInit() {
        indicatorPadding = 10 // 重写基类默认 padding
        indicatorRadius = 5   // 重写基类默认 radius
        
        layer.addSublayer(inactiveLayersContainer)
        layer.addSublayer(activeLayersContainer)
        layer.addSublayer(ringLayer)
        inactiveLayersContainer.mask = inactiveLayerMask
        activeLayersContainer.mask = activeLayerMask
    }
    
    override open func updateAppearance() {
        ringLayer.borderColor = (ringTint ?? activeTint).cgColor
        activeLayersContainer.sublayers?.forEach { $0.backgroundColor = activeTint.cgColor }
        inactiveLayersContainer.sublayers?.forEach { $0.backgroundColor = inactiveTint.cgColor }
    }
    
    override open func updateNumberOfPages(_ count: Int) {
        let safeCount = min(max(0, count), Self.maximumRenderablePageCount)
        guard safeCount != inactiveLayersContainer.sublayers?.count else { return }
        
        inactiveLayersContainer.sublayers?.forEach { $0.removeFromSuperlayer() }
        activeLayersContainer.sublayers?.forEach { $0.removeFromSuperlayer() }
        
        var inactivePageIndicatorLayers = [CALayer]()
        var activePageIndicatorLayers = [CALayer]()
        
        for _ in 0..<safeCount {
            let inactiveLayer = CALayer()
            inactiveLayer.backgroundColor = inactiveTint.cgColor
            inactiveLayersContainer.addSublayer(inactiveLayer)
            inactivePageIndicatorLayers.append(inactiveLayer)
            
            let activeLayer = CALayer()
            activeLayer.backgroundColor = activeTint.cgColor
            activeLayersContainer.addSublayer(activeLayer)
            activePageIndicatorLayers.append(activeLayer)
        }
        
        updateLayout()
        invalidateIntrinsicContentSize()
    }
    
    override open func updateProgress(_ safeProgress: CGFloat) {
        visualProgress = safeProgress
    }
    
    override open func updateLayout() {
        if let layers = self.inactiveLayersContainer.sublayers {
            self.layoutPageIndicators(layers, container: self.inactiveLayersContainer)
        }
        if let layers = self.activeLayersContainer.sublayers {
            self.layoutPageIndicators(layers, container: self.activeLayersContainer)
        }
        
        self.inactiveLayerMask.frame = self.inactiveLayersContainer.bounds
        self.activeLayerMask.frame = self.activeLayersContainer.bounds
        
        self.centerRingLayer()
        self.layoutFor(visualProgress) // 刷新滚动位置
    }
    
    // MARK: - Layout (核心滚动逻辑)
    
    fileprivate func maskPath(_ size: CGSize, progress: CGFloat, inverted: Bool) -> CGPath {
        let safeHeight = size.height.isFinite ? max(0, size.height) : 0
        let safeWidth = size.width.isFinite ? max(0, size.width) : 0
        guard safeHeight > 0, safeWidth.isFinite else { return UIBezierPath().cgPath }
        let safeProgress = progress.isFinite
            ? max(0, min(progress, CGFloat(max(0, pageCount - 1))))
            : 0
        let step = safeIndicatorDiameter + indicatorPadding
        guard step.isFinite else { return UIBezierPath().cgPath }
        let offset = safeProgress * step
        guard offset.isFinite else { return UIBezierPath().cgPath }
        let offsetFromCenter = offset - (ringRadius - indicatorRadius)
        let circleRect = CGRect(x: offsetFromCenter, y: 0, width: safeHeight, height: safeHeight)
        let circlePath = UIBezierPath(roundedRect: circleRect, cornerRadius: safeHeight / 2)
        
        if inverted {
            let path = UIBezierPath(rect: CGRect(x: 0, y: 0, width: safeWidth, height: safeHeight))
            path.append(circlePath)
            return path.cgPath
        } else {
            return circlePath.cgPath
        }
    }
    
    fileprivate func layoutFor(_ progress: CGFloat) {
        guard pageCount > 0,
              bounds.width.isFinite,
              bounds.height.isFinite else { return }
        
        let safeProgress = progress.isFinite
            ? max(0, min(progress, CGFloat(pageCount - 1)))
            : 0
        let step = safeIndicatorDiameter + indicatorPadding
        guard step.isFinite else { return }
        let offsetFromCenter = safeProgress * step
        guard offsetFromCenter.isFinite else { return }
        
        // 动态计算传送带需要偏移的 X 距离
        let xOffset = bounds.size.width / 2 - indicatorRadius - offsetFromCenter
        let yOffset = max(0, (bounds.size.height - ringDiameter) / 2)
        guard xOffset.isFinite, yOffset.isFinite else { return }
        
        inactiveLayersContainer.frame.origin = CGPoint(x: xOffset, y: yOffset)
        activeLayersContainer.frame.origin = CGPoint(x: xOffset, y: yOffset)
        
        inactiveLayerMask.path = maskPath(inactiveLayerMask.bounds.size, progress: progress, inverted: true)
        activeLayerMask.path = maskPath(activeLayerMask.bounds.size, progress: progress, inverted: false)
    }
    
    fileprivate func centerRingLayer() {
        ringLayer.cornerRadius = ringRadius
        guard bounds.width.isFinite, bounds.height.isFinite else { return }
        let frame = CGRect(x: (bounds.width - ringDiameter) / 2,
                           y: (bounds.height - ringDiameter) / 2,
                           width: ringDiameter,
                           height: ringDiameter)
        guard frame.origin.x.isFinite, frame.origin.y.isFinite else { return }
        ringLayer.frame = frame
    }
    
    fileprivate func layoutPageIndicators(_ layers: [CALayer], container: CALayer) {
        let diameter = safeIndicatorDiameter
        let padding = indicatorPadding.isFinite ? max(0, indicatorPadding) : 0
        guard diameter.isFinite, padding.isFinite else { return }
        var layerFrame = CGRect(x: 0, y: (ringDiameter - diameter) / 2, width: diameter, height: diameter)
        
        layers.forEach { layer in
            layer.cornerRadius = indicatorRadius
            layer.frame = layerFrame
            layerFrame.origin.x += diameter + padding
        }
        layerFrame.origin.x -= padding
        guard layerFrame.origin.x.isFinite else { return }
        
        container.bounds = CGRect(x: 0, y: 0, width: layerFrame.origin.x, height: ringDiameter)
    }
    
    override open var intrinsicContentSize: CGSize {
        sizeThatFits(CGSize.zero)
    }
    
    override open func sizeThatFits(_ size: CGSize) -> CGSize {
        let count = max(0, pageCount)
        let diameter = safeIndicatorDiameter
        let padding = indicatorPadding.isFinite ? max(0, indicatorPadding) : 0
        let width = CGFloat(count) * diameter + CGFloat(max(0, count - 1)) * padding
        guard width.isFinite else { return CGSize(width: 0, height: ringDiameter) }
        return CGSize(width: width,
                      height: ringDiameter)
    }
    
    // MARK: - 🚀 Interaction (Tap to Page)
    
    override open func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        guard let touch = touches.first, pageCount > 1 else { return }
        
        let location = touch.location(in: self)
        // 针对带滚动的特殊组件，使用原生函数将触控坐标转换到滚动容器内部
        let pointInContainer = self.layer.convert(location, to: inactiveLayersContainer)
        
        let unitWidth = safeIndicatorDiameter + indicatorPadding
        guard pointInContainer.x.isFinite,
              unitWidth.isFinite,
              unitWidth > 0,
              let target = Self.safeRoundedPage(pointInContainer.x / unitWidth) else { return }
        var targetPage = target
        targetPage = max(0, min(targetPage, pageCount - 1))
        
        if targetPage != currentPage {
            PTFeedbackCenter.shared.emit(.selectionChanged)

            // 🚀 触发！启用动画引擎平滑滚动到指定页
            setProgress(CGFloat(targetPage), animated: true)
            self.sendActions(for: .valueChanged)
        }
    }
    
}

public extension PTScrollingPageControl {
    @objc func addPageControlAction(handler: @escaping ScrollingPageControlBlock) {
        self.addActionHandler(for: .valueChanged, handler: handler)
    }
}
