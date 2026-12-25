//
//  UINavigationBar+PTEX.swift
//  PooTools_Example
//
//  Created by Macmini on 2022/6/14.
//  Copyright © 2022 crazypoo. All rights reserved.
//

import UIKit

// MARK: - UINavigationBar扩展,获得渐变颜色效果
public extension UINavigationBar {
    
    /**
        Change font of title.
     
     - parameter font: New font of title.
     */
    func setTitleFont(_ font: UIFont) {
        titleTextAttributes = [.font: font]
    }
    
    /**
        Change color of title.
     
     - parameter color: New color of title.
     */
    func setTitleColor(_ color: UIColor) {
        titleTextAttributes = [.foregroundColor: color]
    }
    
    /**
        Change background and title colors.
     
     - parameter backgroundColor: New background color of navigation.
     - parameter textColor: New text color of title.
     */
    func setColors(backgroundColor: UIColor, textColor: UIColor) {
        isTranslucent = false
        self.backgroundColor = backgroundColor
        barTintColor = backgroundColor
        setBackgroundImage(UIImage(), for: .default)
        tintColor = textColor
        titleTextAttributes = [.foregroundColor: textColor]
    }
    
    /**
        Make transparent of background of navigation.
     */
    func makeTransparent() {
        isTranslucent = true
        backgroundColor = .clear
        barTintColor = .clear
        setBackgroundImage(UIImage(), for: .default)
        shadowImage = UIImage()
    }

    /// Applies a background gradient with the given colors
    func apply(gradient colors : [UIColor]) {
        var frameAndStatusBar: CGRect = bounds
        frameAndStatusBar.size.height += CGFloat.statusBarHeight() // add 20 to account for the status bar
        setBackgroundImage(UINavigationBar.gradient(size: frameAndStatusBar.size, colors: colors), for: .default)
    }
    
    /// Creates a gradient image with the given settings
    static func gradient(size : CGSize, 
                         colors : [UIColor]) -> UIImage? {
        guard size.width.isFinite, size.height.isFinite,
              size.width > 0, size.height > 0,
              size.width * size.height <= 16_777_216,
              !colors.isEmpty else { return nil }

        let gradientColors = colors.count == 1 ? [colors[0], colors[0]] : colors
        let locations: [CGFloat]
        if gradientColors.count == 1 {
            locations = [0]
        } else {
            let divisor = CGFloat(gradientColors.count - 1)
            locations = gradientColors.indices.map { CGFloat($0) / divisor }
        }
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                        colors: (gradientColors.map { $0.cgColor } as NSArray) as CFArray,
                                        locations: locations) else { return nil }

        let format = UIGraphicsImageRendererFormat()
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            context.cgContext.drawLinearGradient(gradient,
                                                 start: .zero,
                                                 end: CGPoint(x: size.width, y: 0),
                                                 options: [])
        }
    }
    
    /**
        Set appearance for navigation bar.
     */
    func setAppearance(_ value: NavigationBarAppearance) {
        standardAppearance = value.standardAppearance
        scrollEdgeAppearance = value.scrollEdgeAppearance
    }
    
    /**
        Appearance cases.
     */
    enum NavigationBarAppearance {
        
        case transparentAlways
        case transparentStandardOnly
        case opaqueAlways
        
        @MainActor var standardAppearance: UINavigationBarAppearance {
            let appearance = UINavigationBarAppearance()
            switch self {
            case .transparentAlways:
                appearance.configureWithTransparentBackground()
                return appearance
            case .transparentStandardOnly:
                appearance.configureWithDefaultBackground()
                return appearance
            case .opaqueAlways:
                appearance.configureWithDefaultBackground()
                return appearance
            }
        }
        
        @MainActor var scrollEdgeAppearance: UINavigationBarAppearance {
            let appearance = UINavigationBarAppearance()
            switch self {
            case .transparentAlways:
                appearance.configureWithTransparentBackground()
                return appearance
            case .transparentStandardOnly:
                appearance.configureWithTransparentBackground()
                return appearance
            case .opaqueAlways:
                appearance.configureWithDefaultBackground()
                return appearance
            }
        }
    }
}
