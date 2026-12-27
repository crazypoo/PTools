//
//  PTVideoEditorToolsSlider.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 13/12/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import UIKit
#if canImport(PToolsCore)
import PToolsCore
#endif
#if SWIFT_PACKAGE
import ptools
#endif

class PTVideoEditorToolsSlider: UIControl {

    // MARK: Constants

    enum Constants {
        static let height: CGFloat = 34.0
        static let trackerInnerCircleHeight: CGFloat = 16.0
        static let trackerOutterCircleHeight: CGFloat = 32.0
        static let trackerHorizontalMargin: CGFloat = 1.0
        static let indicatorHeight: CGFloat = 4.0

        @MainActor static let backgroundColor: CGColor = UIColor.background.cgColor
        static let trackOutterCircleBackgroundColor = #colorLiteral(red: 0.8470588235, green: 0.8470588235, blue: 0.8470588235, alpha: 1).cgColor
        @MainActor static let trackerInnerCircleBackgroundColor = UIColor.foreground.cgColor
        static let indicatorsBackgroundColor = #colorLiteral(red: 0.8470588235, green: 0.8470588235, blue: 0.8470588235, alpha: 1).cgColor

        static let currentValueFont: UIFont = .systemFont(ofSize: 15.0, weight: .medium)
    }

    // MARK: Inner Types

    enum Range {
        case linear(min: Double, max: Double)
        case stepped(values: [Double])

        var values: [Double] {
            switch self {
            case .linear(let min, let max):
                return [min, max]

            case .stepped(let values):
                return values
            }
        }
    }
    
    // MARK: Public Properties

    var isContinuous: Bool = true

    var isDragging: Bool = false
    
    var value: Double = .zero

    var range: Range = .linear(min: 0.0, max: 1.0) {
        didSet { setNeedsDisplay() }
    }

    override var frame: CGRect {
        didSet {
            updateTrackerLayerFrames()
        }
    }

    // MARK: Private Properties

    private var xPosition: CGFloat = Constants.trackerHorizontalMargin {
        didSet {
            updateTrackerLayerFrames()
        }
    }

    var internalValue: Double = .zero

    private var hapticFeedbackLayers: [CALayer] = []

    private lazy var backgroundLayer: CALayer = makeBackgroundLayer()
    private lazy var trackerInnerCircleLayer: CALayer = makeTrackerInnerCircleLayer()
    private lazy var trackerOutterCircleLayer: CALayer = makeTrackerOutterCircleLayer()
    private lazy var currentValueLabel: UILabel = makeCurrentValueLabel()
    private lazy var valuesStackView: UIStackView = makeValuesStackView()
    
    // MARK: Init
    
    public init() {
        super.init(frame: .zero)
        PTGCDManager.shared.delayOnMain(time: 0.1) {
            self.internalValue = self.value
            self.xPosition = self.xPosition(forValue: self.value)
        }
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    public override func layoutSubviews() {
        super.layoutSubviews()
        
        layer.addSublayer(backgroundLayer)
        layer.addSublayer(trackerOutterCircleLayer)
        trackerOutterCircleLayer.addSublayer(trackerInnerCircleLayer)

        addSubviews([currentValueLabel,valuesStackView])

        xPosition = xPosition(forValue: value)
        
        positionValues()
        positionHapticIndicators()
    }
    
    public override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        isDragging = true
        return true
    }
    
    public override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        xPosition = cappedXLocation(for: touch)
        return true
    }
    
    public override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
        if let touch = touch {
            xPosition = cappedXLocation(for: touch)
            internalValue = value(forXPosition: xPosition)
        }

        value = internalValue

        isDragging = false
    }

}

// MARK: Bindings

fileprivate extension PTVideoEditorToolsSlider {
    func generateHapticFeedbackIfNeeded(for value: Double) {
        if range.values.contains(value) {
            PTFeedbackCenter.shared.emit(.toggle)
        }
    }
}

// MARK: Helpers

