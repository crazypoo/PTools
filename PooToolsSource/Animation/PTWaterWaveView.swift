//
//  PTWaterWaveView.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 25/2/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import UIKit

private final class PTWaterWaveDisplayLinkProxy: NSObject {
    weak var owner: PTWaterWaveView?

    @MainActor @objc func tick(_ link: CADisplayLink) {
        guard let owner else {
            link.invalidate()
            return
        }
        owner.getCurrentWave()
    }
}

@objcMembers
public class PTWaterWaveView: UIView {

    private var displayLink: CADisplayLink?
    private lazy var displayLinkProxy: PTWaterWaveDisplayLinkProxy = {
        let proxy = PTWaterWaveDisplayLinkProxy()
        proxy.owner = self
        return proxy
    }()
    
    lazy var shapeLayer1 : CAShapeLayer = {
        let sLayer = CAShapeLayer()
        return sLayer
    }()
    
    lazy var shapeLayer2 : CAShapeLayer = {
        let sLayer = CAShapeLayer()
        return sLayer
    }()
    
    lazy var gradientLayer1 : CAGradientLayer = {
        let gLayer = CAGradientLayer()
        gLayer.frame = self.bounds
        gLayer.locations = [0,1]
        gLayer.startPoint = CGPoint(x: 0, y: 0)
        gLayer.endPoint = CGPoint(x: 1, y: 0)
        gLayer.colors = [self.startColor.cgColor,self.endColor.cgColor]
        return gLayer
    }()
    
    lazy var gradientLayer2 : CAGradientLayer = {
        let gLayer = CAGradientLayer()
        gLayer.frame = self.bounds
        gLayer.locations = [0,1]
        gLayer.startPoint = CGPoint(x: 0, y: 0)
        gLayer.endPoint = CGPoint(x: 1, y: 0)
        gLayer.colors = [self.startColor.cgColor,self.endColor.cgColor]
        return gLayer
    }()
    
    private var startColor:UIColor = .randomColor
    private var endColor:UIColor = .randomColor
    
    open var waveWidth:CGFloat = 0
    open var waveheight:CGFloat = 10
    //MARK: 波浪的顏色
    ///波浪的顏色
    open var waveColor:UIColor = .white
    //MARK: 速度
    ///速度
    open var waveSpeed:CGFloat = 2.5
    //MARK: 波浪的X軸移位
    ///波浪的X軸移位
    open var waveOffsetX:CGFloat = 0
    open var wavePointY:CGFloat = 208
    //MARK: 振幅
    ///振幅
    open var waveAmplitude:CGFloat = 10
    //MARK: 週期
    ///週期
    open var waveCycle:CGFloat = 0

