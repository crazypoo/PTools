//
//  PTTabBarLayoutEngine.swift
//  PooTools
//
// English: Keep tab-bar width calculations pure and safe before UIKit layout is complete.
// Español: Mantiene puras y seguras las mediciones de ancho antes de completar el layout de UIKit.
// 中文：将 TabBar 宽度计算保持为纯逻辑，并安全处理 UIKit 尚未完成布局的阶段。
//

import UIKit

@MainActor
enum PTTabBarLayoutEngine {
    /// Resolve the horizontal bar from the owning host, not device family.
    /// Reserve the configured floating gap without reducing the usable row below its minimum.
    struct HorizontalMetrics: Equatable {
        let containerHeight: CGFloat
        let surfaceHeight: CGFloat
        let floatingGap: CGFloat
        let classicSafeArea: CGFloat
    }

    static func horizontalMetrics(safeBottom: CGFloat, appearance: PTTabBarLayoutAppearance,
                                  minimumRowHeight: CGFloat = 49) -> HorizontalMetrics {
        let safe = safeBottom.isFinite ? max(0, safeBottom) : 0
        let row = minimumRowHeight.isFinite ? max(44, minimumRowHeight) : 49
        let configuredGap = appearance.tab26BottomSpacing.isFinite ? max(0, appearance.tab26BottomSpacing) : 0
        let gap = appearance.tab26Mode ? configuredGap : 0
        let total = row + max(safe, gap)
        return .init(containerHeight: total, surfaceHeight: total - gap,
                     floatingGap: gap, classicSafeArea: appearance.tab26Mode ? 0 : safe)
    }

    static func validSpacing(_ value: CGFloat) -> CGFloat { value.isFinite ? max(0, value) : 0 }

    struct SideInsets: Equatable {
        let left: CGFloat
        let right: CGFloat
        var total: CGFloat { left + right }
    }

    static func sideInsets(width: CGFloat, safeLeft: CGFloat, safeRight: CGFloat,
                           preferred: CGFloat, required: CGFloat,
                           allowsCompression: Bool) -> SideInsets {
        let desired = validSpacing(preferred)
        guard width.isFinite, width > 0 else { return .init(left: desired, right: desired) }
        let left = min(width, validSpacing(safeLeft))
        let right = min(width - left, validSpacing(safeRight))
        let remaining = width - left - right
        let margin = allowsCompression
            ? min(desired, max(0, (remaining - validSpacing(required)) / 2))
            : min(desired, remaining / 2)
        return .init(left: left + margin, right: right + margin)
    }

    /// On externally constrained standalone bars, protect the actual row
    /// before reserving a floating gap, safe-bottom padding or content spacing.
    struct RowInsets: Equatable {
        let floatingGap: CGFloat
        let top: CGFloat
        let bottom: CGFloat
    }

    static func rowInsets(height: CGFloat, metrics: HorizontalMetrics,
                          appearance: PTTabBarLayoutAppearance,
                          hasGlassContainer: Bool, touchTarget: CGFloat) -> RowInsets {
        let height = validSpacing(height)
        let minimum = min(height, validSpacing(touchTarget))
        let reserve = max(0, height - minimum)
        let floating = min(reserve, metrics.floatingGap)
        let safe = min(max(0, reserve - floating), metrics.classicSafeArea)
        let availablePadding = max(0, reserve - floating - safe)
        let top = validSpacing(appearance.tabTopSpacing)
        let bottom = validSpacing(appearance.tabBottomSpacing)
        let scale = top + bottom > 0 ? min(1, availablePadding / (top + bottom)) : 1
        return .init(floatingGap: floating, top: top * scale,
                     bottom: safe + bottom * scale + (hasGlassContainer ? 0 : floating))
    }

    /// One coordinate-space result for the outer surface and its usable item row.
    /// Insets in RowInsets are relative to the selected parent (glass or root).
    struct RendererGeometry: Equatable {
        let surface: CGRect
        let row: CGRect
        let dynamicSurface: CGRect
        let dynamicRowHeight: CGFloat
    }