fileprivate extension PTVideoEditorToolsSlider {
    func cappedXLocation(for touch: UITouch) -> CGFloat {
        let location = touch.location(in: self)
        let x = location.x - Constants.trackerOutterCircleHeight / 2
        let horizontalMargin: CGFloat = 1.0
        let minValue: CGFloat = horizontalMargin
        let maxValue = bounds.width - 2 * Constants.trackerOutterCircleHeight / 2 - horizontalMargin
        let cappedX = min(max(x, minValue), maxValue)

        return cappedX
    }

    func value(forXPosition xPosition: CGFloat) -> Double {
        switch range {
        case .linear(let min, let max):
            return value(forXPosition: xPosition, between: min, and: max)
        case .stepped(let values):
            return value(forXPosition: xPosition, in: values)
        }
    }

    func value(forXPosition xPosition: CGFloat,
               between min: Double,
               and max: Double) -> Double {
        let scaledPosition = xPosition - Constants.trackerHorizontalMargin
        let width = bounds.width - Constants.trackerOutterCircleHeight - 2 * Constants.trackerHorizontalMargin
        guard width.isFinite, width > 0,
              min.isFinite, max.isFinite, max >= min else { return min.isFinite ? min : 0 }
        let progress = Swift.min(Swift.max(scaledPosition / width, 0), 1)
        return Double(progress) * (max - min) + min
    }

    func value(forXPosition xPosition: CGFloat,
               in values: [Double]) -> Double {
        let values = values.filter(\.isFinite)
        guard values.count >= 2 else { return values.first ?? 0 }
        let width = bounds.width - Constants.trackerOutterCircleHeight - 2 * Constants.trackerHorizontalMargin
        guard width.isFinite, width > 0 else { return values[0] }
        let progress = min(max(xPosition / width, 0), 1)
        guard progress < 1 else { return values[values.count - 1] }
        let step = CGFloat(1) / CGFloat(values.count - 1)
        let rawIndex = floor(progress / step)
        guard rawIndex.isFinite else { return values[0] }
        let index = min(max(Int(rawIndex), 0), values.count - 2)
        let lower = values[index]
        let upper = values[index + 1]
        let localProgress = min(max((progress - CGFloat(index) * step) / step, 0), 1)
        return lower + (upper - lower) * Double(localProgress)
    }

    func xPosition(forValue value: Double) -> CGFloat {
        switch range {
        case .linear(let min, let max):
            return xPosition(forValue: value, between: min, and: max)
        case .stepped(let values):
            return xPosition(forValue: value, in: values)
        }
    }

    func xPosition(forValue value: Double,
                   between min: Double,
                   and max: Double) -> CGFloat {
        let width = bounds.width - Constants.trackerOutterCircleHeight - 2 * Constants.trackerHorizontalMargin
        guard width.isFinite, width > 0,
              min.isFinite, max.isFinite, max > min else {
            return Constants.trackerHorizontalMargin
        }
        let safeValue = value.isFinite ? value : min
        let progress = Swift.min(Swift.max((safeValue - min) / (max - min), 0), 1)
        return CGFloat(progress) * width + Constants.trackerHorizontalMargin
    }

    func xPosition(forValue value: Double,
                   in values: [Double]) -> CGFloat {
        let values = values.filter(\.isFinite)
        guard values.count >= 2 else { return Constants.trackerHorizontalMargin }
        let width = bounds.width - Constants.trackerOutterCircleHeight - 2 * Constants.trackerHorizontalMargin
        guard width.isFinite, width > 0 else { return Constants.trackerHorizontalMargin }
        let segment = width / CGFloat(values.count - 1)
        guard segment.isFinite, segment > 0 else { return Constants.trackerHorizontalMargin }
        let safeValue = value.isFinite ? value : values[0]

        if let index = values.firstIndex(of: safeValue) {
            return Constants.trackerHorizontalMargin + CGFloat(index) * segment
        }

        let insertion = values.firstIndex(where: { $0 > safeValue }) ?? values.count - 1
        let index = min(max(insertion - 1, 0), values.count - 2)
        let lower = values[index]
        let upper = values[index + 1]
        let localProgress = upper > lower
            ? min(max((safeValue - lower) / (upper - lower), 0), 1)
            : 0
        return Constants.trackerHorizontalMargin
            + (CGFloat(index) + CGFloat(localProgress)) * segment
    }

    func formattedString(forValue value: Double) -> String {
        if value < 1.0 {
            return String(format: "%.2fx", value)
        } else if value < 10.0 {
            return String(format: "%.1fx", value)
        } else {
            return String(format: "%.0fx", value)
        }
    }
}