    public init(startColor:UIColor,
                endColor:UIColor) {
        super.init(frame: CGRectZero)
        self.startColor = startColor
        self.endColor = endColor
        backgroundColor = UIColor.hex("0xedf0f4",alpha: 0.1)
        layer.masksToBounds = true
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(reduceMotionStatusDidChange),
                                               name: UIAccessibility.reduceMotionStatusDidChangeNotification,
                                               object: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    public override func layoutSubviews() {
        super.layoutSubviews()
        configParam()
        starWave()
    }

    // English: Keeps the decorative wave static when Reduce Motion is enabled.
    // Español: Mantiene la ola decorativa estática cuando Reducir movimiento está activado.
    // 中文：开启“减弱动态效果”时让装饰波浪保持静态。
    @objc private func reduceMotionStatusDidChange() {
        updateWaveMotion()
    }

    private func updateWaveMotion() {
        ensureWaveLayers()
        stopDisplayLink()
        if UIAccessibility.isReduceMotionEnabled {
            changeFirstWaveLayerPath()
            changeSecondWaveLayerPath()
            return
        }
        guard window != nil, waveWidth.isFinite, waveWidth > 0 else { return }
        let link = CADisplayLink(target: displayLinkProxy,
                                 selector: #selector(PTWaterWaveDisplayLinkProxy.tick(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            stopDisplayLink()
        } else {
            updateWaveMotion()
        }
    }

    public override func willMove(toWindow newWindow: UIWindow?) {
        if newWindow == nil { stopDisplayLink() }
        super.willMove(toWindow: newWindow)
    }
    
    func configParam() {
        if !waveWidth.isFinite || waveWidth <= 0 {
            waveWidth = frame.size.width
        }
        guard waveWidth.isFinite, waveWidth > 0 else { return }

        if !waveCycle.isFinite || waveCycle <= 0 {
            waveCycle = 1.29 * .pi / waveWidth
        }
    }
    
    func changeFirstWaveLayerPath() {
        guard waveWidth.isFinite, waveWidth > 0 else { return }
        let path = CGMutablePath()
        var y = wavePointY
        path.move(to: CGPoint(x: 0, y: y))
        
        for x in stride(from: 0, to: waveWidth, by: 0.1) {
            y = waveAmplitude * 1.6 * sin((250 / waveWidth) * (x * .pi / 180) - waveOffsetX * .pi / 270) + wavePointY
            path.addLine(to: CGPoint(x: x, y: y))
        }
        
        path.addLine(to: CGPoint(x: waveWidth, y: 0))
        path.addLine(to: CGPoint(x: 0, y: 0))
        path.closeSubpath()
        shapeLayer1.path = path
    }
    
    func changeSecondWaveLayerPath() {
        guard waveWidth.isFinite, waveWidth > 0 else { return }
        let path = CGMutablePath()
        var y = wavePointY
        path.move(to: CGPoint(x: 0, y: y))
        
        for x in stride(from: 0, to: waveWidth, by: 0.1) {
            y = waveAmplitude * 1.6 * sin((250 / waveWidth) * (x * .pi / 180) - waveOffsetX * .pi / 180) + wavePointY
            path.addLine(to: CGPoint(x: x, y: y))
        }
        
        path.addLine(to: CGPoint(x: waveWidth, y: 0))
        path.addLine(to: CGPoint(x: 0, y: 0))
        path.closeSubpath()
        shapeLayer2.path = path
    }
    
    func getCurrentWave() {
        guard waveWidth.isFinite, waveWidth > 0 else {
            stopDisplayLink()
            return
        }
        waveOffsetX += waveSpeed
        changeFirstWaveLayerPath()
        changeSecondWaveLayerPath()
        if gradientLayer1.superlayer !== layer {
            layer.addSublayer(gradientLayer1)
        }
        gradientLayer1.mask = shapeLayer1
        if gradientLayer2.superlayer !== layer {
            layer.addSublayer(gradientLayer2)
        }
        gradientLayer2.mask = shapeLayer2
    }
    
    func starWave() {
        ensureWaveLayers()
        updateWaveMotion()
    }

    // English: Installs each wave layer once before changing paths or display-link state.
    // Español: Instala cada capa de onda una sola vez antes de cambiar rutas o el estado del display link.
    // 中文：在修改路径或 DisplayLink 状态前，确保每个波浪图层只安装一次。
    private func ensureWaveLayers() {
        if shapeLayer1.superlayer !== layer {
            layer.addSublayer(shapeLayer1)
        }
        if shapeLayer2.superlayer !== layer {
            layer.addSublayer(shapeLayer2)
        }
        if gradientLayer1.superlayer !== layer {
            layer.addSublayer(gradientLayer1)
        }
        if gradientLayer2.superlayer !== layer {
            layer.addSublayer(gradientLayer2)
        }
    }

    private func stopDisplayLink() {
        displayLink?.invalidate()
        displayLink = nil
    }

    deinit {
        // English: didMoveToWindow invalidates the display link before the view leaves its window, so deinit stays actor-safe.
        // Español: didMoveToWindow invalida el display link antes de que la vista salga de su ventana, manteniendo deinit seguro para el actor.
        // 中文：视图离开窗口时由 didMoveToWindow 负责失效 DisplayLink，使 deinit 保持并发隔离安全。
        NotificationCenter.default.removeObserver(self,
                                                   name: UIAccessibility.reduceMotionStatusDidChangeNotification,
                                                   object: nil)
    }
}
