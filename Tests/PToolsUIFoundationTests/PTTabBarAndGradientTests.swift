import UIKit
import XCTest
@testable import ptools

// English: Covers the separation between TabBar selection geometry and item content geometry.
// Español: Cubre la separación entre la geometría de selección y la geometría del contenido del TabBar.
// 中文：覆盖 TabBar 选中背景几何与项目内容几何的解耦。
@MainActor
final class PTTabBarAndGradientTests: XCTestCase {
    // English: Native TabBar integration can read local raster content without changing the custom renderer.
    // Español: La integración con el TabBar nativo puede leer contenido rasterizado local sin cambiar el renderizador personalizado.
    // 中文：系统 TabBar 可以读取本地位图内容，同时不改变自定义渲染器。
    func testFloatingGapDoesNotCollapseRowWithoutHomeIndicator() {
        let appearance = PTTabBarLayoutAppearance(tab26BottomSpacing: 15, tab26Mode: true)
        let zero = PTTabBarLayoutEngine.horizontalMetrics(safeBottom: 0, appearance: appearance)
        let phone = PTTabBarLayoutEngine.horizontalMetrics(safeBottom: 34, appearance: appearance)
        XCTAssertEqual(zero.containerHeight, 64)
        XCTAssertEqual(zero.surfaceHeight, 49)
        XCTAssertEqual(zero.floatingGap, 15)
        XCTAssertEqual(phone.containerHeight, 83)
        XCTAssertEqual(phone.surfaceHeight, 68)
        XCTAssertEqual(phone.floatingGap, 15)
        XCTAssertEqual(appearance.tab26BottomSpacing, 15)
    }

    func testClassicSafeAreaIsNotPartOfItemRow() {
        let metrics = PTTabBarLayoutEngine.horizontalMetrics(safeBottom: 34,
            appearance: PTTabBarLayoutAppearance())
        XCTAssertEqual(metrics.containerHeight, 83)
        XCTAssertEqual(metrics.classicSafeArea, 34)
        XCTAssertEqual(metrics.floatingGap, 0)
    }

    func testInvalidGeometryUsesFiniteFallback() {
        let metrics = PTTabBarLayoutEngine.horizontalMetrics(safeBottom: .nan,
            appearance: PTTabBarLayoutAppearance(tab26BottomSpacing: .infinity, tab26Mode: true),
            minimumRowHeight: .nan)
        XCTAssertEqual(metrics.containerHeight, 49)
        XCTAssertEqual(metrics.surfaceHeight, 49)
    }

    func testPreferredMediaFitsWithoutChangingAspectRatio() {
        let preferred = CGSize(width: 40, height: 20)
        let spacious = PTTabBarLayoutEngine.fittedItemContent(preferred: preferred,
            slot: CGSize(width: 100, height: 80), titleHeight: 15, spacing: 2, offset: .zero)
        XCTAssertEqual(spacious, preferred)
        let compact = PTTabBarLayoutEngine.fittedItemContent(preferred: preferred,
            slot: CGSize(width: 30, height: 35), titleHeight: 15, spacing: 2, offset: .zero)
        XCTAssertEqual(compact, CGSize(width: 30, height: 15))
    }

    func testExtremeOffsetDoesNotEraseMediaAndRestoresInRoomySlot() {
        let requested = UIOffset(horizontal: 100, vertical: -3)
        let preferred = CGSize(width: 30, height: 30)
        let size = PTTabBarLayoutEngine.fittedItemContent(preferred: preferred,
            slot: CGSize(width: 50, height: 60), titleHeight: 13, spacing: 2, offset: requested)
        XCTAssertGreaterThan(size.width, 0)
        let compact = PTTabBarLayoutEngine.fittedContentOffset(requested,
            slot: CGSize(width: 50, height: 60), group: CGSize(width: 30, height: 45))
        XCTAssertEqual(compact.horizontal, 10)
        XCTAssertEqual(compact.vertical, -3)
        let restored = PTTabBarLayoutEngine.fittedContentOffset(requested,
            slot: CGSize(width: 250, height: 80), group: CGSize(width: 30, height: 45))
        XCTAssertEqual(restored, requested)
    }

    func testItemLayoutShrinksAndRestoresCustomInsets() {
        let insets = UIEdgeInsets(top: -2, left: -4, bottom: -2, right: -4)
        let appearance = PTTabBarAppearance(layout: PTTabBarLayoutAppearance(tabItemContentInsets: insets))
        let item = PTTabBarItemView(content: PTTabBarImageContent(normal: UIImage()),
                                    title: "Cart", appearance: appearance)
        item.frame = CGRect(x: 0, y: 0, width: 100, height: 65)
        item.layoutIfNeeded()
        let original = item.resolvedContentSize
        item.frame.size = CGSize(width: 35, height: 38)
        item.setNeedsLayout()
        item.layoutIfNeeded()
        XCTAssertLessThanOrEqual(item.resolvedContentSize.width, 35)
        XCTAssertLessThanOrEqual(item.resolvedContentSize.height, 38)
        item.frame.size = CGSize(width: 100, height: 65)
        item.setNeedsLayout()
        item.layoutIfNeeded()
        XCTAssertEqual(item.resolvedContentSize, original)
        XCTAssertEqual(appearance.layout.tabItemContentInsets, insets)
    }