// MARK: UI

fileprivate extension PTVideoEditorToolsSlider {
    func positionValues() {
        range.values
            .map(makeValueLabel(for:))
            .forEach(addSubview)
    }

    func positionHapticIndicators() {
        range.values
            .map(makeHapticIndicatorLayer(for:))
            .forEach(backgroundLayer.addSublayer)
    }

    func updateTrackerLayerFrames() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)

        let newOrigin = CGPoint(x: xPosition,y: (bounds.height - trackerOutterCircleLayer.frame.width) / 2)
        
        trackerOutterCircleLayer.frame = CGRect(origin: newOrigin, size: trackerOutterCircleLayer.frame.size)
        var frame = trackerOutterCircleLayer.frame
        frame.origin.y -= 40
        frame.origin.x -= (100.0 - frame.size.width) / 2
        frame.size.width = 100.0
        currentValueLabel.frame = frame
        CATransaction.commit()
    }
    
    func makeBackgroundLayer() -> CALayer {
        let layer = CALayer()
        let height = Constants.height
        layer.frame = CGRect(x: 0,y: (bounds.height - height) / 2,width: bounds.width,height: height)
        layer.backgroundColor = Constants.backgroundColor
        layer.cornerRadius = height / 2
        return layer
    }
    
    func makeTrackerInnerCircleLayer() -> CALayer {
        let layer = CALayer()
        let side: CGFloat = Constants.trackerInnerCircleHeight
        layer.frame = CGRect(x: (Constants.trackerOutterCircleHeight - side) / 2,y: (Constants.trackerOutterCircleHeight - side) / 2,width: side,height: side)
        layer.backgroundColor = Constants.trackerInnerCircleBackgroundColor
        layer.cornerRadius = side / 2
        return layer
    }

    func makeTrackerOutterCircleLayer() -> CALayer {
        let layer = CALayer()
        let side: CGFloat = Constants.trackerOutterCircleHeight
        layer.frame = CGRect(x: 0 - side / 2,y: (bounds.height - side) / 2,width: side,height: side)
        layer.backgroundColor = Constants.trackOutterCircleBackgroundColor
        layer.cornerRadius = side / 2
        return layer
    }

    func makeCurrentValueLabel() -> UILabel {
        let label = UILabel()
        label.font = Constants.currentValueFont
        label.textColor = .foreground
        label.textAlignment = .center
        return label
    }

    func makeValuesStackView() -> UIStackView {
        let stack = UIStackView(arrangedSubviews: [])
        stack.axis = .horizontal
        stack.distribution = .fillEqually
        stack.frame = CGRect(x: Constants.trackerOutterCircleHeight / 2,y: bounds.midY + Constants.height / 2,width: bounds.width - Constants.trackerOutterCircleHeight,height: 34.0)
        return stack
    }

    func makeHapticIndicatorLayer(for value: Double) -> CALayer {
        let layer = CALayer()
        let y = (Constants.height - Constants.indicatorHeight) / 2
        let x = xPosition(forValue: value) + Constants.trackerOutterCircleHeight / 2 - Constants.indicatorHeight / 2
        layer.frame = CGRect(x: x,y: y,width: Constants.indicatorHeight,height: Constants.indicatorHeight)
        layer.cornerRadius = Constants.indicatorHeight / 2
        layer.backgroundColor = Constants.indicatorsBackgroundColor
        return layer
    }

    func makeValueLabel(for value: Double) -> UILabel {
        let label = UILabel()
        if value < 1.0 {
            label.text = String(format: "%.2fx", value)
        } else {
            label.text = String(format: "%.0fx", value)
        }

        label.textAlignment = .center
        label.font = .systemFont(ofSize: 11.0)

        label.sizeToFit()

        let y = bounds.midY + Constants.height / 2
        let x = xPosition(forValue: value) + (Constants.trackerOutterCircleHeight - label.frame.width) / 2
        label.frame = CGRect(x: x,y: y,width: label.frame.width,height: 34.0)

        return label
    }
}
