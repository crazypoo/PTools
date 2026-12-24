// English: Bounded metrics helpers for the tree picker wheel.
// Español: Helpers acotados de métricas para la rueda del selector jerárquico.
// 中文：树形 Picker 滚轮的有界文字测量与分栏宽度辅助。

import Foundation

@MainActor
internal enum PTTreePickerColumnAllocator {
    static func allocate(preferredWidths: [CGFloat],
                         availableWidth: CGFloat,
                         minimumWidth: CGFloat,
                         spacing: CGFloat) -> [CGFloat] {
        guard !preferredWidths.isEmpty else { return [] }
        let safeSpacing = spacing.isFinite ? max(0, spacing) : 0
        let safeAvailable = availableWidth.isFinite ? max(0, availableWidth) : 0
        let safeMinimum = minimumWidth.isFinite ? max(0, minimumWidth) : 0
        let spacingBudget = safeSpacing * CGFloat(max(0, preferredWidths.count - 1))
        let usableWidth = max(0, safeAvailable - spacingBudget)
        guard usableWidth > 0 else {
            return Array(repeating: 0, count: preferredWidths.count)
        }

        let minimumBudget = safeMinimum * CGFloat(preferredWidths.count)
        if minimumBudget >= usableWidth {
            return equalized(usableWidth, count: preferredWidths.count)
        }

        let preferred = preferredWidths.map { value in
            value.isFinite ? max(safeMinimum, value) : safeMinimum
        }
        let preferredTotal = preferred.reduce(0, +)
        if preferredTotal <= usableWidth {
            let extra = (usableWidth - preferredTotal) / CGFloat(preferred.count)
            return preferred.map { $0 + extra }
        }

        let remaining = usableWidth - minimumBudget
        let weights = preferred.map { max(0, $0 - safeMinimum) }
        let weightTotal = weights.reduce(0, +)
        guard weightTotal > 0 else {
            return equalized(usableWidth, count: preferred.count)
        }
        return weights.map { safeMinimum + remaining * ($0 / weightTotal) }
    }

    private static func equalized(_ width: CGFloat, count: Int) -> [CGFloat] {
        guard count > 0 else { return [] }
        return Array(repeating: width / CGFloat(count), count: count)
    }
}

#if canImport(UIKit)
import UIKit

@MainActor
internal enum PTTreePickerTextMetrics {
    static func preferredWidth(for texts: [String],
                               font: UIFont,
                               horizontalPadding: CGFloat,
                               sampleLimit: Int) -> CGFloat {
        let safeLimit = max(1, sampleLimit)
        let samples = Array(texts.prefix(safeLimit))
        let maximum = samples.reduce(CGFloat(0)) { partial, text in
            let measured = (text as NSString).size(withAttributes: [.font: font]).width
            return max(partial, measured)
        }
        return maximum + max(0, horizontalPadding) * 2
    }

    static func rowHeight(for texts: [String],
                          font: UIFont,
                          width: CGFloat,
                          baseHeight: CGFloat,
                          maximumLines: Int,
                          horizontalPadding: CGFloat,
                          verticalPadding: CGFloat,
                          sampleLimit: Int) -> CGFloat {
        let safeWidth = max(1, width - max(0, horizontalPadding) * 2)
        let safeLines = max(1, maximumLines)
        let safeLimit = max(1, sampleLimit)
        let lineHeight = max(1, font.lineHeight)
        var maximumHeight = lineHeight
        for text in texts.prefix(safeLimit) {
            let label = UILabel(frame: .zero)
            label.font = font
            label.text = text
            label.numberOfLines = safeLines
            label.lineBreakMode = .byCharWrapping
            let measured = label.sizeThatFits(CGSize(width: safeWidth,
                                                     height: .greatestFiniteMagnitude))
            maximumHeight = max(maximumHeight, measured.height)
        }
        let padded = maximumHeight + max(0, verticalPadding) * 2
        return max(baseHeight, padded)
    }

    static func requiresExpansion(text: String,
                                  font: UIFont,
                                  width: CGFloat,
                                  maximumLines: Int,
                                  horizontalPadding: CGFloat,
                                  verticalPadding: CGFloat) -> Bool {
        let safeWidth = max(1, width - max(0, horizontalPadding) * 2)
        let label = UILabel(frame: .zero)
        label.font = font
        label.text = text
        label.numberOfLines = 0
        label.lineBreakMode = .byCharWrapping
        let fullHeight = label.sizeThatFits(CGSize(width: safeWidth,
                                                   height: .greatestFiniteMagnitude)).height
        let limit = max(1, maximumLines)
        let lineHeight = max(1, font.lineHeight)
        let visibleHeight = lineHeight * CGFloat(limit) + max(0, verticalPadding) * 2
        return fullHeight > visibleHeight + 0.5
    }
}
#endif
