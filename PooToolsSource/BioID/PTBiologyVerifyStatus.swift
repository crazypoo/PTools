//
//  PTBiologyVerifyStatus.swift
//  PooTools
//
//  Canonical result contract for biometric and protected-keychain operations.
//

import Foundation

@objc public enum PTBiologyVerifyStatus: Int, Sendable {
    case success
    case duplicateItem
    case itemNotFound
    case keyboardIDNotFound
    case touchIDNotFound
    case alertCancel
    case passwordKilled
    case unknown
    case keyboardCancel
    case keyboardTouchID
    case touchIDNotOpen
    case failed
    case systemCancel
    case domainStateChanged
}
