import Foundation

/// Pure geometry and dwell engine. Does not send a receipt or mutate a chat model.
internal enum PTChatVisibilityGeometry {
    static func fraction(of rect: CGRect, inside viewport: CGRect, occludedBy occlusion: CGRect?) -> CGFloat {
        let area = rect.width * rect.height
        guard area.isFinite, area > 0, !viewport.isNull, !viewport.isEmpty else { return 0 }
        let intersection = rect.intersection(viewport)
        guard !intersection.isNull, !intersection.isEmpty else { return 0 }
        var visible = intersection.width * intersection.height
        if let occlusion {
            let overlap = intersection.intersection(occlusion)
            if !overlap.isNull, !overlap.isEmpty { visible -= overlap.width * overlap.height }
        }
        return min(1, max(0, visible / area))
    }
}

internal struct PTChatDwellTracker {
    private var since: [String: TimeInterval] = [:]
    private var reported = Set<String>()

    struct Result {
        let current: Set<String>
        let changed: Bool
        let newlyQualified: Set<String>
        let nextDeadline: TimeInterval?
    }

    mutating func update(_ identities: Set<String>, now: TimeInterval, duration: TimeInterval) -> Result {
        let previous = Set(since.keys)
        since = since.filter { identities.contains($0.key) }
        reported.formIntersection(identities)
        for identity in identities where since[identity] == nil { since[identity] = now }
        let dwell = duration.isFinite ? min(3600, max(0, duration)) : 0.3
        let qualified = Set(identities.filter { !reported.contains($0) && now - (since[$0] ?? now) >= dwell })
        reported.formUnion(qualified)
        let next = identities.subtracting(reported).compactMap { since[$0] }.min().map { $0 + dwell }
        return Result(current: identities, changed: previous != identities,
                      newlyQualified: qualified, nextDeadline: next)
    }

    mutating func reset() {
        since.removeAll()
        reported.removeAll()
    }
}

/// Shared finite, clamped anchor calculation, independently testable without UIKit.
internal enum PTChatScrollGeometry {
    static func restoredOffset(frameMinY: CGFloat, delta: CGFloat, contentHeight: CGFloat,
                               viewportHeight: CGFloat, topInset: CGFloat, bottomInset: CGFloat) -> CGFloat? {
        guard [frameMinY, delta, contentHeight, viewportHeight, topInset, bottomInset].allSatisfy(\.isFinite),
              contentHeight >= 0, viewportHeight >= 0 else { return nil }
        let lower = -topInset
        let upper = max(lower, contentHeight - viewportHeight + bottomInset)
        return min(upper, max(lower, frameMinY - delta - topInset))
    }
}
