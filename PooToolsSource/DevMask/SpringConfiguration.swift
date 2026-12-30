//
//  File.swift
//  
//
//  Created by Anton Barkov on 29.03.2023.
//

import Foundation
#if SWIFT_PACKAGE
import ptools
#endif

public struct SpringConfiguration : Sendable {
    /// Controls how fast the spring motion oscillates.
    /// The higher the value, the faster the object moves towards equilibrium.
    public var angularFrequency: Float
    /// Controls how fast the spring motion decays.
    /// The lower the value, the less velocity is lost upon each oscillation. The value must range from 0 to 1.
    public var dampingRatio: Float

    public static let `default` = Self(angularFrequency: 7.5, dampingRatio: 0.5)
    
    public init(angularFrequency: Float, dampingRatio: Float) {
        self.angularFrequency = angularFrequency.isFinite ? max(0.1, min(100, angularFrequency)) : Self.default.angularFrequency
        // The closed-form solver below is for the under-damped case.  Clamp
        // invalid/critical values instead of producing NaN coefficients.
        self.dampingRatio = dampingRatio.isFinite ? max(0, min(0.99, dampingRatio)) : Self.default.dampingRatio
    }
}
