// English: Bounded metrics helpers for the tree picker wheel.
// Español: Helpers acotados de métricas para la rueda del selector jerárquico.
// 中文：树形 Picker 滚轮的有界文字测量与分栏宽度辅助。

import Foundation

// English: Hashable, finite metric identity for TreePicker layout caching.
// Español: Identidad Hashable y finita para la caché de layout de TreePicker.
// 中文：TreePicker 布局缓存使用的 Hashable、有界数值身份。
internal struct PTTreePickerMetricsKey: Hashable {
    let width: Int64
    let visibleHeight: Int64
    let fontPointSize: Int64
    let rowHeight: Int64
    let minimumColumnWidth: Int64
    let columnSpacing: Int64
    let horizontalInset: Int64
    let textHorizontalPadding: Int64
    let textVerticalPadding: Int64
    let maximumRowHeight: Int64
    let fontName: String
    let overflowPolicy: String
    let maximumLines: Int
    let sampleLimit: Int
    let contentSizeCategory: String
    let layoutDirection: String
    let textKey: String

    static func quantized(_ value: CGFloat) -> Int64 {
        guard value.isFinite else { return value.sign == .minus ? .min : .max }
        let scaled = value * 100
        guard scaled.isFinite else { return value.sign == .minus ? .min : .max }
        if scaled >= CGFloat(Int64.max) { return .max }
        if scaled <= CGFloat(Int64.min) { return .min }
        return Int64(scaled.rounded(.towardZero))
    }
}

@MainActor
internal enum PTTreePickerColumnAllocator {
    static func allocate(preferredWidths: [CGFloat],
                         availableWidth: CGFloat,
                         minimumWidth: CGFloat,
                         spacing: CGFloat) -> [CGFloat] {
        guard !preferredWidths.isEmpty else { return [] }
        let safeSpacing = spacing.isFinite ? min(max(0, spacing), 1_000_000) : 0
        let safeAvailable = availableWidth.isFinite ? min(max(0, availableWidth), 1_000_000) : 0
        let safeMinimum = minimumWidth.isFinite ? min(max(0, minimumWidth), 1_000_000) : 0
        let spacingProduct = safeSpacing * CGFloat(max(0, preferredWidths.count - 1))
        let spacingBudget = spacingProduct.isFinite ? min(spacingProduct, safeAvailable) : safeAvailable
        let usableWidth = max(0, safeAvailable - spacingBudget)
        guard usableWidth > 0 else {
            return Array(repeating: 0, count: preferredWidths.count)
        }

        let minimumBudget = safeMinimum * CGFloat(preferredWidths.count)
        if !minimumBudget.isFinite || minimumBudget >= usableWidth {
            return fitToBudget(equalized(usableWidth, count: preferredWidths.count), budget: usableWidth)
        }

        let preferred = preferredWidths.map { value in
            value.isFinite ? min(max(safeMinimum, value), 1_000_000) : safeMinimum
        }
        var preferredTotal: CGFloat = 0
        for value in preferred {
            preferredTotal += value
            if !preferredTotal.isFinite {
                preferredTotal = .greatestFiniteMagnitude
                break
            }
        }
        if preferredTotal <= usableWidth {
            let extra = (usableWidth - preferredTotal) / CGFloat(preferred.count)
            return fitToBudget(preferred.map { $0 + extra }, budget: usableWidth)
        }

        let remaining = usableWidth - minimumBudget
        let weights = preferred.map { max(0, $0 - safeMinimum) }
        let weightTotal = weights.reduce(0, +)
        guard weightTotal.isFinite, weightTotal > 0 else {
            return fitToBudget(equalized(usableWidth, count: preferred.count), budget: usableWidth)
        }
        return fitToBudget(weights.map { safeMinimum + remaining * ($0 / weightTotal) }, budget: usableWidth)
    }

    private static func equalized(_ width: CGFloat, count: Int) -> [CGFloat] {
        guard count > 0 else { return [] }
        return Array(repeating: width / CGFloat(count), count: count)
    }

    private static func fitToBudget(_ widths: [CGFloat], budget: CGFloat) -> [CGFloat] {
        guard !widths.isEmpty, budget.isFinite, budget >= 0 else { return widths.map { _ in 0 } }
        var result = widths.map { value in
            value.isFinite ? max(0, value) : 0
        }
        let total = result.reduce(CGFloat.zero, +)
        guard total.isFinite else { return equalized(budget, count: result.count) }
        let correction = budget - total
        guard correction.isFinite else { return equalized(budget, count: result.count) }
        let last = result.count - 1
        result[last] = max(0, result[last] + correction)
        return result
    }
}

#if canImport(UIKit)
import UIKit

@MainActor
internal enum PTTreePickerTextMetrics {
    private static func safePadding(_ value: CGFloat) -> CGFloat {
        value.isFinite ? min(max(0, value), 1_000_000) : 0
    }

    static func preferredWidth(for texts: [String],
                               font: UIFont,
                               horizontalPadding: CGFloat,
                               sampleLimit: Int) -> CGFloat {
        let safeLimit = max(1, sampleLimit)
        let samples = Array(texts.prefix(safeLimit))
        let maximum = samples.reduce(CGFloat(0)) { partial, text in
            let measured = (text as NSString).size(withAttributes: [.font: font]).width
            return measured.isFinite ? min(max(partial, measured), 1_000_000) : partial
        }
        return min(1_000_000, maximum + safePadding(horizontalPadding) * 2)
    }

    static func rowHeight(for texts: [String],
                          font: UIFont,
                          width: CGFloat,
                          baseHeight: CGFloat,
                          maximumLines: Int,
                          horizontalPadding: CGFloat,
                          verticalPadding: CGFloat,
                          sampleLimit: Int) -> CGFloat {
        let safeWidth = max(1, width.isFinite ? width - safePadding(horizontalPadding) * 2 : 1)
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
        let padded = maximumHeight + safePadding(verticalPadding) * 2
        guard padded.isFinite else { return max(1, baseHeight) }
        return max(baseHeight.isFinite ? baseHeight : 1, min(padded, 1_000_000))
    }

    static func requiresExpansion(text: String,
                                  font: UIFont,
                                  width: CGFloat,
                                  maximumLines: Int,
                                  horizontalPadding: CGFloat,
                                  verticalPadding: CGFloat,
                                  availableHeight: CGFloat? = nil) -> Bool {
        let safeWidth = max(1, width.isFinite ? width - safePadding(horizontalPadding) * 2 : 1)
        let label = UILabel(frame: .zero)
        label.font = font
        label.text = text
        label.numberOfLines = 0
        label.lineBreakMode = .byCharWrapping
        let fullHeight = label.sizeThatFits(CGSize(width: safeWidth,
                                                   height: .greatestFiniteMagnitude)).height
        let limit = max(1, maximumLines)
        let lineHeight = max(1, font.lineHeight)
        let configuredHeight = lineHeight * CGFloat(limit) + safePadding(verticalPadding) * 2
        let visibleHeight = if let availableHeight, availableHeight.isFinite, availableHeight > 0 {
            min(configuredHeight, availableHeight)
        } else {
            configuredHeight
        }
        return fullHeight > visibleHeight + 0.5
    }
}
#endif
