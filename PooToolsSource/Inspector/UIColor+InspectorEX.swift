//
//  UIColor+InspectorEX.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 10/13/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit

extension UIColor {
    /// Creates an Inspector-local color from a hexadecimal RGB/RGBA value.
    ///
    /// Keeping this initializer in the Inspector target replaces the legacy
    /// PTools color-category dependency that previously supplied `UIColor(hex:)`.
    convenience init(hex: UInt64, useAlpha alphaChannel: Bool = false) {
        let mask = UInt64(0xFF)
        let cappedHex = !alphaChannel && hex > 0xFFFFFF ? 0xFFFFFF : hex

        let redValue = (cappedHex >> (alphaChannel ? 24 : 16)) & mask
        let greenValue = (cappedHex >> (alphaChannel ? 16 : 8)) & mask
        let blueValue = (cappedHex >> (alphaChannel ? 8 : 0)) & mask
        let alphaValue = alphaChannel ? cappedHex & mask : 0xFF

        self.init(
            red: CGFloat(redValue) / 255,
            green: CGFloat(greenValue) / 255,
            blue: CGFloat(blueValue) / 255,
            alpha: CGFloat(alphaValue) / 255
        )
    }

    /// Returns the color as an RGB or RGBA hexadecimal string.
    ///
    /// This local implementation keeps Inspector independent from the legacy
    /// PTools color-category target.
    var hex: String? {
        var red: CGFloat = .zero
        var green: CGFloat = .zero
        var blue: CGFloat = .zero
        var alpha: CGFloat = .zero

        if getRed(&red, green: &green, blue: &blue, alpha: &alpha) == false {
            var white: CGFloat = .zero
            guard getWhite(&white, alpha: &alpha) else { return nil }
            red = white
            green = white
            blue = white
        }

        let components = [red, green, blue, alpha]
        guard components.allSatisfy({ $0.isFinite }) else { return nil }

        let redValue = Int((red * 255).rounded()).clamped(to: 0...255)
        let greenValue = Int((green * 255).rounded()).clamped(to: 0...255)
        let blueValue = Int((blue * 255).rounded()).clamped(to: 0...255)
        let alphaValue = Int((alpha * 255).rounded()).clamped(to: 0...255)

        if alphaValue == 255 {
            return String(format: "#%02lX%02lX%02lX", redValue, greenValue, blueValue)
        }

        return String(format: "#%02lX%02lX%02lX%02lX", redValue, greenValue, blueValue, alphaValue)
    }

    convenience init?(cgColor: CGColor?) {
        guard let cgColor = cgColor else {
            return nil
        }

        self.init(cgColor: cgColor)
    }
    
    var contrasting: UIColor {
        let ciColor = CIColor(color: self)

        let compRed: CGFloat = ciColor.red * 0.299
        let compGreen: CGFloat = ciColor.green * 0.587
        let compBlue: CGFloat = ciColor.blue * 0.114

        // Counting the perceptive luminance - human eye favors green color...
        let luminance = (compRed + compGreen + compBlue)

        // bright colors - black font
        // dark colors - white font
        let col: CGFloat = luminance < 0.55 ? 0 : 1

        return UIColor(red: col, green: col, blue: col, alpha: ciColor.alpha)
    }

    /// Returns a color blended toward white by the supplied amount.
    func lightened(amount: CGFloat = 0.2) -> UIColor {
        adjustedTowardWhite(by: amount)
    }

    /// Returns a color blended toward black by the supplied amount.
    func darkened(amount: CGFloat = 0.2) -> UIColor {
        adjustedTowardBlack(by: amount)
    }

    /// Compatibility spelling used by the Inspector's default color scheme.
    func darken(by amount: CGFloat = 0.2) -> UIColor {
        darkened(amount: amount)
    }

    private func adjustedTowardWhite(by amount: CGFloat) -> UIColor {
        guard let components = inspectorRGBA else { return self }
        let factor = Swift.min(Swift.max(amount.isFinite ? amount : 0, 0), 1)

        return UIColor(
            red: components.red + (1 - components.red) * factor,
            green: components.green + (1 - components.green) * factor,
            blue: components.blue + (1 - components.blue) * factor,
            alpha: components.alpha
        )
    }

    private func adjustedTowardBlack(by amount: CGFloat) -> UIColor {
        guard let components = inspectorRGBA else { return self }
        let factor = 1 - Swift.min(Swift.max(amount.isFinite ? amount : 0, 0), 1)

        return UIColor(
            red: components.red * factor,
            green: components.green * factor,
            blue: components.blue * factor,
            alpha: components.alpha
        )
    }

    private var inspectorRGBA: (red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat)? {
        var red: CGFloat = .zero
        var green: CGFloat = .zero
        var blue: CGFloat = .zero
        var alpha: CGFloat = .zero

        if getRed(&red, green: &green, blue: &blue, alpha: &alpha) {
            return (red, green, blue, alpha)
        }

        var white: CGFloat = .zero
        guard getWhite(&white, alpha: &alpha) else { return nil }
        return (white, white, white, alpha)
    }
}

private extension Int {
    func clamped(to range: ClosedRange<Int>) -> Int {
        Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}
