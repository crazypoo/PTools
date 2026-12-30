//
//  PTUserDefaultKeysAndValues.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 23/11/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import UIKit
#if SWIFT_PACKAGE
import ptools
#endif

@MainActor
class PTUserDefaultKeysAndValues: NSObject {
    static let shares = PTUserDefaultKeysAndValues()
    
    var showAllUserDefaultsKeys:Bool = false
    
    func keyAndValues() -> [[String:Any]] {
        var kAndV = [[String:Any]]()
        let keys: [String] = {
            
            if showAllUserDefaultsKeys {
                return UserDefaults.standard.dictionaryRepresentation().map { $0.key }
            }
            
            // Show keys the developer has added to the app (+ LocalConsole keys), excluding all of Apple's keys.
            if let bundle: String = Bundle.main.bundleIdentifier {
                let preferencePath: String = NSHomeDirectory() + "/Library/Preferences/\(bundle).plist"
                
                // English: Plist keys are untrusted input and must be validated before use.
                // Español: Las claves del plist son datos no confiables y deben validarse antes de usarse.
                // 中文：plist 键属于不可信输入，使用前必须经过类型校验。
                let _keys = NSDictionary(contentsOfFile: preferencePath)?.allKeys.compactMap { $0 as? String } ?? []
                
                return _keys.filter {
                    !$0.contains("LocalConsole.")
                }
            }
            
            return []
        }()
        
        for key in keys.sorted(by: { $0.lowercased() < $1.lowercased() }) {
            // Browsing must be read-only.  Legacy code deleted LocalConsole_
            // keys while enumerating, which made opening this Debug screen a
            // destructive operation.
            guard !key.contains("LocalConsole_") else { continue }
            
            if let value = UserDefaults.standard.value(forKey: key) {
                kAndV.append([key:value])
            }
        }
        return kAndV
    }
}
