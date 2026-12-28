//
//  WeekObject.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 10/13/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit

public final class Weak<Object: AnyObject>: Hashable {
    private let objectIdentifier: ObjectIdentifier
    public private(set) weak var weakReference: Object?

    public init(_ object: Object) {
        objectIdentifier = ObjectIdentifier(object)
        weakReference = object
    }

    public convenience init?(_ object: Object?) {
        guard let object = object else { return nil }
        self.init(object)
    }

    /// The wrapper must not become equal to a new object that happens to reuse
    /// the same address after the original object has been released.
    public var isAlive: Bool { weakReference != nil }

    public static func == (lhs: Weak<Object>, rhs: Weak<Object>) -> Bool {
        guard lhs !== rhs,
              let left = lhs.weakReference,
              let right = rhs.weakReference else {
            return lhs === rhs
        }
        return ObjectIdentifier(left) == ObjectIdentifier(right)
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(objectIdentifier)
    }
}
