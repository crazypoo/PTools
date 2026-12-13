//
//  PTDecimalSafety.swift
//  PToolsCore
//
// English: Explicit Decimal validation and rounding helpers for value-only APIs.
// Español: Helpers explícitos de validación y redondeo Decimal para APIs de solo valores.
// 中文：为值类型 API 提供显式的 Decimal 校验、除法和舍入辅助能力。
//

import Foundation

public enum PTDecimalError: Error, Sendable, Equatable {
    case nonFinite
    case divideByZero
    case invalidScale
}

public enum PTDecimalSafety {
    public static func validate(_ value: Decimal) throws -> Decimal {
        guard value.isFinite else { throw PTDecimalError.nonFinite }
        return value
    }

    public static func rounded(_ value: Decimal,
                               scale: Int16,
                               mode: NSDecimalNumber.RoundingMode = .plain) throws -> Decimal {
        guard (0...38).contains(Int(scale)) else { throw PTDecimalError.invalidScale }
        _ = try validate(value)
        let handler = NSDecimalNumberHandler(roundingMode: mode,
                                             scale: scale,
                                             raiseOnExactness: false,
                                             raiseOnOverflow: true,
                                             raiseOnUnderflow: true,
                                             raiseOnDivideByZero: true)
        let result = NSDecimalNumber(decimal: value).rounding(accordingToBehavior: handler)
        return try validate(result.decimalValue)
    }

    public static func divided(_ lhs: Decimal,
                               by rhs: Decimal,
                               scale: Int16? = nil,
                               mode: NSDecimalNumber.RoundingMode = .plain) throws -> Decimal {
        _ = try validate(lhs)
        _ = try validate(rhs)
        guard rhs != .zero else { throw PTDecimalError.divideByZero }
        let handler: NSDecimalNumberHandler?
        if let scale {
            guard (0...38).contains(Int(scale)) else { throw PTDecimalError.invalidScale }
            handler = NSDecimalNumberHandler(roundingMode: mode,
                                             scale: scale,
                                             raiseOnExactness: false,
                                             raiseOnOverflow: true,
                                             raiseOnUnderflow: true,
                                             raiseOnDivideByZero: true)
        } else {
            handler = nil
        }
        let lhsNumber = NSDecimalNumber(decimal: lhs)
        let rhsNumber = NSDecimalNumber(decimal: rhs)
        let result = handler.map { lhsNumber.dividing(by: rhsNumber, withBehavior: $0) }
            ?? lhsNumber.dividing(by: rhsNumber)
        return try validate(result.decimalValue)
    }

    public static func isDivisible(_ lhs: Decimal, by rhs: Decimal) throws -> Bool {
        _ = try validate(lhs)
        _ = try validate(rhs)
        guard rhs != .zero else { throw PTDecimalError.divideByZero }
        var left = lhs
        var right = rhs
        var quotient = Decimal()
        NSDecimalDivide(&quotient, &left, &right, .plain)

        // Decimal has no public remainder operator on every supported SDK. Round the
        // quotient toward zero, multiply it back, and compare in Decimal space so the
        // check does not pass through a lossy Double conversion.
        var integralQuotient = Decimal()
        NSDecimalRound(&integralQuotient, &quotient, 0, .down)
        var product = Decimal()
        NSDecimalMultiply(&product, &integralQuotient, &right, .plain)
        return product == lhs
    }
}

