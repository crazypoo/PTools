//
//  CGRect+PTEX.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 7/11/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

#if canImport(CoreGraphics)
import CoreGraphics
import UIKit

public extension CGRect {
    
    var center: CGPoint {
        .init(x: midX, y: midY)
    }
    
    mutating func setMaxX(_ value: CGFloat) {
        origin.x = value - width
    }
    
    mutating func setMaxY(_ value: CGFloat) {
        origin.y = value - height
    }
    
    mutating func setWidth(_ width: CGFloat) {
        if width == self.width { return }
        self = CGRect(x: origin.x, y: origin.y, width: width, height: height)
    }
    
    mutating func setHeight(_ height: CGFloat) {
        if height == self.height { return }
        self = CGRect(x: origin.x, y: origin.y, width: width, height: height)
    }
    
    // MARK: - Init
    
    init(center: CGPoint, size: CGSize) {
        let origin = CGPoint(x: center.x - size.width / 2, y: center.y - size.height / 2)
        self.init(origin: origin, size: size)
    }
    
    init(x: CGFloat, maxY: CGFloat, width: CGFloat, height: CGFloat) {
        self.init(x: x, y: .zero, width: width, height: height)
        setMaxY(maxY)
    }
    
    init(maxX: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) {
        self.init(x: .zero, y: y, width: width, height: height)
        setMaxX(maxX)
    }
    
    init(maxX: CGFloat, maxY: CGFloat, width: CGFloat, height: CGFloat) {
        self.init(x: .zero, y: .zero, width: width, height: height)
        setMaxX(maxX)
        setMaxY(maxY)
    }
    
    init(x: CGFloat, y: CGFloat, side: CGFloat) {
        self.init(x: x, y: y, width: side, height: side)
    }
    
    init(side: CGFloat) {
        self.init(x: .zero, y: .zero, width: side, height: side)
    }
}

extension CGRect: PTNumberValueAdapterable {
    public typealias PTNumberValueAdapterType = CGRect

    private enum PTScreenBoundsClassification {
        case activeScene
        case coldStartFallback
        case ordinary
    }

    // CGRect carries no scene identity.  Classify only on MainActor, where a
    // real active scene can be resolved; on a detached/cold-start host the
    // legacy UIScreen fallback is kept explicit and documented instead of
    // silently treating every same-sized rect as a visible UI window.
    private var ptScreenBoundsClassification: PTScreenBoundsClassification {
        guard Thread.isMainThread else { return .ordinary }
        return MainActor.assumeIsolated {
            if let activeWindow = PTSceneContext.activeWindow() {
                return self == activeWindow.bounds ? .activeScene : .ordinary
            }
            return self == UIScreen.main.bounds ? .coldStartFallback : .ordinary
        }
    }

    public var adapter: CGRect {
        // A value adapter may be called from a worker queue. Never synchronously
        // hop to MainActor here: layout conversion is a value operation and a
        // main-queue sync can deadlock a caller that already owns a UI lock.
        // The active-window check is only a compatibility exemption for the old
        // "screen bounds are already in points" behavior.
        let isScreenBounds: Bool = {
            switch ptScreenBoundsClassification {
            case .activeScene, .coldStartFallback:
                return true
            case .ordinary:
                return false
            }
        }()

        /// 不参与屏幕rect
        if isScreenBounds {
            return self
        }

        let scale:CGFloat = PTNumberValueAdapter.share.currentScale
        let x = origin.x * scale
        let y = origin.y * scale
        let width = size.width * scale
        let height = size.height * scale
        return CGRect(x: x, y: y, width: width, height: height)
    }
}
#endif
