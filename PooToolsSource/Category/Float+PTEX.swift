//
//  Float+PTEX.swift
//  PooTools_Example
//
//  Created by Macmini on 2022/6/21.
//  Copyright © 2022 crazypoo. All rights reserved.
//

import Foundation

extension Float: PTProtocolCompatible {}

public extension Float {
    //MARK: 单精度的随机数
    ///单精度的随机数
    static func randomFloatNumber(lower: Float = 0,
                                  upper: Float = 100) -> Float {
        guard lower.isFinite, upper.isFinite else { return 0 }
        let bounds = min(lower, upper)...max(lower, upper)
        return Float.random(in: bounds)
    }
    
    func floatToPlayTimeString() ->String {
        guard isFinite, self > 0 else { return "0:00" }
        // Round up once, then split the normalized total. This carries 59.x
        // to 1:00 instead of producing an invalid 0:60.
        let roundedSeconds = min(Double(self).rounded(.up), Double(Int.max - 1))
        let totalSeconds = max(0, Int(roundedSeconds))
        let seconds = totalSeconds % 60
        let totalMinutes = totalSeconds / 60
        let minutes = totalMinutes % 60
        let hours = totalMinutes / 60
        if hours > 0 {
            return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", totalMinutes, seconds)
    }
    
    var cgFloat: CGFloat {
        return CGFloat(self)
    }
}

public extension PTPOP where Base == Float {

    //MARK:  浮点数四舍五入
    ///浮点数四舍五入
    /// - Parameters:
    ///   - places: 小数保留的位数
    /// - Returns: 保留后的小数
    func roundTo(places: Int) -> Float {
        let divisor = pow(10.0, Float(places))
        return (base * divisor).rounded() / divisor
    }
    
    //MARK: 一个数字四舍五入返回(建议使用这个)
    ///一个数字四舍五入返回(建议使用这个)
    /// - Parameters:
    ///   - value: 值
    ///   - scale: 保留小数的位数
    /// - Returns: 四舍五入返回结果
    func rounding(scale: Int16 = 1) -> Float {
        let value = NSDecimalNumberHandler.pt.rounding(value: base, scale: scale)
        return value.floatValue
    }
}

// MARK: - BinaryFloatingPoint扩展
public extension BinaryFloatingPoint {

    /// English: Converts any binary floating-point value to Float for legacy call sites.
    /// Español: Convierte cualquier valor de coma flotante binaria a Float para llamadas heredadas.
    /// 中文：将任意二进制浮点值转换为 Float，兼容历史调用点。
    var float: Float { Float(self) }

    /// English: Converts a binary floating-point value to Int using truncation toward zero.
    /// Español: Convierte un valor de coma flotante binaria a Int truncando hacia cero.
    /// 中文：将二进制浮点值向零截断转换为 Int。
    var int: Int {
        let value = Double(self)
        guard value.isFinite else { return value.sign == .minus ? Int.min : Int.max }
        if value >= Double(Int.max) { return Int.max }
        if value <= Double(Int.min) { return Int.min }
        return Int(value)
    }
    
    ///    截取二进制浮点数
    ///
    ///    let num = 3.1415927
    ///    num.rounded(3, rule: .up) -> 3.142
    ///    num.rounded(3, rule: .down) -> 3.141
    ///    num.rounded(2, rule: .awayFromZero) -> 3.15
    ///    num.rounded(4, rule: .towardZero) -> 3.1415
    ///    num.rounded(-1, rule: .toNearestOrEven) -> 3
    ///
    /// - Parameters:
    ///   - places: The expected number of decimal places.
    ///   - rule: The rounding rule to use.
    /// - Returns: The rounded value.
    func rounded(_ places: Int, rule: FloatingPointRoundingRule = .up) -> Self {
        let factor = Self(pow(10.0, Double(min(max(0, places), 18))))
        guard factor.isFinite, self.isFinite else { return self }
        return (self * factor).rounded(rule) / factor
    }
}

extension Float: PTNumberValueAdapterable {
    public typealias PTNumberValueAdapterType = Float
    public var adapter: Float {
        let scale = PTNumberValueAdapter.share.currentScale
        let value:Float = self * Float(scale)
        return value

    }
}