    static func rendererGeometry(size: CGSize, sides: SideInsets, dynamicSides: SideInsets,
                                 rowInsets: RowInsets, hasGlassContainer: Bool,
                                 vertical: Bool, classicSafeArea: CGFloat,
                                 touchTarget: CGFloat, menuTop: CGFloat) -> RendererGeometry {
        let width = validSpacing(size.width)
        let height = validSpacing(size.height)
        if vertical {
            let rect = CGRect(x: 0, y: 0, width: width, height: height)
            return .init(surface: rect, row: rect, dynamicSurface: .zero, dynamicRowHeight: 0)
        }
        let surfaceHeight = max(0, height - rowInsets.floatingGap)
        let surface = CGRect(x: sides.left, y: 0, width: max(0, width - sides.total), height: surfaceHeight)
        let rowBottom = max(0, (hasGlassContainer ? surfaceHeight : height) - rowInsets.bottom)
        let top = min(rowBottom, rowInsets.top)
        let row = CGRect(x: surface.minX, y: top, width: surface.width, height: max(0, rowBottom - top))
        let safe = min(validSpacing(classicSafeArea), max(0, surfaceHeight - validSpacing(touchTarget)))
        let dynamicBottom = max(0, surfaceHeight - safe)
        let dynamicTop = menuTop.isFinite ? min(0, menuTop) : 0
        let dynamic = CGRect(x: dynamicSides.left, y: dynamicTop,
                             width: max(0, width - dynamicSides.total), height: dynamicBottom - dynamicTop)
        return .init(surface: surface, row: row, dynamicSurface: dynamic, dynamicRowHeight: dynamicBottom)
    }

    struct DynamicFrames: Equatable {
        let bar: CGRect
        let action: CGRect
        let row: CGRect
        let menu: CGRect
    }

    static func dynamicFrames(size: CGSize, rowHeight: CGFloat, menuHeight: CGFloat,
                              hasAction: Bool, trailing: Bool, rtl: Bool) -> DynamicFrames {
        let width = validSpacing(size.width)
        let fullHeight = validSpacing(size.height)
        let height = min(fullHeight, validSpacing(rowHeight))
        let actionSize = min(height, width)
        let separated = hasAction && trailing
        let barWidth = max(0, width - (separated ? actionSize + 8 : 0))
        let totalHeight = min(fullHeight, height + validSpacing(menuHeight))
        let bar = CGRect(x: separated && rtl ? width - barWidth : 0, y: fullHeight - totalHeight,
                         width: barWidth, height: totalHeight)
        let action = hasAction ? CGRect(x: separated ? (rtl ? 0 : width - actionSize) : (width - actionSize) / 2,
            y: separated ? fullHeight - height : max(0, fullHeight - height - actionSize / 2),
            width: actionSize, height: actionSize) : .zero
        return .init(bar: bar, action: action,
                     row: CGRect(x: 0, y: totalHeight - height, width: barWidth, height: height),
                     menu: CGRect(x: 0, y: 0, width: barWidth, height: totalHeight - height))
    }

    /// Shared axis capacity: all real items remain reachable. A centered action
    /// reserves equal space on both sides in the standard renderer; scrolling
    /// needs only the sum of the actual group lengths.
    struct AxisCapacity: Equatable {
        let viewport: CGFloat
        let itemLength: CGFloat
        let centerLength: CGFloat
        let leadingCount: Int
        let trailingCount: Int
        var requiredLength: CGFloat { CGFloat(leadingCount + trailingCount) * itemLength + centerLength }
        var centeredRequiredLength: CGFloat {
            centerLength > 0 ? CGFloat(max(leadingCount, trailingCount) * 2) * itemLength + centerLength : requiredLength
        }
        var requiresScroll: Bool { viewport > 0 && centeredRequiredLength > viewport + 0.5 }
        var contentLength: CGFloat { max(viewport, requiredLength) }
    }

