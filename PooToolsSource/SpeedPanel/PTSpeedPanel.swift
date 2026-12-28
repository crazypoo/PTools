//
//  PTSpeedPanel.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 12/10/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import UIKit

// English: Import the umbrella Core target explicitly for standalone SwiftPM builds.
// Español: Importa explícitamente el target Core para las compilaciones SwiftPM independientes.
// 中文：独立 SwiftPM 编译时，显式导入 Core 聚合 target。
#if SWIFT_PACKAGE
import ptools
#endif

public typealias PTPanelDetailTask = (_ speed:CGFloat)->Void

public class PTSpeedPanelConfig:NSObject {
    // 最大速度
    open var maxValue:CGFloat = 100
    // 刻度线数量
    open var numberOfTicks = 8
    // 刻度颜色
    open var ticksColor:UIColor = .white
    // 刻度颜色
    open var ticksLableFont:UIFont = .appfont(size: 16)
    // 刻度颜色
    open var ticksLableColor:UIColor = .white
    // 进度颜色
    open var progressColor:UIColor = .randomColor
    // 进度底部颜色
    open var progressBackgroundColor:UIColor = .lightGray
}

@MainActor
@objcMembers
public class PTSpeedPanel: UIView {
    open var callBack:PTPanelDetailTask? = nil

    fileprivate var viewConfig: PTSpeedPanelConfig = PTSpeedPanelConfig()
    // The timer is owned by the main actor so callbacks never transfer Timer across isolation domains.
    // El temporizador pertenece al actor principal para que los callbacks nunca transfieran Timer entre dominios de aislamiento.
    // 定时器由主 actor 持有，避免回调在隔离域之间传递 Timer。
    private var animationTimer: Timer?
    private var animationDirection: CGFloat = 1
    private var hasStartedAnimation = false
    private var tickLabels: [UILabel] = []
    
    // 当前速度
    fileprivate var currentSpeed: CGFloat = 0

    // 仪表盘半径
    fileprivate var panelRadius:CGFloat {
        get {
            bounds.size.width / 2
        }
    }
    
    // 仪表盘图层
    let panelLayer = CAShapeLayer()
    let panelLayerBackground = CAShapeLayer()
    
    // 刻度线图层
    let tickLayer = CAShapeLayer()

    public init(viewConfig:PTSpeedPanelConfig) {
        super.init(frame: .zero)
        self.viewConfig = viewConfig
    }
    
    override init(frame: CGRect) {
        super.init(frame: frame)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    public override func layoutSubviews() {
        super.layoutSubviews()
        sanitizeConfiguration()
        createGaugeLayer()
        createGaugeLayerBackground()
        createTickLayer()
        if panelLayerBackground.superlayer !== layer {
            layer.addSublayer(panelLayerBackground)
        }
        if panelLayer.superlayer !== layer {
            layer.addSublayer(panelLayer)
        }
        if tickLayer.superlayer !== layer {
            layer.addSublayer(tickLayer)
        }
        if window != nil, !hasStartedAnimation {
            hasStartedAnimation = true
            animationStart()
        }
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            animationTimer?.invalidate()
            animationTimer = nil
            hasStartedAnimation = false
        } else if !hasStartedAnimation {
            setNeedsLayout()
        }
    }

    private func sanitizeConfiguration() {
        if !viewConfig.maxValue.isFinite || viewConfig.maxValue <= 0 {
            viewConfig.maxValue = 100
        }
        viewConfig.numberOfTicks = min(max(viewConfig.numberOfTicks, 1), 128)
        if !viewConfig.ticksLableFont.pointSize.isFinite || viewConfig.ticksLableFont.pointSize <= 0 {
            viewConfig.ticksLableFont = .systemFont(ofSize: 16)
        }
    }
    
    // 创建仪表盘图层
    fileprivate func createGaugeLayer() {
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let startAngle = -CGFloat.pi / 2
        let endAngle = startAngle + 2 * CGFloat.pi

        let path = UIBezierPath(arcCenter: center, radius: max(0, panelRadius), startAngle: startAngle, endAngle: endAngle, clockwise: true)
        
        panelLayer.path = path.cgPath
        panelLayer.strokeColor = viewConfig.progressColor.cgColor
        panelLayer.fillColor = UIColor.clear.cgColor
        panelLayer.lineWidth = 20
        panelLayer.lineCap = .round
    }
    
