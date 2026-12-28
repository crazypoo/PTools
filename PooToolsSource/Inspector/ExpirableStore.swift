//  PooTools_Example
//
//  Created by 邓杰豪 on 10/13/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import Foundation
#if SWIFT_PACKAGE
import PToolsCore
#endif

struct ExpirableStore<Value>: ExpirableProtocol {
    private let lifespan: TimeInterval
    private let clock: any PTWallClock

    private(set) var expirationDate: Date

    private var _wrappedValue: Value?

    var wrappedValue: Value? {
        get {
            isValid(at: clock.nowDate()) ? _wrappedValue : .none
        }
        set {
            _wrappedValue = newValue
            expirationDate = Self.makeExpirationDate(lifespan, clock: clock)
        }
    }

    init(_ value: Value? = .none, lifespan: TimeInterval,
         clock: any PTWallClock = PTSystemWallClock()) {
        self.lifespan = lifespan.isFinite ? max(0, lifespan) : 0
        self.clock = clock
        expirationDate = Self.makeExpirationDate(self.lifespan, clock: clock)
        _wrappedValue = value
    }

    private static func makeExpirationDate(_ lifespan: TimeInterval,
                                           clock: any PTWallClock) -> Date {
        clock.nowDate().addingTimeInterval(lifespan)
    }
}
