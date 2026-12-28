//
//  UIScrollView+PTEX.swift
//  PooTools_Example
//
//  Created by Macmini on 2022/6/14.
//  Copyright © 2022 crazypoo. All rights reserved.
//

import UIKit

// Keep the legacy PTools namespace API independent from the optional
// PooToolsSmartScreenshot target. The latter depends on `ptools`, so the core
// target cannot call its internal snapshot helpers without creating a target
// boundary violation.
@MainActor
private func pt_makeLegacyScrollSnapshot(_ scrollView: UIScrollView) -> UIImage? {
    let pageWidth = scrollView.bounds.width
    let pageHeight = scrollView.bounds.height
    let contentSize = CGSize(
        width: max(scrollView.contentSize.width, pageWidth),
        height: max(scrollView.contentSize.height, pageHeight)
    )

    guard pageWidth.isFinite, pageHeight.isFinite,
          pageWidth > 0, pageHeight > 0,
          contentSize.width.isFinite, contentSize.height.isFinite,
          contentSize.width > 0, contentSize.height > 0 else {
        return nil
    }

    let scale = max(scrollView.window?.screen.scale
                    ?? PTSceneContext.activeWindow()?.screen.scale
                    ?? UIScreen.main.scale, 1)
    let pixelCount = contentSize.width * scale * contentSize.height * scale
    guard scale.isFinite, pixelCount.isFinite, pixelCount <= 20_000_000 else {
        return nil
    }

    let columnValue = ceil(contentSize.width / pageWidth)
    let rowValue = ceil(contentSize.height / pageHeight)
    guard columnValue.isFinite, rowValue.isFinite,
          columnValue >= 1, rowValue >= 1,
          columnValue <= 4_096, rowValue <= 4_096 else {
        return nil
    }

    let columnCount = max(1, Int(columnValue))
    let rowCount = max(1, Int(rowValue))
    let originalOffset = scrollView.contentOffset
    defer {
        scrollView.setContentOffset(originalOffset, animated: false)
    }

    let format = UIGraphicsImageRendererFormat()
    format.scale = scale
    format.opaque = scrollView.isOpaque
    let renderer = UIGraphicsImageRenderer(size: contentSize, format: format)

    return renderer.image { context in
        UIView.performWithoutAnimation {
            for row in 0..<rowCount {
                for column in 0..<columnCount {
                    let origin = CGPoint(
                        x: CGFloat(column) * pageWidth,
                        y: CGFloat(row) * pageHeight
                    )
                    let tileSize = CGSize(
                        width: min(pageWidth, contentSize.width - origin.x),
                        height: min(pageHeight, contentSize.height - origin.y)
                    )
                    guard tileSize.width > 0, tileSize.height > 0 else { continue }

                    scrollView.setContentOffset(origin, animated: false)
                    scrollView.layoutIfNeeded()

                    context.cgContext.saveGState()
                    context.cgContext.translateBy(x: origin.x, y: origin.y)
                    context.cgContext.addRect(CGRect(origin: .zero, size: tileSize))
                    context.cgContext.clip()
                    scrollView.drawHierarchy(in: scrollView.bounds, afterScreenUpdates: true)
                    context.cgContext.restoreGState()
                }
            }
        }
    }
}

public extension PTPOP where Base : UIScrollView {
    
    @MainActor var visibleRect: CGRect {
        let contentWidth = base.contentSize.width - base.contentOffset.x
        let contentHeight = base.contentSize.height - base.contentOffset.y
        return CGRect(
            origin: base.contentOffset,
            size: CGSize(
                width: min(min(base.bounds.size.width, base.contentSize.width), contentWidth),
                height: min(min(base.bounds.size.height, base.contentSize.height), contentHeight)
            )
        )
    }
    
    enum Side {
        case top, bottom, left, right
    }
    
    @MainActor func scrollTo(_ side: Side, animated: Bool) {
        let point: CGPoint
        switch side {
        case .top:
            if base.contentSize.height < base.bounds.height { return }
            point = CGPoint(
                x: base.contentOffset.x,
                y: -(base.contentInset.top + base.safeAreaInsets.top)
            )
        case .bottom:
            if base.contentSize.height < base.bounds.height { return }
            point = CGPoint(
                x: base.contentOffset.x,
                y: max(0, base.contentSize.height - base.bounds.height) + base.contentInset.bottom + base.safeAreaInsets.bottom
            )
        case .left:
            point = CGPoint(x: -base.contentInset.left, y: base.contentOffset.y)
        case .right:
            point = CGPoint(x: max(0, base.contentSize.width - base.bounds.width) + base.contentInset.right, y: base.contentOffset.y)
        }
        base.setContentOffset(point, animated: animated)
    }
    
    /// 获取 ScrollView 长截图
    /// - Parameter completionHandler: 截图完成后的回调，返回生成的 UIImage
    @MainActor
    func snapShotContentScroll(_ completionHandler: @escaping @MainActor @Sendable (_ screenShotImage: UIImage?) -> Void) {
        // Keep this compatibility API inside the core target. The optional
        // SmartScreenshot target cannot be referenced from `ptools` because it
        // depends on `ptools` itself.
        Task { @MainActor [weak base] in
            guard let base else {
                completionHandler(nil)
                return
            }
            completionHandler(pt_makeLegacyScrollSnapshot(base))
        }
    }

    @MainActor func scrollToLeftAnimation(animation: Bool) {
        var off = base.contentOffset
        off.x = 0 - base.contentInset.left
        base.setContentOffset(off, animated: animation)
    }
}
