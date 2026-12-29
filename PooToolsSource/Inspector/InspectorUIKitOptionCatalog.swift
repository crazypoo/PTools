//
//  InspectorUIKitOptionCatalog.swift
//  PooTools
//
//  Inspector-local option lists for UIKit and MapKit values.
//

import MapKit
import UIKit

/// Inspector-owned option lists for framework values that are not `CaseIterable`.
///
/// Keeping these lists local avoids adding global protocol conformances to UIKit or
/// MapKit types. The order is intentionally the same as the previous Inspector
/// presentation order so stored option indexes and existing UI behavior remain
/// stable.
enum InspectorUIKitOptionCatalog {
    static let mapTypes: [MKMapType] = [
        .standard,
        .satellite,
        .hybrid,
        .satelliteFlyover,
        .hybridFlyover,
        .mutedStandard
    ]

    static let pointOfInterestCategories: [MKPointOfInterestCategory] = [
        .airport,
        .amusementPark,
        .aquarium,
        .atm,
        .bakery,
        .bank,
        .beach,
        .brewery,
        .cafe,
        .campground,
        .carRental,
        .evCharger,
        .fireStation,
        .fitnessCenter,
        .foodMarket,
        .gasStation,
        .hospital,
        .hotel,
        .laundry,
        .library,
        .marina,
        .movieTheater,
        .museum,
        .nationalPark,
        .nightlife,
        .park,
        .parking,
        .pharmacy,
        .police,
        .postOffice,
        .publicTransport,
        .restaurant,
        .restroom,
        .school,
        .stadium,
        .store,
        .theater,
        .university,
        .winery,
        .zoo
    ]

