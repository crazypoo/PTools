import Foundation
#if SWIFT_PACKAGE
import PToolsDebugInspectorCore
import PToolsStudioProtocolCore
#endif

/// One-way value mapping from InspectorCore to the Studio protocol.
/// Keeping this Foundation-only makes the contract testable without UIKit and
/// prevents the Core target from depending on a wire or presentation layer.
public enum PTDebugInspectorWireMapper {
    public static func entry(from node: PTDebugInspectorNode) -> PTStudioDiagnosticEntry {
        let frame = node.frame.map {
            PTStudioRect(x: $0.x, y: $0.y, width: $0.width, height: $0.height)
        }
        let constraints = node.constraints.map {
            PTStudioConstraint(
                identifier: $0.identifier,
                firstItem: $0.firstItem,
                secondItem: $0.secondItem,
                axis: $0.axis.rawValue,
                relation: $0.relation.rawValue,
                constant: $0.constant,
                multiplier: $0.multiplier,
                priority: $0.priority,
                isActive: $0.isActive,
                canEditConstant: $0.canEditConstant,
                canEditPriority: $0.canEditPriority,
                canEditIdentifier: $0.canEditIdentifier)
        }
        return PTStudioDiagnosticEntry(
            id: node.id,
            parentID: node.parentID,
            kind: node.kind,
            name: node.name,
            detail: node.detail,
            frame: frame,
            attributes: node.attributes,
            constraints: constraints,
            previewBase64: node.previewBase64)
    }
}