    static func axisCapacity(viewport: CGFloat, touchTarget: CGFloat, center: CGFloat,
                             leading: Int, trailing: Int) -> AxisCapacity {
        .init(viewport: validSpacing(viewport), itemLength: max(44, validSpacing(touchTarget)),
              centerLength: validSpacing(center), leadingCount: max(0, leading), trailingCount: max(0, trailing))
    }

    /// Keep an accessory inside the local safe rectangle. A keyboard only
    /// obstructs it when their horizontal ranges overlap; never move the bar itself.
    static func accessoryFrame(preferred: CGRect, safe: CGRect, keyboard: CGRect) -> CGRect {
        guard !preferred.isEmpty, !safe.isEmpty,
              [preferred.minX, preferred.minY, preferred.width, preferred.height,
               safe.minX, safe.minY, safe.width, safe.height].allSatisfy(\.isFinite) else { return .zero }
        let width = min(preferred.width, safe.width)
        let x = min(max(preferred.minX, safe.minX), safe.maxX - width)
        var bottom = min(preferred.maxY, safe.maxY)
        if !keyboard.isEmpty, keyboard.minX < x + width, keyboard.maxX > x,
           keyboard.maxY > preferred.minY, keyboard.minY < bottom {
            bottom = min(bottom, keyboard.minY)
        }
        let height = min(preferred.height, max(0, bottom - safe.minY))
        guard height > 0, width > 0 else { return .zero }
        return CGRect(x: x, y: bottom - height, width: width, height: height)
    }

    /// Divide the rail around a centered action without overlapping either group.
    static func railGroupLength(total: CGFloat, actionSize: CGFloat, count: Int,
                                touchTarget: CGFloat) -> CGFloat {
        guard count > 0 else { return 0 }
        let half = max(0, (validSpacing(total) - validSpacing(actionSize)) / 2)
        return min(half, CGFloat(count) * validSpacing(touchTarget))
    }

    /// Prefer a title-free region; retain locked badge content if it cannot fit.
    static func badgeRegion(slot: CGRect, title: CGRect?, badgeSize: CGSize,
                            allowsCompression: Bool) -> CGRect {
        let region = slot.insetBy(dx: 2, dy: 2)
        guard region.width > 0, region.height > 0 else { return .zero }
        guard let title, !title.isEmpty, title.intersects(region) else { return region }
        let upper = CGRect(x: region.minX, y: region.minY, width: region.width,
                           height: max(0, min(region.maxY, title.minY - 1) - region.minY))
        if upper.height >= badgeSize.height && upper.width >= badgeSize.width { return upper }
        if allowsCompression && upper.height > 0 && upper.width > 0 { return upper }
        return region
    }

    /// Clamp only the effective translation when the complete content group cannot fit.
    /// The input UIOffset remains immutable and is restored when space becomes available.
    static func fittedContentOffset(_ requested: UIOffset, slot: CGSize, group: CGSize) -> UIOffset {
        let offset = safeContentOffset(requested)
        guard slot.width > 0, slot.height > 0, slot.width.isFinite, slot.height.isFinite else { return offset }
        let x = max(0, (slot.width - max(0, group.width)) / 2)
        let y = max(0, (slot.height - max(0, group.height)) / 2)
        return UIOffset(horizontal: min(x, max(-x, offset.horizontal)),
                        vertical: min(y, max(-y, offset.vertical)))
    }

