import UIKit

// TAB-007: optional gesture on the row only. Preview never commits a selection;
// a real ID is delivered once on end. Host provides visible normal anchors only.
@MainActor
final class PTTabBarDynamicPanDriver: NSObject, UIGestureRecognizerDelegate {
    private weak var row: UIView?
    private var recognizer: UIPanGestureRecognizer?
    private var anchors: (() -> [(id: String, view: UIView)])?
    private var canBegin: (() -> Bool)?
    var onPreview: ((String?) -> Void)?
    var onCommit: ((String) -> Void)?

    func install(row: UIView, anchors: @escaping () -> [(id: String, view: UIView)],
                 canBegin: @escaping () -> Bool) {
        uninstall()
        self.row = row
        self.anchors = anchors
        self.canBegin = canBegin
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handle(_:)))
        pan.maximumNumberOfTouches = 1
        pan.delegate = self
        row.addGestureRecognizer(pan)
        recognizer = pan
    }

    func uninstall() {
        if let recognizer { recognizer.view?.removeGestureRecognizer(recognizer) }
        recognizer = nil
        row = nil
        anchors = nil
        canBegin = nil
        onPreview?(nil)
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer, let row,
              canBegin?() == true, !UIAccessibility.isVoiceOverRunning,
              !UIAccessibility.isSwitchControlRunning else { return false }
        let velocity = pan.velocity(in: row)
        return abs(velocity.x) > abs(velocity.y) * 1.25 && abs(velocity.x) > 0
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        // Never compete with a long-press/drag recognizer (including Badge) or a scroll view.
        var view = touch.view
        while let current = view, current !== row {
            if current is UIScrollView || current.gestureRecognizers?.contains(where: { $0 is UILongPressGestureRecognizer && $0.isEnabled }) == true {
                return false
            }
            view = current.superview
        }
        guard let row else { return false }
        let point = touch.location(in: row)
        return target(at: point) != nil
    }

    private func target(at point: CGPoint) -> String? {
        guard let row else { return nil }
        return anchors?().first { anchor in
            anchor.view.isDescendant(of: row) && !anchor.view.isHidden &&
            anchor.view.alpha > 0.01 && anchor.view.bounds.contains(anchor.view.convert(point, from: row))
        }?.id
    }

    @objc private func handle(_ pan: UIPanGestureRecognizer) {
        guard let row else { return }
        let candidate = target(at: pan.location(in: row))
        switch pan.state {
        case .began, .changed: onPreview?(candidate)
        case .ended:
            onPreview?(nil)
            if canBegin?() == true, let candidate { onCommit?(candidate) }
        case .cancelled, .failed: onPreview?(nil)
        default: break
        }
    }
}
