import UIKit

/// UIKit presentation leaf for the authorized Debug Inspector.
/// The hierarchy snapshot, privacy policy, and Studio transport remain owned
/// by their separate data-only targets. There is no swizzle or global window.
@MainActor
public enum PTDebugInspectorHighlight {
    private static var ownedLayers: [UUID: CAShapeLayer] = [:]

    /// Adds a short-lived overlay to the target's existing UIWindow.
    /// Returning before attachment is intentional: never create a new window.
    public static func show(_ view: UIView, ownerID: UUID = UUID()) {
        guard let window = view.window else { return }
        stop(ownerID: ownerID)
        let frame = view.convert(view.bounds, to: window)
        let layer = CAShapeLayer()
        layer.frame = frame
        layer.borderColor = UIColor.systemOrange.cgColor
        layer.borderWidth = 3
        layer.backgroundColor = UIColor.systemOrange.withAlphaComponent(0.1).cgColor
        window.layer.addSublayer(layer)
        ownedLayers[ownerID] = layer
        let lifetime: Duration = UIAccessibility.isReduceMotionEnabled
            ? .milliseconds(350)
            : .seconds(2)
        Task { @MainActor in
            try? await Task.sleep(for: lifetime)
            guard ownedLayers[ownerID] === layer else { return }
            ownedLayers.removeValue(forKey: ownerID)
            layer.removeFromSuperlayer()
        }
    }

    /// Removes only overlays owned by the caller's session.
    public static func stop(ownerID: UUID) {
        ownedLayers.removeValue(forKey: ownerID)?.removeFromSuperlayer()
    }
}
