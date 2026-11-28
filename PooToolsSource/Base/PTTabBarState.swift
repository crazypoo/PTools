// English: Keeps mutable tab selection and layout state separate from the view facade.
// Español: Mantiene separado del facade el estado mutable de selección y layout del tab.
// 中文：将 Tab 选择和布局的可变状态从 View 门面中拆出。

import UIKit

@MainActor
struct PTTabBarState {
    var currentIndex: Int = 0
    var layoutStyle: PTTabBarLayoutStyle = .normal
    // G1 staging only. The legacy index is untouched until a verified container bridge is enabled.
    var dynamicSelection: PTTabBarDynamicSelectionTransaction?
}

// Dynamic overflow core lives with the existing state source so regenerated or
// cached CocoaPods/Xcode source lists cannot omit the shared declarations.
// G1: value-only overflow projection and selection transactions.
// 中文：G1 独立值类型投影及选择事务；不接管 UIKit 容器。

public enum PTTabBarOverflowPolicy: Sendable, Equatable {
    case disabled
    case automatic
    case custom(maxVisibleCount: Int)
}

public enum PTTabBarActionPlacement: Sendable, Equatable {
    case centerRaised
    case trailing
}

public enum PTTabBarOverflowPresentation: Sendable, Equatable {
    case menu
    case morphingGlass
}

public struct PTTabBarDynamicConfiguration: Sendable, Equatable {
    public var overflowPolicy: PTTabBarOverflowPolicy = .disabled
    public var overflowPresentation: PTTabBarOverflowPresentation = .menu
    public var actionPlacement: PTTabBarActionPlacement = .centerRaised
    public init() {}
}

struct PTTabBarProjectionInput: Sendable, Equatable {
    var configuration = PTTabBarDynamicConfiguration()
    // Configuration presence, not temporary visibility of the action view.
    var hasConfiguredAction = false
    // nil means geometry has not been measured; zero means no usable space.
    var availableWidth: Double? = nil
    var sideSpacing: Double = 0
    var actionWidth: Double = 44
    var actionGap: Double = 0
    var minimumTouchTarget: Double = 44
}

enum PTTabBarProjectionError: Error, Equatable {
    case duplicateIdentity
    case invalidCapacity
}

struct PTTabBarSlotProjection: Sendable, Equatable {
    let regularIDs: [String]
    let overflowIDs: [String]
    let representativeID: String?
    let effectiveCapacity: Int
    let actionPlacement: PTTabBarActionPlacement?
    let requiresCompactFallback: Bool

    var visibleIDs: [String] { regularIDs + (representativeID.map { [$0] } ?? []) }
    var slotCount: Int { regularIDs.count + (representativeID == nil ? 0 : 1) }
    func slot(for id: String) -> Int? {
        if let index = regularIDs.firstIndex(of: id) { return index }
        guard !requiresCompactFallback, overflowIDs.contains(id) else { return nil }
        return regularIDs.count
    }

    static func resolve(ids: [String], selectedID: String?, rememberedID: String?,
                        input: PTTabBarProjectionInput) throws -> Self {
        guard Set(ids).count == ids.count else { throw PTTabBarProjectionError.duplicateIdentity }
        let action = input.hasConfiguredAction ? input.configuration.actionPlacement : nil
        let cap: Int
        switch input.configuration.overflowPolicy {
        case .disabled:
            return .init(regularIDs: ids, overflowIDs: [], representativeID: nil,
                         effectiveCapacity: ids.count, actionPlacement: action, requiresCompactFallback: false)
        case .automatic:
            cap = action == nil ? 5 : 4
        case .custom(let count):
            guard count > 0 else { throw PTTabBarProjectionError.invalidCapacity }
            cap = count
        }
        func nonnegative(_ value: Double) -> Double { value.isFinite ? max(0, value) : 0 }
        let minimum = max(44, nonnegative(input.minimumTouchTarget))
        var capacity = cap
        if let width = input.availableWidth {
            let actionSpace = action == nil ? 0 : max(minimum, nonnegative(input.actionWidth)) + nonnegative(input.actionGap)
            let remaining = max(0, nonnegative(width) - nonnegative(input.sideSpacing) * 2 - actionSpace)
            let fit = (remaining / minimum).rounded(.down)
            // Avoid converting an unbounded Double (or rounded Int.max) to Int.
            if fit < Double(cap) { capacity = Int(fit) }
        }
        let compact = capacity == 0 && !ids.isEmpty
        let regularCount = ids.count <= capacity ? ids.count : max(0, capacity - 1)
        let regular = Array(ids.prefix(regularCount))
        let overflow = Array(ids.dropFirst(regularCount))
        let representative = [selectedID, rememberedID].compactMap { $0 }.first { overflow.contains($0) } ?? overflow.first
        return .init(regularIDs: regular, overflowIDs: overflow,
                     representativeID: compact ? nil : representative,
                     effectiveCapacity: capacity, actionPlacement: action, requiresCompactFallback: compact)
    }
}

enum PTTabBarMenuPhase: Sendable, Equatable { case closed, opening, open, closing }

struct PTTabBarDynamicState: Sendable, Equatable {
    private(set) var ids: [String] = []
    private(set) var input = PTTabBarProjectionInput()
    private(set) var selectedID: String?
    private(set) var rememberedID: String?
    private(set) var projection = PTTabBarSlotProjection(regularIDs: [], overflowIDs: [], representativeID: nil,
                                                       effectiveCapacity: 0, actionPlacement: nil, requiresCompactFallback: false)
    private(set) var menu: PTTabBarMenuPhase = .closed
    private(set) var hidden = false
    private(set) var minimized = false
    private(set) var generation: UInt64 = 0
    var selectedIndex: Int? { selectedID.flatMap(index(for:)) }
    func index(for id: String) -> Int? { ids.firstIndex(of: id) }

