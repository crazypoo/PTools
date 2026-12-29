//  PooTools_Example
//
//  Created by 邓杰豪 on 10/13/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import MapKit
import UIKit
import WebKit
#if SWIFT_PACKAGE
import PToolsSymbols
#endif

extension ViewHierarchyElementIconProvider {
    @MainActor static let `default` = ViewHierarchyElementIconProvider { object in

        guard let object = object else { return .missingSymbol }

        guard let view = object as? UIView else {
            switch object {
            case is UISearchController:
                return .searchController

            case is UIPageViewController:
                return .pageViewController

            case is UINavigationController:
                return .navigationController

            case is UICollectionViewController:
                return .collectionViewController

            case is UITableViewController:
                return .tableViewController

            case is UITabBarController:
                return .tabBarController

            default:
                return .nsObject
            }
        }

        guard view.isHidden == false else { return .hiddenViewSymbol }

        switch view {
        case let window as UIWindow:
            if window._className.contains("Keyboard") { return .keyboardWindow }
            if window.isKeyWindow { return .keyWindow }
            return .window

        case is UIActivityIndicatorView:
            return .activityIndicatorView

        case is UISlider:
            return .slider

        case is UIDatePicker:
            return .datePicker

        case is UISwitch:
            return .toggle

        case is UIButton,
             is UIControl where view._className.contains("Button"):
            return .button

        case let imageView as UIImageView:
            guard let image = imageView.isHighlighted ? imageView.highlightedImage : imageView.image else {
                return .imageView
            }
            return image

        case is UISegmentedControl:
            return .segmentedControl

        case let stackView as UIStackView:
            return stackView.axis == .horizontal ? .horizontalStack : .verticalStack

        case is UILabel:
            return .staticText

        case is UITextField:
            return .textField

        case is UITextView:
            return .textView

        case is WKWebView:
            return .webView

        case is UICollectionView:
            return .collectionView

        case is UITableView:
            return .tableView

        case is UIScrollView:
            return .scrollView

        case is UINavigationBar:
            return .navigationBar

        case is UITabBar:
            return .tabBar

        case is UIToolbar:
            return .toolbar

        case is UIControl:
            return .control

        case is MKMapView:
            return .mapView

        case let view:
            if view._className == "CGDrawingView" { return .staticText }
            if view._className.contains("Effects") { return .init(.wandAndStars) }
            if view.children.isEmpty { return .emptyViewSymbol }
            if view._className.contains("Background") { return .icon("BackgroundView-32_Normal") }
            if view._className.contains("DropShadow") { return .icon("DropShadow-32_Normal") }
            if view._className.contains("Label") { return .staticText }
            if view._className.contains("TransitionView") { return .icon("UITransitionView-32_Normal") }
            return .containerViewSymbol
        }
    }
}

