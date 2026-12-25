//
//  PTEasySignatureView.swift
//  PooTools_Example
//
//  Created by jax on 2022/10/5.
//  Copyright © 2022 crazypoo. All rights reserved.
//

import UIKit
import SnapKit
#if canImport(PToolsUIFoundation)
import PToolsUIFoundation
#endif
#if SWIFT_PACKAGE
import ptools
#endif

@objcMembers
public class PTSignatureConfig:NSObject {
    public var lineWidth:CGFloat = 1
    public var signNavTitleFont:UIFont = UIFont.appfont(size: 12,bold: true)
    public var signNavTitleColor:UIColor = UIColor.randomColor
    public var signNavDescFont:UIFont = UIFont.appfont(size: 10)
    public var signNavDescColor:UIColor = UIColor.randomColor
    public var signContentTitleFont:UIFont = UIFont.appfont(size: 15,bold: true)
    public var signContentTitleColor:UIColor = UIColor.randomColor
    public var signContentDescFont:UIFont = UIFont.appfont(size: 13)
    public var signContentDescColor:UIColor = UIColor.randomColor
    @MainActor public var infoTitle:String = "PT Sign placeholder".localized()
    @MainActor public var infoDesc:String = "PT Sign font".localized()
    @MainActor public var clearName:String = "PT Button delete".localized()
    public var clearFont:UIFont = .appfont(size: 14)
    public var clearTextColor:UIColor = .randomColor
    @MainActor public var saveName:String = "PT Button save".localized()
    public var saveFont:UIFont = .appfont(size: 14)
    public var saveTextColor:UIColor = .randomColor
    public var navBarColor:UIColor = .randomColor
    public var signViewBackground:UIColor = .randomColor
    public var waterMarkMessage:String = ""
}

public typealias OnSignatureWriteAction = (_ have:Bool) -> Void

class PTEasySignatureView: UIView {
    
    var viewConfig:PTSignatureConfig!
    var minFloat:CGFloat = 0
    var maxFloat:CGFloat = 0
    var previousPoint:CGPoint = .zero
    var currentPointArr:NSMutableArray = NSMutableArray()
    var hasSignatureImg:Bool = false
    var isHaveDraw:Bool = false
    var onSignatureWriteAction:OnSignatureWriteAction?
    var touchForce:CGFloat = 0
    var isSure:Bool = false
    var showMessage:String = ""
    var SignatureImg:UIImage!
    
    var path:UIBezierPath!
    func createPath() -> UIBezierPath {
        let paths = UIBezierPath()
        paths.lineWidth = viewConfig.lineWidth
        paths.lineCapStyle = .round
        paths.lineJoinStyle = .round
        return paths
    }
    
    lazy var infoLabel:UILabel = {
        let view = UILabel()
        view.numberOfLines = 0
        
        var totalAtts:PTRichText = PTRichText("")
        if !self.viewConfig.infoTitle.stringIsEmpty() && self.viewConfig.infoDesc.stringIsEmpty() {
            let textAtt:PTRichText = PTRichText("\(self.viewConfig.infoTitle)",.paragraph(.alignment(.center),.lineSpacing(4.5)),.font(self.viewConfig.signContentTitleFont),.foreground(self.viewConfig.signContentTitleColor))
            totalAtts = textAtt
        } else if self.viewConfig.infoTitle.stringIsEmpty() && !self.viewConfig.infoDesc.stringIsEmpty() {
            let descAtt:PTRichText = PTRichText("\(self.viewConfig.infoDesc)",.paragraph(.alignment(.center)),.font(self.viewConfig.signContentDescFont),.foreground(self.viewConfig.signContentDescColor))
            totalAtts = descAtt
        } else if !self.viewConfig.infoTitle.stringIsEmpty() && !self.viewConfig.infoDesc.stringIsEmpty() {
            let textAtt:PTRichText = PTRichText("\(self.viewConfig.infoTitle)",.paragraph(.alignment(.center),.lineSpacing(4.5)),.font(self.viewConfig.signContentTitleFont),.foreground(self.viewConfig.signContentTitleColor))
            let descAtt:PTRichText = PTRichText("\n\(self.viewConfig.infoDesc)",.paragraph(.alignment(.center)),.font(self.viewConfig.signContentDescFont),.foreground(self.viewConfig.signContentDescColor))
            totalAtts = textAtt + descAtt
        }
        view.attributedText = totalAtts.value
        return view
    }()
    
