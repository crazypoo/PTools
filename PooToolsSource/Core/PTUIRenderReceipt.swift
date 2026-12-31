//
//  PTUIRenderReceipt.swift
//  PooTools
//
//  English: Immutable, payload-free render identity shared by high-frequency UI owners.
//  Español: Identidad de renderizado inmutable y sin payload compartida por propietarios de UI de alta frecuencia.
//  中文：高频 UI 所有者共用的不可变、无业务载荷渲染凭证。
//

import Foundation

/// A small immutable proof that a UI render belongs to the current owner state.
///
/// The receipt deliberately carries revisions and a stable owner identifier only;
/// it never retains UIKit objects, user content, URLs, or image data. Consumers can
/// capture it before starting asynchronous work and compare it before committing.
public struct PTUIRenderReceipt: Hashable, Sendable {
    public let ownerID: String
    public let contentRevision: UInt64
    public let styleRevision: UInt64
    public let layoutRevision: UInt64
    public let resourceRevision: UInt64

    public init(ownerID: String,
                contentRevision: UInt64 = 0,
                styleRevision: UInt64 = 0,
                layoutRevision: UInt64 = 0,
                resourceRevision: UInt64 = 0) {
        self.ownerID = ownerID
        self.contentRevision = contentRevision
        self.styleRevision = styleRevision
        self.layoutRevision = layoutRevision
        self.resourceRevision = resourceRevision
    }

    public static let empty = PTUIRenderReceipt(ownerID: "")
}
