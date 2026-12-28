//
//  BinaryFloatingPoint+InspectorEX.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 10/13/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit

extension BinaryFloatingPoint {
    func toString(prepending: String? = nil, appending: String? = nil, separator: String = "") -> String {
        let value = Double(self)
        guard value.isFinite else { return .init() }

        let formatter = NumberFormatter()
        formatter.maximumFractionDigits = 2
        formatter.numberStyle = .decimal
        guard let formattedNumber = formatter.string(from: NSNumber(value: value)) else {
            return String()
        }

        return formattedNumber.string(prepending: prepending, appending: appending, separator: separator)
    }
}
