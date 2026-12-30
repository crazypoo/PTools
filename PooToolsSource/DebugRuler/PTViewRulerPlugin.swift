//
//  PTViewRulerPlugin.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 7/6/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import UIKit
#if SWIFT_PACKAGE
import ptools
#endif
import SnapKit
#if canImport(PToolsUIFoundation)
import PToolsUIFoundation
#endif

@MainActor
open class PTViewRulerPlugin: NSObject {
    public static let share = PTViewRulerPlugin.init()
    
    fileprivate lazy var rulerView:PTRulerInfoView = {
        let view = PTRulerInfoView()
        return  view
    }()
    
    public var showed:Bool = false

    public enum Unit: String, Sendable {
        case points
        case pixels
    }

    /// Points are the default UIKit unit; pixels are opt-in and use the
    /// attached Scene's screen scale rather than UIScreen.main.
    public var unit: Unit = .points {
        didSet { rulerView.unit = unit }
    }
    
    public override init() {
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(closePlugin(nofiti:)), name: NSNotification.Name(kPTClosePluginNotification), object: nil)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }
        
    @objc func closePlugin(nofiti:Notification) {
        showed = false
        hide()
    }
    
    public func show() {
        guard let scene = PTSceneContext.activeWindow()?.windowScene else { return }
        show(in: scene)
    }

    // English: Present the ruler in the caller's scene instead of the process-wide fallback window.
    // Español: Presenta la regla en la escena del llamador en lugar de usar la ventana global del proceso.
    // 中文：在调用方所在场景显示标尺，不再依赖进程级兜底窗口。
    public func show(in scene: UIWindowScene) {
        guard let window = PTSceneContext.activeWindow(in: scene) else { return }
        rulerView.hide()
        rulerView.unit = unit
        window.addSubview(rulerView)
        rulerView.attach(to: window)
        rulerView.show()
        showed = true
    }
    
    public func hide() {
        if showed {
            rulerView.hide()
        }
        showed = false
    }
}