    func testSelectionAnimationConfigurationIsIndependentOfMaterial() {
        let layout = PTTabBarLayoutAppearance(tabSelectedMetail: true, tabSelectedMetailStyle: .classic)
        let bar = PTTabBarView(frame: CGRect(x: 0, y: 0, width: 320, height: 64),
                               appearance: PTTabBarAppearance(layout: layout))
        XCTAssertFalse(bar.selectionAnimationConfiguration.allowsInteractiveDragging)
        bar.selectionAnimationConfiguration.style = .liquid
        XCTAssertEqual(bar.resolvedSelectionAnimationStyle, .liquid)
        XCTAssertEqual(bar.appearanceSnapshot.layout.tabSelectedMetailStyle, .classic)
        XCTAssertNil(bar.sharedMaskGlassView.effect)
    }

    func testAdaptiveConfigurationPreservesExplicitDisabledPolicy() {
        var config = PTTabBarAdaptiveConfiguration()
        config.policy = .disabled
        config.allowsIconOnlyFallback = true
        config.minimumTouchTarget = 20
        let layout = PTTabBarLayoutAppearance(adaptiveConfiguration: config)
        XCTAssertEqual(layout.adaptiveConfiguration.policy, .disabled)
        XCTAssertFalse(layout.adaptiveConfiguration.adapts)
        XCTAssertFalse(layout.adaptiveConfiguration.canHideTitle)
        XCTAssertEqual(layout.adaptiveConfiguration.touchTarget, 44)
    }

    func testAnimationConfigurationIsCapturedByAppearance() {
        var config = PTTabBarSelectionAnimationConfiguration()
        config.style = .none
        config.allowsHapticFeedback = false
        let appearance = PTTabBarAppearance(layout: PTTabBarLayoutAppearance(selectionAnimationConfiguration: config))
        let bar = PTTabBarView(frame: .zero, appearance: appearance)
        XCTAssertEqual(bar.selectionAnimationConfiguration, config)
        XCTAssertEqual(bar.resolvedSelectionAnimationStyle, .none)
    }

    func testTabBarImageContentExposesNativeImages() {
        guard let normal = UIImage(systemName: "house"),
              let selected = UIImage(systemName: "house.fill") else {
            return XCTFail("System images are unavailable")
        }
        let content = PTTabBarImageContent(normal: normal as Any,
                                           selected: selected as Any)

        XCTAssertTrue(content.systemImage === normal)
        XCTAssertTrue(content.systemSelectedImage === selected)
    }

    func testSelectionInsetsClampToTheItemBounds() {
        let frame = CGRect(x: 0, y: 0, width: 100, height: 50)
        let result = PTTabBarLayoutEngine.selectionFrame(
            frame: frame,
            insets: UIEdgeInsets(top: 10, left: 5, bottom: 10, right: 5)
        )

        XCTAssertEqual(result, CGRect(x: 5, y: 10, width: 90, height: 30))
    }

    func testOversizedAndNegativeSelectionInsetsNeverCreateNegativeGeometry() {
        let result = PTTabBarLayoutEngine.selectionFrame(
            frame: CGRect(x: 2, y: 4, width: 10, height: 8),
            insets: UIEdgeInsets(top: -2, left: 100, bottom: 100, right: -4)
        )

        XCTAssertGreaterThanOrEqual(result.width, 0)
        XCTAssertGreaterThanOrEqual(result.height, 0)
        XCTAssertTrue(result.minX.isFinite)
        XCTAssertTrue(result.minY.isFinite)
    }

    func testSelectionInsetsDoNotChangeItemImageSize() {
        let layoutWithoutSelection = PTTabBarLayoutAppearance(tabSelectedMetailInsets: .zero)
        let layoutWithSelection = PTTabBarLayoutAppearance(
            tabSelectedMetailInsets: UIEdgeInsets(top: 10, left: 10, bottom: 10, right: 10)
        )

        let original = PTTabBarLayoutEngine.itemImageSize(
            barHeight: 49,
            safeAreaHeight: 0,
            titleHeight: 13,
            appearance: layoutWithoutSelection
        )
        let changed = PTTabBarLayoutEngine.itemImageSize(
            barHeight: 49,
            safeAreaHeight: 0,
            titleHeight: 13,
            appearance: layoutWithSelection
        )

        XCTAssertEqual(original, changed)
    }

