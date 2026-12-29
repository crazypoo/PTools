//  PooTools_Example
//
//  Created by 邓杰豪 on 10/13/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit
private final class PTLiveViewHierarchyDisplayLinkProxy: NSObject {
    weak var owner: LiveViewHierarchyElementThumbnailView?

    init(owner: LiveViewHierarchyElementThumbnailView) {
        self.owner = owner
        super.init()
    }

    @MainActor @objc func tick() {
        // CADisplayLink is installed on the main run loop. Re-enter the main
        // actor explicitly because Objective-C selector callbacks are
        // nonisolated to Swift 6's concurrency checker.
        self.owner?.refresh()
    }
}

final class LiveViewHierarchyElementThumbnailView: ViewHierarchyElementThumbnailView {
    override var isHidden: Bool {
        didSet {
            if isHidden {
                stopLiveUpdatingSnapshot()
            }
            else {
                startLiveUpdatingSnapshot()
            }
        }
    }

    private var displayLink: CADisplayLink? {
        didSet {
            if let oldLink = oldValue {
                oldLink.invalidate()
            }
            if let newLink = displayLink {
                newLink.preferredFramesPerSecond = 30
                newLink.add(to: .current, forMode: .default)
            }
        }
    }

    override func didMoveToSuperview() {
        super.didMoveToSuperview()

        if superview?.window == nil {
            stopLiveUpdatingSnapshot()
        }
        else {
            startLiveUpdatingSnapshot()
        }
    }

    override func willMove(toWindow newWindow: UIWindow?) {
        if let oldWindow = window, oldWindow !== newWindow {
            oldWindow.removeGestureRecognizer(hoverGestureRecognizer)
        }
        if newWindow == nil {
            stopLiveUpdatingSnapshot()
        }
        super.willMove(toWindow: newWindow)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()

        guard let window = window else {
            hoverGestureRecognizer.isEnabled = false
            stopLiveUpdatingSnapshot()
            return
        }

        window.addGestureRecognizer(hoverGestureRecognizer)
        hoverGestureRecognizer.isEnabled = true

        hoverGestureRecognizer.isEnabled = ProcessInfo().isiOSAppOnMac == false

        startLiveUpdatingSnapshot()
    }

    @objc
    func startLiveUpdatingSnapshot() {
        #if !DEBUG
        stopLiveUpdatingSnapshot()
        return
        #else
        guard UIAccessibility.isReduceMotionEnabled == false else {
            stopLiveUpdatingSnapshot()
            return
        }
        debounce(#selector(makeDisplayLinkIfNeeded), after: .average)
        #endif
    }

    @objc
    func makeDisplayLinkIfNeeded() {
        #if !DEBUG
        return
        #else
        guard displayLink == nil else { return }
        let proxy = PTLiveViewHierarchyDisplayLinkProxy(owner: self)
        displayLink = CADisplayLink(target: proxy, selector: #selector(PTLiveViewHierarchyDisplayLinkProxy.tick))
        #endif
    }

    @objc
    func stopLiveUpdatingSnapshot() {
        Self.cancelPreviousPerformRequests(
            withTarget: self,
            selector: #selector(makeDisplayLinkIfNeeded),
            object: nil
        )

        displayLink = nil
    }

    @objc
    func refresh() {
        guard element.underlyingView?.isAssociatedToWindow == true else {
            return stopLiveUpdatingSnapshot()
        }

        if backgroundStyle.color != backgroundColor {
            backgroundColor = backgroundStyle.color
        }

        if !isHidden, superview?.isHidden == false {
            updateViews(afterScreenUpdates: false)
        }
    }

    private lazy var hoverGestureRecognizer = UIHoverGestureRecognizer(
        target: self,
        action: #selector(hovering(_:))
    )

    @objc
    func hovering(_ recognizer: UIHoverGestureRecognizer) {
        switch recognizer.state {
        case .began, .changed:
            stopLiveUpdatingSnapshot()

        case .ended, .cancelled:
            startLiveUpdatingSnapshot()

        default:
            break
        }
    }
}