    // Validate the entire candidate before publishing anything. Identity is not a title or slot.
    mutating func reconcile(ids next: [String], input nextInput: PTTabBarProjectionInput) throws {
        let oldIndex = selectedIndex ?? 0
        let selected: String?
        if let selectedID, next.contains(selectedID) { selected = selectedID }
        else if next.isEmpty { selected = nil }
        else {
            let survivors = ids.enumerated().filter { next.contains($0.element) }
            selected = survivors.min { abs($0.offset - oldIndex) < abs($1.offset - oldIndex) }?.element
                ?? next[min(oldIndex, next.count - 1)]
        }
        let candidate = try PTTabBarSlotProjection.resolve(ids: next, selectedID: selected,
                                                           rememberedID: rememberedID, input: nextInput)
        guard ids != next || input != nextInput || selectedID != selected || projection != candidate else { return }
        ids = next
        input = nextInput
        selectedID = selected
        projection = candidate
        rememberedID = candidate.representativeID ?? candidate.overflowIDs.first
        invalidateMenu()
    }

    @discardableResult
    mutating func synchronize(id: String) -> Bool {
        guard ids.contains(id), let candidate = try? PTTabBarSlotProjection.resolve(ids: ids, selectedID: id,
                                                     rememberedID: rememberedID, input: input) else { return false }
        selectedID = id
        projection = candidate
        rememberedID = candidate.representativeID ?? candidate.overflowIDs.first
        invalidateMenu()
        return true
    }

    mutating func setHidden(_ value: Bool) {
        guard hidden != value else { return }
        hidden = value
        if value { minimized = false }
        invalidateMenu()
    }

    mutating func setMinimized(_ value: Bool) {
        let next = !hidden && value
        guard minimized != next else { return }
        // Automatic scroll minimization is frozen while the menu is active.
        guard !next || menu == .closed else { return }
        minimized = next
        invalidateMenu()
    }

    @discardableResult
    mutating func toggleMenu() -> UInt64? {
        guard !hidden, !minimized, !projection.overflowIDs.isEmpty else { return nil }
        generation &+= 1
        menu = (menu == .open || menu == .opening) ? .closing : .opening
        return generation
    }

    mutating func completeMenu(generation token: UInt64) {
        guard token == generation, !hidden, !minimized else { return }
        if menu == .opening { menu = .open }
        else if menu == .closing { menu = .closed }
    }

    mutating func invalidateMenu() {
        generation &+= 1
        menu = .closed
    }
}

// Synchronous MainActor driver: one transaction; nested selections are coalesced
// to the latest request by stable identity. A configuration or silent sync during
// should/will invalidates the stale transaction. UI callbacks are injected.
@MainActor
final class PTTabBarDynamicSelectionTransaction {
    private(set) var state = PTTabBarDynamicState()
    private var processing = false
    private var pending: (id: String, userInitiated: Bool)?
    var shouldSelect: ((Int) -> Bool)?
    var willSelect: ((Int) -> Void)?
    var applySelection: ((Int) -> Void)?
    var didSelect: ((Int) -> Void)?
    var didSelectInside: ((Int) -> Void)?
    var feedback: (() -> Void)?

    func reconcile(ids: [String], input: PTTabBarProjectionInput) throws {
        try state.reconcile(ids: ids, input: input)
    }
    func toggleMenu() -> UInt64? { state.toggleMenu() }
    func completeMenu(generation: UInt64) { state.completeMenu(generation: generation) }
    func setHidden(_ value: Bool) { state.setHidden(value) }
    func setMinimized(_ value: Bool) { state.setMinimized(value) }
    func independentAction(_ action: () -> Void) { state.invalidateMenu(); action() }

    func synchronize(id: String) {
        // Same-ID acknowledgement from UIKit must not cancel the current event.
        guard state.selectedID != id else { return }
        if state.synchronize(id: id), let index = state.selectedIndex { applySelection?(index) }
    }

    func select(index: Int, userInitiated: Bool = false) {
        guard state.ids.indices.contains(index) else { return }
        select(id: state.ids[index], userInitiated: userInitiated)
    }

    func select(id: String, userInitiated: Bool = false) {
        guard state.index(for: id) != nil else { return }
        if processing {
            // Same-ID callback recursion is an acknowledgement, not another tap.
            if state.selectedID != id { pending = (id, userInitiated) }
            return
        }
        processing = true
        defer { processing = false; pending = nil }
        var request: (id: String, userInitiated: Bool)? = (id, userInitiated)
        var visited = Set<String>()
        while let current = request, visited.insert(current.id).inserted {
            pending = nil
            perform(id: current.id, userInitiated: current.userInitiated)
            request = pending
        }
    }

    private func perform(id: String, userInitiated: Bool) {
        guard let index = state.index(for: id) else { return }
        let token = state.generation
        if state.selectedID != id {
            guard shouldSelect?(index) ?? true, state.generation == token else { return }
            willSelect?(index)
            guard state.generation == token else { return }
        }
        guard state.synchronize(id: id) else { return }
        let committed = state.generation
        applySelection?(index)
        guard state.generation == committed else { return }
        didSelect?(index)
        // If a callback removed/reordered the item or selected another ID, never send a stale index.
        guard state.generation == committed else { return }
        didSelectInside?(index)
        if userInitiated { feedback?() }
    }
}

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
