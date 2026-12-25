//
//  NSMutableArray+ShuffleEX.swift
//  Diou
//
//  Created by ken lam on 2021/10/9.
//  Copyright © 2021 DO. All rights reserved.
//

import UIKit

private extension NSMutableArray {
    /// Uses a bounded Fisher–Yates pass for both public shuffle entry points.
    /// The previous implementation used `0...(-1)` for an empty array and
    /// `% 0` on the final non-empty iteration; the copied-array variant also
    /// forgot to decrement its cursor.
    func pt_fisherYatesInPlace() {
        guard count > 1 else { return }

        for index in stride(from: count - 1, through: 1, by: -1) {
            let swapIndex = Int.random(in: 0...index)
            exchangeObject(at: index, withObjectAt: swapIndex)
        }
    }
}

public extension NSMutableArray {
    //MARK: 打亂原始內部數據的內容排序
    ///打亂原始內部數據的內容排序
    func shuffle() {
        pt_fisherYatesInPlace()
    }
    
    func randomizedArray() -> NSMutableArray {
        let results = NSMutableArray(array: self)
        results.pt_fisherYatesInPlace()
        return results
    }
}
