//
//  Array+InspectorEX.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 10/13/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit
import Foundation

extension Array {
    func inserting(_ newElement: Element, at index: Int) -> [Element] {
        guard index >= 0, index <= count else { return self }
        var copy = self
        copy.insert(newElement, at: index)
        return copy
    }
}

extension Array where Element == InspectorElementLibraryProtocol {
    func formItems(for object: NSObject?) -> InspectorElementSections {
        guard let object = object else { return [] }

        return object._classesForCoder
            .flatMap { aClass in
                self
                    .filter { $0.targetClass == aClass }
                    .flatMap { $0.sections(for: object) }
            }
    }
}

extension Array where Element == UIKeyCommand {
    @MainActor func sortedByInputKey() -> Self {
        var copy = self
        copy.sort { lhs, rhs -> Bool in
            switch (lhs.input, rhs.input) {
            case let (lhs?, rhs?):
                return lhs < rhs
            case (nil, nil):
                return false
            case (nil, _?):
                return false
            case (_?, nil):
                return true
            }
        }

        return copy
    }
}

extension Array where Element: Equatable {
    func uniqueValues() -> Self {
        var uniqueValues = Self()
        forEach { item in
            if !uniqueValues.contains(item) {
                uniqueValues += [item]
            }
        }

        return uniqueValues
    }
}
