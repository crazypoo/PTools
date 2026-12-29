import UIKit

/// Scene-owned presentation leaf for the Inspector runtime.
///
/// The local Inspector and the Studio bridge use the same runtime callback,
/// but each caller owns an independent overlay token. A delayed cleanup can
/// therefore remove only the layer it created and can never clear a newer
/// highlight belonging to another session.
@MainActor
public enum PTDebugInspectorHighlight {
    private static var ownedLayers: [UUID: CAShapeLayer] = [:]

    public static func show(_ view: UIView, ownerID: UUID = UUID()) {
        guard let window = view.window else { return }
        stop(ownerID: ownerID)

        let frame = view.convert(view.bounds, to: window)
        let coordinates = [frame.minX, frame.minY, frame.width, frame.height]
        guard coordinates.allSatisfy(\.isFinite), frame.width >= 0, frame.height >= 0 else { return }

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

    public static func stop(ownerID: UUID) {
        ownedLayers.removeValue(forKey: ownerID)?.removeFromSuperlayer()
    }
}
