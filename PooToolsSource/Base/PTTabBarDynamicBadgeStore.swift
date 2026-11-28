import Foundation

// TAB-025: identity-keyed storage. Aggregates are derived, never written back.
struct PTTabBarDynamicBadgeStore: Sendable, Equatable {
    private(set) var values: [String: PTBadgeContent] = [:]

    mutating func reconcile(ids: [String]) {
        let valid = Set(ids)
        values = values.filter { valid.contains($0.key) }
    }

    @discardableResult
    mutating func set(_ content: PTBadgeContent?, for id: String, validIDs: [String]) -> Bool {
        guard validIDs.contains(id) else { return false }
        values[id] = content.flatMap { Self.isVisible($0) ? $0 : nil }
        return true
    }

    @discardableResult
    mutating func remove(id: String, validIDs: [String]) -> Int? {
        guard let index = validIDs.firstIndex(of: id), values.removeValue(forKey: id) != nil else { return nil }
        return index
    }

    func aggregate(ids: [String]) -> PTBadgeContent? {
        var total = 0
        for id in Set(ids) {
            guard let value = values[id] else { continue }
            switch value {
            case .redDot, .text: return .redDot
            case .number(let number):
                // Preserve exact individual counts; the entry only needs the 99+ boundary.
                total = min(100, total + min(100, max(0, number)))
            }
        }
        return total > 0 ? .number(total) : nil
    }

    private static func isVisible(_ content: PTBadgeContent) -> Bool {
        switch content {
        case .redDot: return true
        case .number(let number): return number > 0
        case .text(let text): return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }
}