fileprivate class PTVisualInfoController:UIView {
    
    var closeBlock:((UIButton,PTVisualInfoController) -> Void)?

    public lazy var infoLabel:UILabel = {
        let view = UILabel()
        view.font = .appfont(size: 16)
        view.numberOfLines = 0
        return view
    }()
    
    private lazy var closeBtn:UIButton = {
        let view = UIButton(type: .custom)
        view.setImage("❌".emojiToImage(emojiFont: .appfont(size: 20)), for: .normal)
        view.addActionHandlers { sender in
            self.closeBlock?(sender,self)
        }
        return view
    }()

    public override init(frame: CGRect) {
        super.init(frame: frame)
        initUI()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    func initUI() {
        isUserInteractionEnabled = true
        backgroundColor = UIColor(dynamicProvider: { traitCollection in
            if traitCollection.userInterfaceStyle == .light {
                return .white
            } else {
                return .black
            }
        })
        
        self.addSubviews([self.closeBtn,self.infoLabel])

        Task { @MainActor  in
            self.viewCorner(radius: CGFloat.SizeFrom750(x: 8),borderWidth: 1,borderColor: UIColor.hex("#999999",alpha:0.2))
        }
    }
    
    public override func layoutSubviews() {
        super.layoutSubviews()
        PTGCDManager.shared.delayOnMain(time: 0.1) {
            self.closeBtn.snp.makeConstraints { make in
                make.size.equalTo(CGFloat.SizeFrom750(x: 44))
                make.centerY.equalToSuperview()
                make.right.equalToSuperview().inset(10)
            }
            self.infoLabel.snp.makeConstraints { make in
                make.left.top.bottom.equalToSuperview().inset(5)
                make.right.equalTo(self.closeBtn.snp.left).offset(-10)
            }
        }
    }
}

fileprivate class PTRulerInfoView:UIView {

    private weak var hostWindow: UIWindow?
    // English: Keep the drag position separate from layout recalculation so the ruler does not snap back to center.
    // Español: Mantén la posición arrastrada separada del recálculo del layout para que la regla no vuelva al centro.
    // 中文：将拖动位置与布局重算分开保存，避免标尺被重新吸回屏幕中心。
    private var rulerCenter: CGPoint?
    private var hasCustomPosition = false
    private var isAttachedToHostWindow = false
    private var dragStartCenter: CGPoint?
    var unit: PTViewRulerPlugin.Unit = .points {
        didSet { setNeedsLayout() }
    }
    private var screenScale: CGFloat = 1
    
    let viewPointSize:CGFloat = 62
    
    fileprivate lazy var topImage:UIImageView = {
        let view = UIImageView()
        view.contentMode = .scaleAspectFit
        view.image = "⬇️".emojiToImage(emojiFont: .appfont(size: 6))
        return view
    }()
    
    fileprivate lazy var imageView : UIImageView = {
        let view = UIImageView()
        view.isUserInteractionEnabled = true
        
        let pan = UIPanGestureRecognizer { [weak self] sender in
            guard let self, let pans = sender as? UIPanGestureRecognizer else { return }

            switch pans.state {
            case .began:
                self.dragStartCenter = self.imageView.center
            case .changed:
                // English: Use the ruler container as the coordinate space because the image view moves while dragging.
                // Español: Usa el contenedor de la regla como espacio de coordenadas porque la imagen se mueve al arrastrar.
                // 中文：使用标尺容器作为坐标空间，因为拖动过程中交叉点本身会移动。
                let startCenter = self.dragStartCenter ?? self.imageView.center
                let translation = pans.translation(in: self)
                let proposedCenter = CGPoint(x: startCenter.x + translation.x,
                                             y: startCenter.y + translation.y)
                self.hasCustomPosition = true
                self.rulerCenter = self.clampedCenter(proposedCenter)
                self.updateGeometry()
            case .ended, .cancelled, .failed:
                self.dragStartCenter = nil
            default:
                break
            }
        }
        view.addGestureRecognizer(pan)
        
        view.addSubviews([self.topImage])
        self.topImage.snp.makeConstraints { make in
            make.top.equalToSuperview()
            make.bottom.equalTo(view.snp.centerY)
            make.width.equalTo(self.topImage.snp.height)
            make.centerX.equalToSuperview()
        }
        
        return view
    }()
    
    fileprivate lazy var horizontalLine : UIView = {
        let view = UIView()
        view.backgroundColor = .red
        return view
    }()

    fileprivate lazy var verticalLine : UIView = {
        let view = UIView()
        view.backgroundColor = .red
        return view
    }()
    
    fileprivate lazy var leftLabel : UILabel = {
        let view = UILabel()
        view.textColor = .red
        view.font = .appfont(size: 12)
        view.text = "0.0"
        return view
    }()
    
    fileprivate lazy var rightLabel : UILabel = {
        let view = UILabel()
        view.textColor = .red
        view.font = .appfont(size: 12)
        view.text = "0.0"
        return view
    }()
    
    fileprivate lazy var topLabel : UILabel = {
        let view = UILabel()
        view.textColor = .red
        view.font = .appfont(size: 12)
        view.text = "0.0"
        return view
    }()
    
    fileprivate lazy var bottomLabel : UILabel = {
        let view = UILabel()
        view.textColor = .red
        view.font = .appfont(size: 12)
        view.text = "0.0"
        return view
    }()
        
    fileprivate lazy var visualController:PTVisualInfoController = {
        let inset = CGFloat.SizeFrom750(x: 30)
        let height = CGFloat.SizeFrom750(x: 100)
        let infoWindowFrame = CGRect(x: inset,
                                     y: max(0, bounds.height - height - inset),
                                     width: max(1, bounds.width - 2 * inset),
                                     height: height)

        let view = PTVisualInfoController(frame: infoWindowFrame)
        view.closeBlock = { sender , pickerInfo in
            NotificationCenter.default.post(name: NSNotification.Name(kPTClosePluginNotification), object: nil, userInfo: nil)
        }
        return view
    }()
    
    init() {
        super.init(frame: .zero)
        backgroundColor = .clear
        layer.zPosition = CGFloat(Float.greatestFiniteMagnitude)
        
        imageView.frame = CGRect.zero
        self.horizontalLine.frame = .zero
        self.verticalLine.frame = .zero
        addSubviews([imageView, horizontalLine, verticalLine])
        bringSubviewToFront(imageView)
        
        addSubviews([leftLabel, topLabel, rightLabel, bottomLabel])
        updateGeometry()
        visualController.isHidden = true
        
        NotificationCenter.default.addObserver(self, selector: #selector(closePlugin(nofiti:)), name: NSNotification.Name(kPTClosePluginNotification), object: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // English: Attach both ruler surfaces to the same scene-owned window before showing them.
    // Español: Conecta ambas superficies de la regla a la ventana de la escena antes de mostrarlas.
    // 中文：显示前将标尺的两个界面都挂载到同一个场景窗口。
    func attach(to window: UIWindow) {
        hostWindow = window
        frame = window.bounds
        screenScale = max(1, window.windowScene?.screen.scale ?? 1)
        autoresizingMask = [.flexibleWidth, .flexibleHeight]
        updateGeometry()

        if visualController.superview !== window {
            visualController.removeFromSuperview()
            window.addSubview(visualController)
        }
        isAttachedToHostWindow = true
        configInfoLabelText()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateGeometry()
    }

    // English: Recalculate frame-based ruler geometry after a scene or window size changes.
    // Español: Recalcula la geometría basada en frames cuando cambia el tamaño de la escena o la ventana.
    // 中文：场景或窗口尺寸变化后重新计算基于 frame 的标尺布局。
    private func updateGeometry() {
        guard bounds.width > 0, bounds.height > 0 else { return }

        let defaultCenter = CGPoint(x: bounds.midX, y: bounds.midY)
        let requestedCenter = hasCustomPosition ? (rulerCenter ?? defaultCenter) : defaultCenter
        let center = clampedCenter(requestedCenter)
        rulerCenter = center
        let centerX = center.x
        let centerY = center.y

        // English: Refresh coordinate values before measuring and positioning the labels.
        // Español: Actualiza los valores de coordenadas antes de medir y colocar las etiquetas.
        // 中文：在测量和布局标签之前，先刷新交叉点的坐标值。
        leftLabel.text = valueString(centerX)
        rightLabel.text = valueString(bounds.width - centerX)
        topLabel.text = valueString(centerY)
        bottomLabel.text = valueString(bounds.height - centerY)

        imageView.frame = CGRect(x: centerX - viewPointSize / 2,
                                 y: centerY - viewPointSize / 2,
                                 width: viewPointSize,
                                 height: viewPointSize)
        horizontalLine.frame = CGRect(x: 0, y: centerY - 0.25, width: bounds.width, height: 0.5)
        verticalLine.frame = CGRect(x: centerX - 0.25, y: 0, width: 0.5, height: bounds.height)

        leftLabel.sizeToFit()
        topLabel.sizeToFit()
        rightLabel.sizeToFit()
        bottomLabel.sizeToFit()
        leftLabel.frame = CGRect(x: centerX / 2,
                                 y: centerY - leftLabel.frame.height,
                                 width: leftLabel.frame.width,
                                 height: leftLabel.frame.height)
        topLabel.frame = CGRect(x: centerX - topLabel.frame.width,
                                y: centerY / 2,
                                width: topLabel.frame.width,
                                height: topLabel.frame.height)
        rightLabel.frame = CGRect(x: centerX + (bounds.width - centerX) / 2,
                                  y: centerY - rightLabel.frame.height,
                                  width: rightLabel.frame.width,
                                  height: rightLabel.frame.height)
        bottomLabel.frame = CGRect(x: centerX - bottomLabel.frame.width,
                                   y: centerY + (bounds.height - centerY) / 2,
                                   width: bottomLabel.frame.width,
                                   height: bottomLabel.frame.height)

        if isAttachedToHostWindow {
            configInfoLabelText()
        }
    }

    // English: Keep the draggable marker inside the ruler surface while preserving its last valid position.
    // Español: Mantén el marcador arrastrable dentro de la superficie de la regla y conserva su última posición válida.
    // 中文：将可拖动交叉点限制在标尺范围内，同时保留上一次有效位置。
    private func clampedCenter(_ center: CGPoint) -> CGPoint {
        func clampedCoordinate(_ value: CGFloat, length: CGFloat) -> CGFloat {
            guard length > 0 else { return 0 }
            let halfSize = viewPointSize / 2
            guard length >= viewPointSize else { return length / 2 }
            return min(max(value, halfSize), length - halfSize)
        }

        return CGPoint(x: clampedCoordinate(center.x, length: bounds.width),
                       y: clampedCoordinate(center.y, length: bounds.height))
    }

    private func valueString(_ value: CGFloat) -> String {
        let converted = unit == .pixels ? value * screenScale : value
        return String(format: "%.1f", converted)
    }
    
    func configInfoLabelText() {
        let unitName = unit == .pixels ? "px" : "pt"
        let stringInfo = String(format: "PT Ruler".localized(), topLabel.text ?? "0", leftLabel.text ?? "0", bottomLabel.text ?? "0", rightLabel.text ?? "0") + " (\(unitName))"
        let textWidth = max(1, bounds.width - 60 - CGFloat.SizeFrom750(x: 44) - 20 - 5)
        let height = UIView.sizeFor(string: stringInfo, font: .appfont(size: 16), width: textWidth).height
        var base = CGFloat.SizeFrom750(x: 100)
        if height > base {
            base = height
        }
        visualController.infoLabel.text = stringInfo
        let bottomInset = hostWindow?.safeAreaInsets.bottom ?? 0
        visualController.snp.remakeConstraints { make in
            make.left.right.equalToSuperview().inset(30)
            make.bottom.equalToSuperview().inset(bottomInset)
            make.height.equalTo(base)
        }
    }
    
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        if CGRectContainsPoint(imageView.frame, point) {
            return true
        }
        return false
    }
    
    @objc func closePlugin(nofiti:Notification) {
        hide()
    }

    func show() {
        visualController.isHidden = false
        isHidden = false
    }
    
    func hide() {
        visualController.isHidden = true
        isHidden = true
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }
}