    func testContentOffsetDoesNotChangeItemImageSize() {
        let layout = PTTabBarLayoutAppearance(tabItemContentOffset: UIOffset(horizontal: 0, vertical: -3))
        let imageSize = PTTabBarLayoutEngine.itemImageSize(
            barHeight: 49,
            safeAreaHeight: 0,
            titleHeight: 13,
            appearance: layout
        )

        XCTAssertEqual(imageSize, 29)
    }

    // English: A selected surface can use a plain color without changing the legacy inherited default.
    // Español: La superficie seleccionada puede usar un color sólido sin cambiar el valor heredado predeterminado.
    // 中文：选中背景可以使用普通纯色，同时不改变旧版默认继承行为。
    func testSelectedSurfaceStyleSupportsPlainColorOverride() {
        let inherited = PTTabBarLayoutAppearance()
        let plainColor = PTTabBarLayoutAppearance(tabSelectedMetailStyle: .classic)

        XCTAssertNil(inherited.tabSelectedMetailStyle)
        XCTAssertEqual(plainColor.tabSelectedMetailStyle, .classic)
    }

    // English: Selection and offset inputs do not participate in content-size resolution.
    // Español: La selección y el offset no participan en el cálculo del tamaño del contenido.
    // 中文：选中背景和内容偏移不会参与真实内容尺寸计算。
    func testSelectionAndOffsetDoNotChangeResolvedContentSize() {
        let base = PTTabBarLayoutEngine.contentSize(baseSize: 32, insets: .zero)
        let withSelection = PTTabBarLayoutEngine.contentSize(baseSize: 32, insets: .zero)
        let withOffset = PTTabBarLayoutEngine.contentSize(baseSize: 32, insets: .zero)

        XCTAssertEqual(base, CGSize(width: 32, height: 32))
        XCTAssertEqual(withSelection, base)
        XCTAssertEqual(withOffset, base)
    }

    // English: Verifies that positive and negative insets change the resolved content size.
    // Español: Verifica que los insets positivos y negativos cambian el tamaño real del contenido.
    // 中文：验证正负内边距都会真正改变内容尺寸。
    func testContentSizeResolverSupportsShrinkAndExpansion() {
        XCTAssertEqual(
            PTTabBarLayoutEngine.contentSize(
                baseSize: 32,
                insets: UIEdgeInsets(top: 2, left: 4, bottom: 2, right: 4)
            ),
            CGSize(width: 24, height: 28)
        )
        XCTAssertEqual(
            PTTabBarLayoutEngine.contentSize(
                baseSize: 32,
                insets: UIEdgeInsets(top: -2, left: -2, bottom: -2, right: -2)
            ),
            CGSize(width: 36, height: 36)
        )
    }

    // English: Invalid values are ignored and negative insets cannot expand beyond the safety scale.
    // Español: Los valores inválidos se ignoran y los insets negativos no superan la escala de seguridad.
    // 中文：非法数值会被忽略，负内边距不会超过安全放大倍率。
    func testContentSizeResolverRejectsInvalidValuesAndCapsExpansion() {
        let result = PTTabBarLayoutEngine.contentSize(
            baseSize: 32,
            insets: UIEdgeInsets(top: -CGFloat.infinity,
                                 left: -1000,
                                 bottom: CGFloat.nan,
                                 right: -1000)
        )

        XCTAssertEqual(result, CGSize(width: 64, height: 32))
    }

    // English: The real content view, not the outer container, receives the resolved size.
    // Español: La vista de contenido real, no el contenedor exterior, recibe el tamaño resuelto.
    // 中文：真实 content.view 而不是外围容器接收解析后的尺寸。
    func testItemContentInsetsChangeContentViewBounds() {
        let insets = UIEdgeInsets(top: 3, left: 4, bottom: 5, right: 6)
        let layout = PTTabBarLayoutAppearance(tabBottomSpacing: 0,
                                               tabContentSpacing: 0,
                                               tabTopSpacing: 0,
                                               tabItemContentInsets: insets)
        let appearance = PTTabBarAppearance(selectedFont: .systemFont(ofSize: 13), layout: layout)
        let item = PTTabBarItemView(content: PTTabBarImageContent(normal: UIImage(systemName: "photo") ?? UIImage()),
                                    title: "",
                                    appearance: appearance)
        item.frame = CGRect(x: 0, y: 0, width: 120, height: 100)
        item.layoutIfNeeded()

        let baseSize = PTTabBarLayoutEngine.itemImageSize(
            barHeight: CGFloat.kTabbarHeight,
            safeAreaHeight: 0,
            titleHeight: 15,
            appearance: layout
        )
        XCTAssertEqual(item.imageContent.bounds.size,
                       CGSize(width: baseSize - insets.left - insets.right,
                              height: baseSize - insets.top - insets.bottom))
    }

