import Foundation

// Foundation-only checks. Compile together with the two production source files.
@main struct CoreChecks {
    @MainActor static func main() {
        let broker = PTChatResourceBroker<Int>(maximumActive: 4, maximumPending: 128)
        var callbacks: [PTChatResourceBroker<Int>.Completion] = []
        var delivered = 0
        var unexpected = 0
        for wave in 0..<50 {
            var tokens: [UUID?] = []
            for i in 0..<100 {
                let key = "\(wave)-\(i / 2)"
                tokens.append(broker.request(key: key, start: { done in
                    callbacks.append(done); return nil
                }, completion: { value in
                    if value == 1 { delivered += 1 } else { unexpected += 1 }
                }))
            }
            for i in stride(from: 0, to: 100, by: 2) { broker.cancel(tokens[i]) }
            while !callbacks.isEmpty { callbacks.removeFirst()(1) }
            precondition(broker.activeCount == 0 && broker.pendingCount == 0)
        }
        precondition(delivered == 2500 && unexpected == 0)
        precondition(broker.peakActiveCount == 4 && broker.startedCount == 2500 && broker.coalescedCount == 2500 && broker.cancelledSubscriberCount == 2500 && broker.rejectedCount == 0)
        print("broker: 5000 subscribers, started=\(broker.startedCount), coalesced=\(broker.coalescedCount), cancelled=\(broker.cancelledSubscriberCount), delivered=\(delivered), peak=\(broker.peakActiveCount), active=\(broker.activeCount)")
        let single = PTChatResourceBroker<Int>(maximumActive: 1, maximumPending: 1)
        var pending: [PTChatResourceBroker<Int>.Completion] = []
        let start: PTChatResourceBroker<Int>.Start = { done in pending.append(done); return nil }
        let first = single.request(key: "a", start: start) { _ in fatalError("cancelled subscriber called") }
        single.cancel(first)
        single.request(key: "a", start: start) { value in precondition(value == 9) }
        single.request(key: "b", start: start) { value in precondition(value == nil) }
        precondition(single.activeCount == 1 && single.pendingCount == 1 && single.rejectedCount == 1)
        pending.removeFirst()(nil)
        pending.removeFirst()(9)
        precondition(single.activeCount == 0 && single.pendingCount == 0)
        let synchronous = PTChatResourceBroker<Int>(maximumActive: 1)
        var synchronousCompletions = 0
        func chain(_ n: Int) {
            guard n > 0 else { return }
            synchronous.request(key: "\(n)", start: { done in done(n); return nil }, completion: { value in
                precondition(value == n); synchronousCompletions += 1; chain(n - 1)
            })
        }
        chain(5000)
        precondition(synchronousCompletions == 5000 && synchronous.activeCount == 0 && synchronous.peakActiveCount == 1)
        print("broker: queue rejection, uncancellable slot retention, 5000 synchronous reentrant completions PASS")
        let rect = CGRect(x: 0, y: 0, width: 100, height: 100)
        precondition(PTChatVisibilityGeometry.fraction(of: rect, inside: rect, occludedBy: CGRect(x: 0, y: 50, width: 100, height: 50)) == 0.5)
        precondition(PTChatVisibilityGeometry.fraction(of: rect, inside: CGRect(x: 0, y: 100, width: 100, height: 100), occludedBy: nil) == 0)
        var dwell = PTChatDwellTracker()
        for index in 0..<5000 {
            let time = Double(index) * 2
            let id = "\(index)"
            precondition(dwell.update([id], now: time, duration: 0.5).newlyQualified.isEmpty)
            precondition(dwell.update([id], now: time + 0.5, duration: 0.5).newlyQualified == [id])
            precondition(dwell.update([id], now: time + 1, duration: 0.5).newlyQualified.isEmpty)
        }
        dwell.reset()
        precondition(dwell.update(["new"], now: 10001, duration: 1).newlyQualified.isEmpty)
        precondition(PTChatScrollGeometry.restoredOffset(frameMinY: 500, delta: -20, contentHeight: 1000, viewportHeight: 300, topInset: 10, bottomInset: 20) == 510)
        precondition(PTChatScrollGeometry.restoredOffset(frameMinY: 950, delta: 0, contentHeight: 1000, viewportHeight: 300, topInset: 10, bottomInset: 20) == 720)
        precondition(PTChatScrollGeometry.restoredOffset(frameMinY: -.infinity, delta: 0, contentHeight: 1000, viewportHeight: 300, topInset: 10, bottomInset: 20) == nil)
        print("visibility: 5000 enter/dwell/duplicate cycles; keyboard geometry and clamped anchor PASS")
    }
}