    /// Fit media after resolving signed content insets; selection insets never affect this calculation.
    static func fittedItemContent(preferred: CGSize, slot: CGSize, titleHeight: CGFloat,
                                  spacing: CGFloat, offset: UIOffset) -> CGSize {
        guard slot.width.isFinite, slot.height.isFinite, slot.width > 0, slot.height > 0 else {
            return preferred
        }
        let translation = safeContentOffset(offset)
        let title = titleHeight.isFinite ? max(0, titleHeight) : 0
        let gap = spacing.isFinite ? max(0, spacing) : 0
        let availableHeight = max(0, slot.height - title - gap)
        // Keep at least the smaller of the preferred media size and an 18pt
        // budget when the slot permits it; excessive offsets are clamped later.
        let minWidth = min(slot.width, min(18, max(0, preferred.width)))
        let minHeight = min(availableHeight, min(18, max(0, preferred.height)))
        let available = CGSize(width: max(minWidth, slot.width - abs(translation.horizontal) * 2),
                               height: max(minHeight, availableHeight - abs(translation.vertical) * 2))
        return fittedSize(contentSize: preferred, inside: available)
    }

    // G1: the existing layout engine consumes the shared projection, not a second geometry owner.
    static func slotProjection(ids: [String], selectedID: String?, rememberedID: String?,
                               input: PTTabBarProjectionInput) throws -> PTTabBarSlotProjection {
        try PTTabBarSlotProjection.resolve(ids: ids, selectedID: selectedID,
                                           rememberedID: rememberedID, input: input)
    }

    static func itemWidth(
        containerWidth: CGFloat,
        itemCount: Int,
        layoutStyle: PTTabBarLayoutStyle,
        appearance: PTTabBarLayoutAppearance
    ) -> CGFloat {
        guard itemCount > 0, containerWidth.isFinite, containerWidth > 0 else { return 0 }

        let sideSpacing = appearance.tab26Mode
            ? min(containerWidth, validSpacing(appearance.tabbarBar26LRSpacing) * 2)
            : 0
        let centerSize: CGFloat
        switch layoutStyle {
        case .normal:
            centerSize = 0
        case .centerRaised:
            centerSize = validSpacing(appearance.tabbarCenterButtonSize)
        }

        let availableWidth = max(0, containerWidth - sideSpacing - centerSize)
        return availableWidth / CGFloat(itemCount)
    }

    // English: Calculate icon height from legacy slot spacing only; selection and content insets stay out.
    // Español: Calcula la altura del icono solo con el espaciado heredado; excluye selección y contenido.
    // 中文：图标高度只使用旧的 Slot 间距计算，选中背景和内容内边距不参与。
    static func itemImageSize(
        barHeight: CGFloat,
        safeAreaHeight: CGFloat,
        titleHeight: CGFloat,
        appearance: PTTabBarLayoutAppearance
    ) -> CGFloat {
        let values = [barHeight, safeAreaHeight, titleHeight,
                      appearance.tabTopSpacing, appearance.tabContentSpacing,
                      appearance.tabBottomSpacing]
        guard values.allSatisfy(\.isFinite) else { return 0 }
        return max(0,
                   barHeight
                   - safeAreaHeight
                   - appearance.tabTopSpacing
                   - appearance.tabContentSpacing
                   - titleHeight
                   - appearance.tabBottomSpacing)
    }

    // English: Clamp selection insets so malformed values cannot create negative or non-finite frames.
    // Español: Limita los insets de selección para impedir marcos negativos o no finitos.
    // 中文：限制选中背景内缩，避免非法值生成负数或非有限 Frame。
    static func selectionFrame(frame: CGRect, insets: UIEdgeInsets) -> CGRect {
        guard frame.origin.x.isFinite,
              frame.origin.y.isFinite,
              frame.width.isFinite,
              frame.height.isFinite else { return .zero }

        let width = max(frame.width, 0)
        let height = max(frame.height, 0)
        let left = min(max(insets.left.isFinite ? insets.left : 0, 0), width)
        let right = min(max(insets.right.isFinite ? insets.right : 0, 0), max(width - left, 0))
        let top = min(max(insets.top.isFinite ? insets.top : 0, 0), height)
        let bottom = min(max(insets.bottom.isFinite ? insets.bottom : 0, 0), max(height - top, 0))

        return CGRect(x: frame.minX + left,
                      y: frame.minY + top,
                      width: max(width - left - right, 0),
                      height: max(height - top - bottom, 0))
    }

