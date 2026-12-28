//  PooTools_Example
//
//  Created by 邓杰豪 on 10/13/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import Foundation
#if SWIFT_PACKAGE
import PToolsCore
#endif

@MainActor
final class SnapshotStore<Snapshot> {
    typealias Provider = Inspector.Provider<Void, Snapshot?>

    private(set) var delay: TimeInterval

    let first: Snapshot

    let maxCount: Int

    private let clock: any PTClock

    var latest: Snapshot { snapshots.last ?? first }

    private lazy var snapshots: [Snapshot] = [first]
    private var scheduledTask: Task<Void, Never>?

    private var snapshotProvider: Provider? {
        didSet {
            scheduledTask?.cancel()
            scheduledTask = nil
            guard snapshotProvider != nil else { return }

            let nanoseconds = PTTimeSchedulerDuration.nanoseconds(for: delay) ?? 0
            let clock = self.clock
            scheduledTask = Task { @MainActor [weak self, clock] in
                do {
                    try await clock.sleep(nanoseconds: nanoseconds)
                }
                catch {
                    return
                }
                guard let self, !Task.isCancelled else { return }
                self.makeSnapshot()
                self.scheduledTask = nil
            }
        }
    }

    @MainActor
    init(
        _ initial: Snapshot,
        maxCount: Int? = nil,
        delay: TimeInterval? = nil,
        clock: any PTClock = PTSystemClock()
    ) {
        first = initial
        let requestedDelay = delay ?? Inspector.sharedInstance.configuration.snapshotExpirationTimeInterval
        self.delay = requestedDelay.isFinite ? min(60, max(0, requestedDelay)) : 0
        self.maxCount = min(64, max(1, maxCount ?? Inspector.sharedInstance.configuration.snapshotMaxCount))
        self.clock = clock
    }

    func scheduleSnapshot(_ provider: Provider) {
        snapshotProvider = provider
    }

    func cancelPendingSnapshot() {
        snapshotProvider = nil
        scheduledTask?.cancel()
        scheduledTask = nil
    }

    private func makeSnapshot() {
        guard let newSnapshot = snapshotProvider?.value else { return }
        snapshots.append(newSnapshot)
        snapshots = Array(snapshots.suffix(maxCount))
    }
}