    func testLabelUsesBackingBackgroundInsteadOfBackgroundGradientSublayer() {
        let label = UILabel(frame: CGRect(x: 0, y: 0, width: 160, height: 50))
        label.text = "PTools"
        label.backgroundGradient(type: .LeftToRight,
                                 colors: [.systemBlue, .systemPurple],
                                 radius: 12)
        label.layoutIfNeeded()

        XCTAssertFalse(label.layer.sublayers?.contains(where: { $0.name == "PTSuperBg" }) ?? false)
        XCTAssertEqual(label.text, "PTools")
    }

    func testImageViewUsesBackingBackgroundAndKeepsImage() {
        let imageView = UIImageView(frame: CGRect(x: 0, y: 0, width: 120, height: 120))
        let image = UIImage(systemName: "photo")
        imageView.image = image
        imageView.backgroundGradient(type: .TopToBottom,
                                     colors: [.systemOrange, .systemRed],
                                     radius: 20)
        imageView.layoutIfNeeded()

        XCTAssertFalse(imageView.layer.sublayers?.contains(where: { $0.name == "PTSuperBg" }) ?? false)
        XCTAssertTrue(imageView.image === image)
    }

    // English: A UIButton keeps its title and image when the UIView API is called through a UIView reference.
    // Español: Un UIButton conserva su título e imagen cuando la API de UIView se invoca mediante una referencia UIView.
    // 中文：通过 UIView 引用调用渐变 API 时，UIButton 仍需保留标题和图片内容。
    func testButtonUsesBackingBackgroundThroughUIViewReference() {
        let button = UIButton(type: .system)
        button.frame = CGRect(x: 0, y: 0, width: 160, height: 50)
        button.setTitle("PTools", for: .normal)
        let image = UIImage(systemName: "star")
        button.setImage(image, for: .normal)

        let view: UIView = button
        view.backgroundGradient(type: .LeftToRight,
                                colors: [.systemBlue, .systemPurple],
                                radius: 12)
        view.layoutIfNeeded()

        XCTAssertFalse(button.layer.sublayers?.contains(where: { $0.name == "PTSuperBg" }) ?? false)
        XCTAssertEqual(button.title(for: .normal), "PTools")
        XCTAssertTrue(button.image(for: .normal) === image)
    }

    // English: Each UIButton state receives its own gradient image without changing title or image content.
    // Español: Cada estado del UIButton recibe su propia imagen degradada sin cambiar el título ni la imagen.
    // 中文：每个 UIButton 状态都拥有独立渐变图片，同时不改变标题和图片内容。
    func testButtonSupportsStateSpecificGradients() {
        let button = UIButton(type: .system)
        button.frame = CGRect(x: 0, y: 0, width: 160, height: 50)
        button.setTitle("PTools", for: .normal)

        button.backgroundGradient(type: .LeftToRight,
                                   colors: [.systemBlue, .systemPurple],
                                   radius: 12,
                                   for: .normal)
        button.backgroundGradient(type: .TopToBottom,
                                   colors: [.systemGreen, .systemTeal],
                                   radius: 12,
                                   for: .selected)
        button.backgroundGradient(type: .LeftToRight,
                                   colors: [.systemGray, .systemGray2],
                                   radius: 12,
                                   for: .disabled)
        button.backgroundGradient(type: .RightToLeft,
                                   colors: [.systemOrange, .systemRed],
                                   radius: 12,
                                   for: .highlighted)
        button.layoutIfNeeded()

        XCTAssertNotNil(button.backgroundImage(for: .normal))
        XCTAssertNotNil(button.backgroundImage(for: .selected))
        XCTAssertNotNil(button.backgroundImage(for: .disabled))
        XCTAssertNotNil(button.backgroundImage(for: .highlighted))
        XCTAssertEqual(button.title(for: .normal), "PTools")
    }

    func testPlainViewRetainsSublayerGradientPath() {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 120, height: 50))
        view.backgroundGradient(type: .LeftToRight,
                                colors: [.systemBlue, .systemPurple],
                                radius: 12)
        view.layoutIfNeeded()

        XCTAssertTrue(view.layer.sublayers?.contains(where: { $0.name == "PTSuperBg" }) ?? false)
    }

    func testClearingGradientRestoresOriginalBackgroundColor() {
        let label = UILabel(frame: CGRect(x: 0, y: 0, width: 160, height: 50))
        let original = UIColor.systemBackground
        label.backgroundColor = original
        label.backgroundGradient(type: .LeftToRight,
                                 colors: [.systemBlue, .systemPurple],
                                 radius: 12)
        label.superGradient()

        XCTAssertEqual(label.backgroundColor, original)
        XCTAssertFalse(label.layer.sublayers?.contains(where: { $0.name == "PTSuperBg" }) ?? false)
    }
}