    // English: Normalize content insets while preserving finite negative values for expansion.
    // Español: Normaliza los insets de contenido y conserva los valores negativos finitos para ampliar.
    // 中文：规范化内容内边距，同时保留有限负值用于放大内容。
    static func safeContentInsets(_ insets: UIEdgeInsets) -> UIEdgeInsets {
        UIEdgeInsets(top: insets.top.isFinite ? insets.top : 0,
                     left: insets.left.isFinite ? insets.left : 0,
                     bottom: insets.bottom.isFinite ? insets.bottom : 0,
                     right: insets.right.isFinite ? insets.right : 0)
    }

    // English: Normalize content translation without allowing NaN or infinity into constraints.
    // Español: Normaliza la traslación del contenido sin permitir NaN o infinito en las restricciones.
    // 中文：规范化内容偏移，避免 NaN 或无穷值进入约束。
    static func safeContentOffset(_ offset: UIOffset) -> UIOffset {
        UIOffset(horizontal: offset.horizontal.isFinite ? offset.horizontal : 0,
                 vertical: offset.vertical.isFinite ? offset.vertical : 0)
    }

    // English: Resolve the actual media/custom-content size from the base slot and its four insets.
    // Español: Resuelve el tamaño real del contenido multimedia/personalizado desde el slot base y sus cuatro insets.
    // 中文：根据基础尺寸和四边内边距计算媒体/自定义内容的真实尺寸。
    static func contentSize(
        baseSize: CGFloat,
        insets: UIEdgeInsets,
        maximumScale: CGFloat = 2
    ) -> CGSize {
        guard baseSize.isFinite else { return .zero }

        let safeBaseSize = max(baseSize, 0)
        let resolvedInsets = safeContentInsets(insets)
        let safeScale = maximumScale.isFinite && maximumScale > 0 ? maximumScale : 2
        let maximumDimension = safeBaseSize * safeScale

        let width = safeBaseSize - resolvedInsets.left - resolvedInsets.right
        let height = safeBaseSize - resolvedInsets.top - resolvedInsets.bottom
        return CGSize(width: min(max(width, 0), maximumDimension),
                      height: min(max(height, 0), maximumDimension))
    }

    // English: Fit content into the minimized host without changing its aspect ratio.
    // Español: Ajusta el contenido al host minimizado sin cambiar su relación de aspecto.
    // 中文：在最小化容器内等比适配内容，避免切换时突然放大或裁切。
    static func fittedSize(contentSize: CGSize, inside containerSize: CGSize) -> CGSize {
        guard contentSize.width.isFinite,
              contentSize.height.isFinite,
              containerSize.width.isFinite,
              containerSize.height.isFinite,
              contentSize.width > 0,
              contentSize.height > 0,
              containerSize.width > 0,
              containerSize.height > 0 else {
            return .zero
        }

        let scale = min(1,
                        min(containerSize.width / contentSize.width,
                            containerSize.height / contentSize.height))
        return CGSize(width: contentSize.width * scale,
                      height: contentSize.height * scale)
    }

    // English: Keep vertical slots above the interaction minimum without using the legacy bottom-bar height.
    // Español: Mantiene los slots verticales por encima del mínimo interactivo sin usar la altura heredada inferior.
    // 中文：垂直 Slot 使用独立算法并保持最小触摸尺寸，不复用底部 TabBar 高度。
    static func verticalItemLength(availableLength: CGFloat,
                                   itemCount: Int,
                                   minimumTouchTarget: CGFloat = 44,
                                   preferredTouchTarget: CGFloat = 52) -> CGFloat {
        guard availableLength.isFinite, availableLength > 0, itemCount > 0 else { return 0 }
        let minimum = max(44, minimumTouchTarget.isFinite ? minimumTouchTarget : 44)
        let preferred = max(minimum, preferredTouchTarget.isFinite ? preferredTouchTarget : minimum)
        return min(preferred, max(minimum, availableLength / CGFloat(itemCount)))
    }
}
