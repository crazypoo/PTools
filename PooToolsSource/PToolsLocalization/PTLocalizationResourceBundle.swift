//
//  PTLocalizationResourceBundle.swift
//  PToolsLocalization
//
//  Foundation-only owner for PTools' runtime String Catalog.
//

import Foundation

/// The single SwiftPM resource owner for PTools runtime text.
/// UIKit-facing language observation remains in the `ptools` target.
public enum PTLocalizationResourceBundle {
    public static let bundle: Bundle = .module
    public static let tableName = "Localizable"
    public static let supportedLanguages = PTLocalizationCore.supportedLanguages
}
