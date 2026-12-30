/// Bounded FIFO ring for optional diagnostics. Storage remains owned by its
/// actor/manager; this type has no runtime hooks, UIKit or global state.
public struct PTDebugRingBuffer<Element> {
    private let capacity: Int
    private let maxBytes: Int
    private var values: [Element] = []
    private var byteCosts: [Int] = []
    private var byteCount = 0
    private var _droppedCount = 0

    public init(capacity: Int, maxBytes: Int = .max) {
        self.capacity = max(1, capacity)
        self.maxBytes = max(1, maxBytes)
    }

    /// Returns true when one or more oldest elements were evicted.
    @discardableResult
    public mutating func append(_ element: Element) -> Bool {
        append(element, estimatedBytes: 1)
    }

    /// Adds an item while enforcing both count and estimated-byte limits.
    /// The estimate is deliberately supplied by the owner so this generic
    /// container never reflects on or serializes the element itself.
    @discardableResult
    public mutating func append(_ element: Element, estimatedBytes: Int) -> Bool {
        let cost = max(1, estimatedBytes)
        values.append(element)
        byteCosts.append(cost)
        byteCount += cost

        var dropped = false
        while values.count > capacity || (byteCount > maxBytes && values.count > 1) {
            values.removeFirst()
            byteCount -= byteCosts.removeFirst()
            _droppedCount += 1
            dropped = true
        }
        return dropped
    }

    public var count: Int { values.count }

    public var estimatedByteCount: Int { byteCount }

    public var droppedCount: Int { _droppedCount }

    public var latestValue: Element? {
        values.last
    }

    public var orderedValues: [Element] {
        values
    }
}