    fileprivate func createGaugeLayerBackground() {
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let startAngle = -CGFloat.pi / 2
        let endAngle = startAngle + 2 * CGFloat.pi
        
        let path = UIBezierPath(arcCenter: center, radius: max(0, panelRadius), startAngle: startAngle, endAngle: endAngle, clockwise: true)
        
        panelLayerBackground.path = path.cgPath
        panelLayerBackground.strokeColor = viewConfig.progressBackgroundColor.cgColor
        panelLayerBackground.fillColor = UIColor.clear.cgColor
        panelLayerBackground.lineWidth = 20
        panelLayerBackground.lineCap = .round
    }
    
    // 创建刻度线图层
    fileprivate func createTickLayer() {
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let tickRadius = panelRadius
        let tickPath = UIBezierPath()

        if tickLabels.count != viewConfig.numberOfTicks {
            tickLabels.forEach { $0.removeFromSuperview() }
            tickLabels = (0..<viewConfig.numberOfTicks).map { _ in
                let label = UILabel(frame: .zero)
                label.textAlignment = .center
                addSubview(label)
                return label
            }
        }

        for i in 0..<viewConfig.numberOfTicks {
            let tickAngle = -CGFloat.pi / 2 + CGFloat(i) * (2 * CGFloat.pi / CGFloat(viewConfig.numberOfTicks))
            let startPoint = CGPoint(x: center.x + tickRadius * sin(tickAngle), y: center.y + tickRadius * cos(tickAngle))
            let endPoint = CGPoint(x: center.x + (tickRadius - 20) * sin(tickAngle), y: center.y + (tickRadius - 20) * cos(tickAngle))
            tickPath.move(to: startPoint)
            tickPath.addLine(to: endPoint)

            let labelSize: CGFloat = 30
            let labelCenter = CGPoint(x: center.x + (tickRadius - 40) * cos(tickAngle), y: center.y + (tickRadius - 40) * sin(tickAngle))
            let label = tickLabels[i]
            label.frame = CGRect(x: labelCenter.x - labelSize / 2, y: labelCenter.y - labelSize / 2, width: labelSize, height: labelSize)
            label.font = self.viewConfig.ticksLableFont
            label.textColor = self.viewConfig.ticksLableColor
            let tickValue = viewConfig.maxValue / CGFloat(viewConfig.numberOfTicks) * CGFloat(i)
            // Do not bridge an unbounded CGFloat through Int: CGFloat can hold
            // values outside Int's representable range on 64-bit platforms.
            label.text = tickValue.isFinite
                ? String(format: "%.0f", Double(tickValue))
                : "0"
        }
        
        tickLayer.path = tickPath.cgPath
        tickLayer.strokeColor = viewConfig.ticksColor.cgColor
        tickLayer.lineWidth = 2
    }
        
    // 更新仪表盘
    fileprivate func updatePanel() {
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let startAngle = -CGFloat.pi / 2
        let progress = min(max(currentSpeed / viewConfig.maxValue, 0), 1)
        let endAngle = startAngle + 2 * CGFloat.pi * progress
        let path = UIBezierPath(arcCenter: center,
                                radius: max(0, panelRadius),
                                startAngle: startAngle,
                                endAngle: endAngle,
                                clockwise: true)
        panelLayer.path = path.cgPath
    }

    fileprivate func animationStart() {
        animationTimer?.invalidate()
        animationDirection = 1
        currentSpeed = 0
        updateSpeed(speed: currentSpeed)
        scheduleAnimationTimer()
    }
    
    fileprivate func animationEnd() {
        animationDirection = -1
        scheduleAnimationTimer()
    }

    private func scheduleAnimationTimer() {
        guard animationTimer == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 60.0,
                          target: self,
                          selector: #selector(animationTick(_:)),
                          userInfo: nil,
                          repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        animationTimer = timer
    }

    @objc private func animationTick(_ timer: Timer) {
        let step = max(viewConfig.maxValue / 60, 0.5)
        currentSpeed += step * animationDirection
        if animationDirection > 0, currentSpeed >= viewConfig.maxValue {
            currentSpeed = viewConfig.maxValue
            updateSpeed(speed: currentSpeed)
            animationEnd()
            return
        }
        if animationDirection < 0, currentSpeed <= 0 {
            currentSpeed = 0
            updateSpeed(speed: currentSpeed)
            animationTimer?.invalidate()
            animationTimer = nil
            return
        }
        updateSpeed(speed: currentSpeed)
    }
    
    // 更新速度
    public func updateSpeed(speed: CGFloat) {
        let safeSpeed = speed.isFinite ? min(max(speed, 0), viewConfig.maxValue) : 0
        currentSpeed = safeSpeed
        updatePanel()
        callBack?(currentSpeed)
    }
}
