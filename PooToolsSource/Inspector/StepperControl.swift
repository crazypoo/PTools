//  PooTools_Example
//
//  Created by 邓杰豪 on 10/13/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit

final class StepperControl: BaseFormControl {
    private static let valueLimit = 1_000_000.0

    private static func normalizedRange(_ range: ClosedRange<Double>) -> ClosedRange<Double> {
        let lower = range.lowerBound.isFinite
            ? min(valueLimit, max(-valueLimit, range.lowerBound))
            : -valueLimit
        let upper = range.upperBound.isFinite
            ? min(valueLimit, max(-valueLimit, range.upperBound))
            : valueLimit
        return min(lower, upper)...max(lower, upper)
    }

    // MARK: - Properties

    override var isEnabled: Bool {
        didSet {
            stepperControl.isEnabled = isEnabled
            stepperControl.isHidden = !isEnabled
            updateState()
        }
    }

    var value: Double {
        get {
            stepperControl.value
        }
        set {
            let boundedValue = newValue.isFinite
                ? min(stepperControl.maximumValue, max(stepperControl.minimumValue, newValue))
                : stepperControl.minimumValue
            stepperControl.value = boundedValue
            updateCounterLabel()
        }
    }

    var range: ClosedRange<Double> {
        get {
            stepperControl.minimumValue...stepperControl.maximumValue
        }
        set {
            let safeRange = Self.normalizedRange(newValue)
            stepperControl.minimumValue = safeRange.lowerBound
            stepperControl.maximumValue = safeRange.upperBound
            value = stepperControl.value
        }
    }

    var stepValue: Double {
        get {
            stepperControl.stepValue
        }
        set {
            stepperControl.stepValue = newValue.isFinite && newValue > 0
                ? min(Self.valueLimit, newValue)
                : 1
        }
    }

    let isDecimalValue: Bool

    // MARK: - Components

    private lazy var stepperControl = UIStepper().then {
        $0.addTarget(self, action: #selector(step), for: .valueChanged)
    }

    private lazy var counterLabel = UILabel(
        .font(titleLabel.font!.withTraits(.traitMonoSpace)),
        .huggingPriority(.required, for: .horizontal)
    )

    // MARK: - Init

    init(title: String?, value: Double, range: ClosedRange<Double>, stepValue: Double, isDecimalValue: Bool) {
        self.isDecimalValue = isDecimalValue

        super.init(title: title)

        let safeRange = Self.normalizedRange(range)
        stepperControl.maximumValue = safeRange.upperBound
        stepperControl.minimumValue = safeRange.lowerBound
        self.stepValue = stepValue
        self.value = value
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func setup() {
        super.setup()

        updateState()
        contentView.addArrangedSubviews(counterLabel, stepperControl)
    }

    @objc
    func step() {
        updateCounterLabel()

        sendActions(for: .valueChanged)
    }

    private func updateCounterLabel() {
        counterLabel.text = stepperControl.value.toString()
    }

    private func updateState() {
        stepperControl.alpha = isEnabled ? 1 : 0.5
        counterLabel.textColor = isEnabled ? colorStyle.textColor : colorStyle.secondaryTextColor
    }
}