    init(viewConfig:PTSignatureConfig) {
        self.viewConfig = viewConfig
        super.init(frame: .zero)
        commonInit()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    func midPoint(p0:CGPoint,p1:CGPoint)->CGPoint {
        CGPoint(x: (p0.x + p1.x) / 2, y: (p0.y + p1.y) / 2)
    }
    
    func check3DTouch() -> Bool {
        traitCollection.forceTouchCapability == .available
    }
    
    func commonInit() {
        backgroundColor = viewConfig.signViewBackground

        path = createPath()
        
        let pan = UIPanGestureRecognizer.init { sender in
            if let senderPan = sender as? UIPanGestureRecognizer {
                let currentPoint = senderPan.location(in: self)
                let midPoint = self.midPoint(p0: self.previousPoint, p1: currentPoint)
                self.currentPointArr.add(NSValue(cgPoint: currentPoint))
                self.hasSignatureImg = true
                let viewHeight = self.frame.size.height
                let currentY = currentPoint.y
                switch senderPan.state {
                case .began:
                    self.path.move(to: currentPoint)
                case .changed:
                    self.path.addQuadCurve(to: midPoint, controlPoint: self.previousPoint)
                default:break
                }
                
                if currentY >= 0 && viewHeight >= currentY {
                    if self.maxFloat == 0 && self.minFloat == 0 {
                        self.maxFloat = currentPoint.x
                        self.minFloat = currentPoint.x
                    } else {
                        if currentPoint.x >= self.maxFloat {
                            self.maxFloat = currentPoint.x
                        }
                        
                        if self.minFloat >= currentPoint.x {
                            self.minFloat = currentPoint.x
                        }
                    }
                }
                self.previousPoint = currentPoint
                self.setNeedsDisplay()
                self.isHaveDraw = true
                self.onSignatureWriteAction?(true)
            }
        }
        pan.minimumNumberOfTouches = 1
        pan.maximumNumberOfTouches = 1
        addGestureRecognizer(pan)
        
        addSubview(infoLabel)
        infoLabel.snp.makeConstraints { make in
            make.centerY.centerX.equalToSuperview()
        }
    }
    
    override func draw(_ rect: CGRect) {
        
        if check3DTouch() {
            UIColor(white: 0, alpha: viewConfig.lineWidth * (1 - touchForce)).setStroke()
        } else {
            UIColor.black.setStroke()
        }
        path.stroke()
        
        if !isSure && !isHaveDraw {
            infoLabel.isHidden = false
        } else {
            infoLabel.isHidden = true
            isSure = false
        }
    }
    
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if check3DTouch(), let touche = touches.first {
            touchForce = touche.force
        }
    }
    
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        if check3DTouch(), let touche = touches.first {
            touchForce = touche.force
        }
    }
    
    func clearSign() {
        if currentPointArr.count > 0 {
            currentPointArr.removeAllObjects()
        }
        hasSignatureImg = false
        maxFloat = 0
        minFloat = 0
        isHaveDraw = false
        path = createPath()
        self.setNeedsDisplay()
        onSignatureWriteAction?(false)
    }
    
    func saveSign() {
        if minFloat == 0 && maxFloat == 0 {
            minFloat = 0
            maxFloat = 0
        }
        isSure = true
        self.setNeedsDisplay()
        imageRepresentation()
    }
    
    func scaleToSize(image:UIImage) -> UIImage {
        guard image.size.width.isFinite, image.size.height.isFinite,
              image.size.width > 0,
              frame.size.height.isFinite, frame.size.height > 0,
              image.size.width * frame.size.height <= 16_777_216 else {
            return image
        }
        let rect = CGRect(x: 0, y: 0, width: image.size.width, height: frame.size.height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = PTUIKitSceneResolver.displayScale(for: self)
        format.opaque = false
        let scaledImage = UIGraphicsImageRenderer(size: rect.size, format: format).image { _ in
            image.draw(in: rect)
        }
        self.setNeedsDisplay()
        return scaledImage
    }
    
    func cutImage(image:UIImage) -> UIImage {
        guard let imageRef = image.cgImage,
              image.size.width.isFinite, image.size.height.isFinite,
              image.size.width > 0, image.size.height > 0 else {
            return image
        }

        let sourceBounds = CGRect(origin: .zero, size: image.size)
        let requestedRect: CGRect
        if minFloat == 0 && maxFloat == 0 {
            requestedRect = sourceBounds
        } else {
            requestedRect = CGRect(x: minFloat - 3,
                                   y: 0,
                                   width: maxFloat - minFloat + 6,
                                   height: min(frame.size.height, image.size.height))
        }
        let clippedRect = requestedRect.intersection(sourceBounds)
        guard !clippedRect.isNull, !clippedRect.isEmpty else {
            return image
        }

        let imageScale = image.scale.isFinite && image.scale > 0 ? image.scale : 1
        let pixelRect = CGRect(x: clippedRect.minX * imageScale,
                               y: clippedRect.minY * imageScale,
                               width: clippedRect.width * imageScale,
                               height: clippedRect.height * imageScale).integral
        guard pixelRect.width > 0, pixelRect.height > 0,
              let cropped = imageRef.cropping(to: pixelRect) else {
            return image
        }
        let img = UIImage(cgImage: cropped, scale: imageScale, orientation: image.imageOrientation)
        let lastImage = addText(image: img, text: showMessage)
        self.setNeedsDisplay()
        return lastImage
    }
    
    func addText(image:UIImage,text:String) -> UIImage {
        let imageW = image.size.width
        let imageH = image.size.height
        guard imageW.isFinite, imageH.isFinite, imageW > 0, imageH > 0,
              imageW * imageH <= 16_777_216 else {
            return image
        }
        let textFont = viewConfig.signContentTitleFont
        let sizeToFit = text.nsString.boundingRect(with: CGSize(width: 128, height: 30),options: NSStringDrawingOptions.usesLineFragmentOrigin,attributes: [NSAttributedString.Key.font:textFont], context: nil).size

        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale.isFinite && image.scale > 0 ? image.scale : 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
            image.draw(in: CGRect(x: 0, y: 0, width: imageW, height: imageH))
            text.nsString.draw(in: CGRect(x: (imageW - sizeToFit.width) / 2,
                                          y: (imageH - sizeToFit.height) / 2,
                                          width: sizeToFit.width,
                                          height: sizeToFit.height),
                               withAttributes: [NSAttributedString.Key.font:textFont])
        }
    }

    func imageRepresentation() {
        guard bounds.width.isFinite, bounds.height.isFinite,
              bounds.width > 0, bounds.height > 0,
              bounds.width * bounds.height <= 16_777_216 else {
            SignatureImg = UIImage()
            return
        }

        let format = UIGraphicsImageRendererFormat()
        format.scale = PTUIKitSceneResolver.displayScale(for: self)
        format.opaque = false
        var images = UIGraphicsImageRenderer(bounds: bounds, format: format).image { context in
            layer.render(in: context.cgContext)
        }
        images = PTImageBlackToTransparent.imageBlackToTransparent(image: images) ?? UIImage()
        
        if showMessage.stringIsEmpty() {
            SignatureImg = scaleToSize(image: images)
        } else {
            let img = cutImage(image: images)
            SignatureImg = scaleToSize(image: img)
        }
    }
}