private extension UIImage {
    static let activityIndicatorView: UIImage = UIImage(.cursorarrow.rays,weight: .bold)
    static let button: UIImage = UIImage(.hand.tapFill)
    static let collectionView: UIImage = UIImage.pt_symbol(.squareGrid3x1BelowLineGrid1x2) ?? UIImage()
    static let collectionViewController: UIImage = UIImage(.square.grid_3x3)
    @MainActor static let containerViewSymbol: UIImage = .inspectorSafeIcon(
        "filled-view-32_Normal",
        fallback: UIImage(systemName: "rectangle") ?? UIImage()
    )
    static let control: UIImage = UIImage.pt_symbol(.dialMinFill) ?? UIImage()
    @MainActor static let datePicker: UIImage = .inspectorSafeIcon(
        "UIDatePicker_32_Normal",
        fallback: UIImage(systemName: "calendar") ?? UIImage()
    )
    @MainActor static let emptyViewSymbol: UIImage = .inspectorSafeIcon(
        "EmptyView-32_Normal",
        fallback: UIImage(systemName: "rectangle.dashed") ?? UIImage()
    )
    @MainActor static let horizontalStack: UIImage = .inspectorSafeIcon(
        "HStack-32_Normal",
        fallback: UIImage(systemName: "rectangle.split.3x1") ?? UIImage()
    )
    static let imageView: UIImage = UIImage(.photo)
    @MainActor static let keyWindow: UIImage = .inspectorSafeIcon(
        "Key-UIWindow-32_Normal",
        fallback: UIImage(systemName: "key.fill") ?? UIImage()
    )
    static let keyboardWindow: UIImage = UIImage(.keyboard.macwindow,weight: .regular)
    static let mapView: UIImage = UIImage(.map)
    @MainActor static let navigationBar: UIImage = .inspectorSafeIcon(
        "NavigationBar-32_Normal",
        fallback: UIImage(systemName: "rectangle.topthird.inset.filled") ?? UIImage()
    )
    static let navigationController: UIImage = UIImage(.chevron.leftSquare)
    static let nsObject: UIImage = UIImage(.shippingbox,weight:.regular)
    @MainActor static let pageViewController: UIImage = .inspectorSafeIcon(
        "UIPageViewController",
        fallback: UIImage(systemName: "rectangle.on.rectangle") ?? UIImage()
    )
    @MainActor static let scrollView: UIImage = .inspectorSafeIcon(
        "UIScrollView_32_Normal",
        fallback: UIImage(systemName: "scroll") ?? UIImage()
    )
    @MainActor static let searchController: UIImage = .inspectorSafeIcon(
        "UISearchController",
        fallback: UIImage(systemName: "magnifyingglass") ?? UIImage()
    )
    @MainActor static let segmentedControl: UIImage = .inspectorSafeIcon(
        "UISegmentedControl_32_Normal",
        fallback: UIImage(systemName: "rectangle.split.3x1") ?? UIImage()
    )
    @MainActor static let slider: UIImage = .inspectorSafeIcon(
        "UISlider_32_Normal",
        fallback: UIImage(systemName: "slider.horizontal.3") ?? UIImage()
    )
    static let staticText: UIImage = UIImage(.textformat.abc,weight:.bold)
    @MainActor static let tabBar: UIImage = .inspectorSafeIcon(
        "TabbedView-32_Normal",
        fallback: UIImage(systemName: "menubar.arrow.up.rectangle") ?? UIImage()
    )
    @MainActor static let tabBarController: UIImage = .inspectorSafeIcon(
        "TabbedView-32_Normal",
        fallback: UIImage(systemName: "menubar.arrow.up.rectangle") ?? UIImage()
    )
    static let tableView: UIImage = UIImage(.square.fillTextGrid_1x2)
    @MainActor static let tableViewController: UIImage = .inspectorSafeIcon(
        "UITableViewController",
        fallback: UIImage(systemName: "tablecells") ?? UIImage()
    )
    static let textField: UIImage = (UIImage.pt_symbol(.characterTextbox) ?? UIImage()).applyingSymbolConfiguration(.init(weight: .bold)) ?? UIImage()
    static let textView: UIImage = UIImage(.textformat.abcDottedunderline,weight:.bold)
    @MainActor static let toggle: UIImage = .inspectorSafeIcon(
        "Toggle-32_Normal",
        fallback: UIImage(systemName: "switch.2") ?? UIImage()
    )
    @MainActor static let toolbar: UIImage = .inspectorSafeIcon(
        "UIToolbar-32_Normal",
        fallback: UIImage(systemName: "rectangle.bottomthird.inset.filled") ?? UIImage()
    )
    @MainActor static let verticalStack: UIImage = .inspectorSafeIcon(
        "VStack-32_Normal",
        fallback: UIImage(systemName: "rectangle.split.1x3") ?? UIImage()
    )
    static let webView: UIImage = UIImage(.safari)
    static let window: UIImage = UIImage(.macwindow,weight:.regular)
}
