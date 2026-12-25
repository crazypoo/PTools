//
//  Bundle+PTEX.swift
//  PooTools_Example
//
//  Created by jax on 2022/10/14.
//  Copyright © 2022 crazypoo. All rights reserved.
//

import UIKit

private final class PTResourceBundleAnchor: NSObject {}

/// Canonical resource owner for SwiftPM and framework hosts.
/// The framework-bundle fallback is platform-required for non-package hosts;
/// feature callers never select a bundle by distribution mechanism.
public enum PTResourceResolver {
    // PLATFORM_REQUIRED: a framework host has no Bundle.module accessor.
    private static let legacyResourceBundleName = "PooToolsResource"

    public static let bundle: Bundle = {
#if SWIFT_PACKAGE
        return Bundle.module
#else
        let frameworkBundle = Bundle(for: PTResourceBundleAnchor.self)
        let candidates = [frameworkBundle, Bundle.main]
        for candidate in candidates {
            if let url = candidate.url(forResource: legacyResourceBundleName, withExtension: "bundle"),
               let resourceBundle = Bundle(url: url) {
                return resourceBundle
            }
        }
        return frameworkBundle
#endif
    }()

    public static func resourcePath(forResource name: String, ofType type: String?) -> String? {
        let candidates = [bundle, Bundle.main]
        for candidate in candidates {
            if let path = candidate.path(forResource: name, ofType: type) {
                return path
            }
        }
        return nil
    }

    @MainActor
    public static func image(named name: String) -> UIImage {
        let candidates = [bundle, Bundle.main]
        for candidate in candidates {
            if let image = UIImage(named: name, in: candidate, compatibleWith: nil) {
                return image
            }
        }
        PTNSLogConsole("[PTResourceResolver] missing image: \(name)",
                       levelType: .warning,
                       loggerType: .utils)
        return UIImage()
    }
}

public extension Bundle {
    @MainActor class func bundleResource(bundle:String,resourceName:String,type:String) -> String? {
        if let path = PTResourceResolver.bundle.path(forResource: bundle, ofType: "bundle"),
           let nestedBundle = Bundle(path: path) {
            return nestedBundle.path(forResource: resourceName, ofType: type)
        }
        return PTResourceResolver.resourcePath(forResource: resourceName, ofType: type)
    }
    
    class func appScheme() -> [String] {
        let bundleURL = Bundle.main.bundleURL
        let plistPath = bundleURL.appendingPathComponent("Info.plist")
        if let plistData = try? Data(contentsOf: plistPath),let plist = try? PropertyListSerialization.propertyList(from:plistData,options: [],format: nil) as? [String:Any] {
            if let scheme = plist["CFBundleURLTypes"] as? [[String:Any]] {
                var schemeArr = [String]()
                scheme.enumerated().forEach { index,value in
                    if let schemes = value["CFBundleURLSchemes"] as? [String] {
                        schemes.enumerated().forEach { index,value in
                            schemeArr.append(value)
                        }
                    }
                }
                return schemeArr
            }
        }
        return []
    }
    
    // MARK: 读取项目本地文件数据
    /// 读取项目本地文件数据
    /// - Parameters:
    ///   - fileName: 文件名字
    ///   - type: 资源类型
    /// - Returns: 返回对应URL
    static func readLocalData(_ fileName: String, _ type: String) -> URL? {
        guard let path = Bundle.main.path(forResource: fileName, ofType: type) else {
            return nil
        }
        return URL(fileURLWithPath: path)
    }
}