    static let constraintAxes: [NSLayoutConstraint.Axis] = [.horizontal, .vertical]
    static let constraintRelations: [NSLayoutConstraint.Relation] = [.lessThanOrEqual, .equal, .greaterThanOrEqual]
    static let textAlignments: [NSTextAlignment] = [.left, .center, .right, .justified, .natural]
    static let largeTitleDisplayModes: [UINavigationItem.LargeTitleDisplayMode] = [.automatic, .always, .never]
    static let tableSeparatorStyles: [UITableViewCell.SeparatorStyle] = [.none, .singleLine]
    static let tableStyles: [UITableView.Style] = [.plain, .grouped, .insetGrouped]
    static let activityIndicatorStyles: [UIActivityIndicatorView.Style] = [.large, .medium]
    static let barStyles: [UIBarStyle] = [.default, .black]
    static let blurStyles: [UIBlurEffect.Style] = [
        .regular,
        .prominent,
        .systemUltraThinMaterial,
        .systemThinMaterial,
        .systemMaterial,
        .systemThickMaterial,
        .systemChromeMaterial,
        .systemUltraThinMaterialLight,
        .systemThinMaterialLight,
        .systemMaterialLight,
        .systemThickMaterialLight,
        .systemChromeMaterialLight,
        .systemUltraThinMaterialDark,
        .systemThinMaterialDark,
        .systemMaterialDark,
        .systemThickMaterialDark,
        .systemChromeMaterialDark
    ]
    static let buttonTypes: [UIButton.ButtonType] = [
        .custom,
        .system,
        .detailDisclosure,
        .infoLight,
        .infoDark,
        .contactAdd,
        .close
    ]
    static let contentHorizontalAlignments: [UIControl.ContentHorizontalAlignment] = [
        .leading,
        .left,
        .center,
        .trailing,
        .right,
        .fill
    ]
    static let contentVerticalAlignments: [UIControl.ContentVerticalAlignment] = [.top, .center, .bottom, .fill]
    static let datePickerModes: [UIDatePicker.Mode] = [.time, .date, .dateAndTime, .countDownTimer]
    static let datePickerStyles: [UIDatePickerStyle] = [.automatic, .wheels, .compact, .inline]
    static let keyboardAppearances: [UIKeyboardAppearance] = [.default, .dark, .light]
    static let keyboardTypes: [UIKeyboardType] = [
        .default,
        .asciiCapable,
        .numbersAndPunctuation,
        .URL,
        .numberPad,
        .phonePad,
        .namePhonePad,
        .emailAddress,
        .decimalPad,
        .twitter,
        .webSearch,
        .asciiCapableNumberPad
    ]
    static let layoutPriorities: [UILayoutPriority] = [.fittingSizeLevel, .defaultLow, .defaultHigh, .required]
    static let modalPresentationStyles: [UIModalPresentationStyle] = [
        .automatic,
        .fullScreen,
        .pageSheet,
        .formSheet,
        .currentContext,
        .custom,
        .overFullScreen,
        .overCurrentContext,
        .popover,
        .none
    ]
    static let modalTransitionStyles: [UIModalTransitionStyle] = [.coverVertical, .flipHorizontal, .crossDissolve, .partialCurl]
    static let returnKeyTypes: [UIReturnKeyType] = [
        .default,
        .go,
        .google,
        .join,
        .next,
        .route,
        .search,
        .send,
        .yahoo,
        .done,
        .emergencyCall,
        .continue
    ]
    static let contentInsetAdjustmentBehaviors: [UIScrollView.ContentInsetAdjustmentBehavior] = [.automatic, .scrollableAxes, .never, .always]
    static let indicatorStyles: [UIScrollView.IndicatorStyle] = [.default, .black, .white]
    static let keyboardDismissModes: [UIScrollView.KeyboardDismissMode] = [.none, .onDrag, .interactive]
    static let semanticContentAttributes: [UISemanticContentAttribute] = [.unspecified, .playback, .spatial, .forceLeftToRight, .forceRightToLeft]
    static let stackAlignments: [UIStackView.Alignment] = [.fill, .leading, .firstBaseline, .center, .trailing, .lastBaseline]
    static let stackDistributions: [UIStackView.Distribution] = [.fill, .fillEqually, .fillProportionally, .equalSpacing, .equalCentering]
    static let switchStyles: [UISwitch.Style] = [.automatic, .checkbox, .sliding]
    static let autocapitalizationTypes: [UITextAutocapitalizationType] = [.none, .words, .sentences, .allCharacters]
    static let autocorrectionTypes: [UITextAutocorrectionType] = [.default, .no, .yes]
    static let textContentTypes: [UITextContentType] = [
        .name,
        .namePrefix,
        .givenName,
        .middleName,
        .familyName,
        .nameSuffix,
        .nickname,
        .jobTitle,
        .organizationName,
        .location,
        .fullStreetAddress,
        .streetAddressLine1,
        .streetAddressLine2,
        .addressCity,
        .addressState,
        .addressCityAndState,
        .sublocality,
        .countryName,
        .postalCode,
        .telephoneNumber,
        .emailAddress,
        .URL,
        .creditCardNumber,
        .username,
        .password,
        .newPassword,
        .oneTimeCode
    ]
    static let borderStyles: [UITextField.BorderStyle] = [.none, .line, .bezel, .roundedRect]
    static let textFieldViewModes: [UITextField.ViewMode] = [.never, .whileEditing, .unlessEditing, .always]
    static let smartDashesTypes: [UITextSmartDashesType] = [.default, .no, .yes]
    static let smartQuotesTypes: [UITextSmartQuotesType] = [.default, .no, .yes]
    static let spellCheckingTypes: [UITextSpellCheckingType] = [.default, .no, .yes]
    static let autoresizingMasks: [UIView.AutoresizingMask] = [
        .flexibleLeftMargin,
        .flexibleWidth,
        .flexibleRightMargin,
        .flexibleTopMargin,
        .flexibleHeight,
        .flexibleBottomMargin
    ]
    static let contentModes: [UIView.ContentMode] = [
        .scaleToFill,
        .scaleAspectFit,
        .scaleAspectFill,
        .redraw,
        .center,
        .top,
        .bottom,
        .left,
        .right,
        .topLeft,
        .topRight,
        .bottomLeft,
        .bottomRight
    ]
    static let keyModifierFlags: [UIKeyModifierFlags] = [.alphaShift, .shift, .control, .alternate, .command, .numericPad]
}
