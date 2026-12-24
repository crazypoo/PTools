//
//  UIScrollView+PTEX.swift
//  PooTools_Example
//
//  Created by Macmini on 2022/6/14.
//  Copyright © 2022 crazypoo. All rights reserved.
//

import UIKit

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
    
    //MARK: 根据偏移量和页数绘制
    ///根据偏移量和页数绘制
    /// 此方法为绘图，根据偏移量和页数可能会递归调用insideraw
    @MainActor private func snapShotContentScrollPage(index: Int,
                                           maxIndex: Int,
                                           callback: @escaping PTActionTask) {
        let viewportHeight = base.bounds.height
        let contentHeight = max(base.contentSize.height, viewportHeight)
        let requestedOffset = CGFloat(index) * viewportHeight
        let maximumOffset = max(0, contentHeight - viewportHeight)
        let offsetY = min(requestedOffset, maximumOffset)
        base.setContentOffset(CGPoint(x: base.contentOffset.x, y: offsetY), animated: false)
        let splitFrame = CGRect(x: 0,
                                y: offsetY,
                                width: base.bounds.size.width,
                                height: viewportHeight)
        PTGCDManager.shared.delayOnMain(time: 0.3) {
            base.drawHierarchy(in: splitFrame, afterScreenUpdates: true)
            if index < maxIndex {
                snapShotContentScrollPage(index: index + 1, maxIndex: maxIndex, callback: callback)
            } else {
                callback()
            }
        }
    }
    
    /// 获取 ScrollView 长截图
    /// - Parameter completionHandler: 截图完成后的回调，返回生成的 UIImage
    @MainActor
    func snapShotContentScroll(_ completionHandler: @escaping @MainActor @Sendable (_ screenShotImage: UIImage?) -> Void) {
        
        // 1. 安全解包：防止 snapshotView 为 nil 时引发强制解包崩溃
        guard let snapShotView = base.snapshotView(afterScreenUpdates: true) else {
            completionHandler(nil)
            return
        }
        
        // 2. 设置假封面的 frame 并添加到父视图
        snapShotView.frame = CGRect(
            x: base.frame.origin.x,
            y: base.frame.origin.y,
            width: snapShotView.frame.size.width,
            height: snapShotView.frame.size.height
        )
        base.superview?.addSubview(snapShotView)
        
        /// 记录初始的原点偏移
        let originOffset = base.contentOffset
        
        // 3. Validate dimensions before allocating a full-content bitmap.
        let contentWidth = base.contentSize.width
        let contentHeight = base.contentSize.height
        let viewportHeight = base.bounds.height
        guard contentWidth.isFinite, contentHeight.isFinite,
              contentWidth > 0, contentHeight > 0,
              viewportHeight.isFinite, viewportHeight > 0 else {
            snapShotView.removeFromSuperview()
            completionHandler(nil)
            return
        }

        let displayScale = max(base.window?.screen.scale ?? PTSceneContext.activeWindow()?.screen.scale ?? 1, 1)
        let pixelCount = contentWidth * displayScale * contentHeight * displayScale
        let maximumPixelCount: CGFloat = 20_000_000
        guard displayScale.isFinite, pixelCount.isFinite, pixelCount <= maximumPixelCount else {
            snapShotView.removeFromSuperview()
            completionHandler(nil)
            return
        }

        // 4. The last page is pageCount - 1. The old maxIndex=page rendered an
        // extra blank page and could also recurse without a practical bound.
        let rawPageCount = ceil(contentHeight / viewportHeight)
        guard rawPageCount.isFinite, rawPageCount >= 1, rawPageCount <= 4_096 else {
            snapShotView.removeFromSuperview()
            completionHandler(nil)
            return
        }
        let pageCount = max(1, Int(rawPageCount))
        let lastPageIndex = pageCount - 1
        
        /// 打开位图上下文，大小为 ScrollView 的真实内容大小
        UIGraphicsBeginImageContextWithOptions(base.contentSize, false, displayScale)
        
        /// 执行可能包含异步等待的递归绘图方法
        snapShotContentScrollPage(index: 0, maxIndex: lastPageIndex) {
            PTGCDManager.shared.runOnMain {
                // 5. The page callback already runs on the main actor. Finish the
                // bitmap exactly once and always restore the scroll view.
                let screenShotImage = UIGraphicsGetImageFromCurrentImageContext()
                UIGraphicsEndImageContext()
                base.setContentOffset(originOffset, animated: false)
                snapShotView.removeFromSuperview()
                completionHandler(screenShotImage)
            }
        }
    }

    @MainActor func scrollToLeftAnimation(animation: Bool) {
        var off = base.contentOffset
        off.x = 0 - base.contentInset.left
        base.setContentOffset(off, animated: true)
    }

    /// Legacy misspelling kept as a source-compatible bridge.
    @available(*, deprecated, renamed: "scrollToLeftAnimation(animation:)")
    @MainActor func scrolToLeftAnimation(animation: Bool) {
        scrollToLeftAnimation(animation: animation)
    }
}
