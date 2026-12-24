//
//  CGSize+PTEX.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 19/3/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import UIKit

public extension CGSize {
    
    static let SwitchSize = CGSizeMake(51, 31)
    
    static func from(archivedData data: Data) throws -> CGSize {
        let unarchiver = try NSKeyedUnarchiver(forReadingFrom: data)
        unarchiver.requiresSecureCoding = true
        defer { unarchiver.finishDecoding() }
        guard let size = unarchiver.decodeObject(of: [NSValue.self],
                                                 forKey: NSKeyedArchiveRootObjectKey) as? NSValue else {
            throw CocoaError(.coderReadCorrupt)
        }
        return size.cgSizeValue
    }
    
    static func archiveData() throws -> Data {
        try CGSize.zero.archiveData()
    }

    /// Securely archives this value as an allow-listed NSValue.
    func archiveData() throws -> Data {
        guard width.isFinite, height.isFinite else {
            throw CocoaError(.coderInvalidValue)
        }
        let archiver = NSKeyedArchiver(requiringSecureCoding: true)
        archiver.encode(NSValue(cgSize: self), forKey: NSKeyedArchiveRootObjectKey)
        archiver.finishEncoding()
        return archiver.encodedData
    }
    
    init(side: CGFloat) {
        self.init(width: side, height: side)
    }

    var aspectRatio: CGFloat {
        guard width != .zero, height != .zero else { return .zero }
        return width / height
    }
    
    var maxDimension: CGFloat { max(width, height) }
    var minDimension: CGFloat { min(width, height) }
    
    func resize(newWidth: CGFloat) -> CGSize {
        let scaleFactor = newWidth / width
        let newHeight = height * scaleFactor
        return CGSize(width: newWidth, height: newHeight)
    }
    
    func resize(newHeight: CGFloat) -> CGSize {
        let scaleFactor = newHeight / height
        let newWidth = width * scaleFactor
        return CGSize(width: newWidth, height: newHeight)
    }
    
    var toString: String {
        return "\(width),\(height)"
    }
    
    static func from(string: String) -> CGSize? {
        let components = string.split(separator: ",")
        guard components.count == 2,
              let width = Double(components[0]),
              let height = Double(components[1]) else {
            return nil
        }
        return CGSize(width: width, height: height)
    }
}

extension CGSize: PTNumberValueAdapterable {
    public typealias PTNumberValueAdapterType = CGSize
    public var adapter: CGSize {
        let scale:CGFloat = PTNumberValueAdapter.share.currentScale
        let width = width * scale
        let height = height * scale
        return CGSize(width: width, height: height)
    }
}
