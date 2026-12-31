//
//  PTFuncDetailViewController.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 1/11/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import UIKit
import SnapKit
import Alamofire
import Photos
import Vision
import VisionKit
#if canImport(PToolsUIFoundation)
import PToolsUIFoundation
#endif
#if canImport(PToolsSymbols)
import PToolsSymbols
#endif
import PhotosUI
import ptools
import PooToolsCodeView
import PooToolsCustomerLabel
import PooToolsSecurity
import PooToolsInput
import PooToolsLivePhoto
import PooToolsPagingControl
import PooToolsPhotoPicker
import PooToolsProgressBar
import PooToolsRateView
import PooToolsScrollBanner
import PooToolsSegmented
import PooToolsSlider
import PooToolsStepper
import PooToolsVision
import PToolsHTTPFilePortal
import PToolsHTTPServer
import PooToolsNetwork

private let PTUploadFilePath: String = {
    let libraryURL = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first
        ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
    return libraryURL.appendingPathComponent("UploadFile", isDirectory: true).path
}()

// English: The catalog detail host owns metadata and embeds the compatibility renderer only when needed.
// Español: El host de detalle del catálogo gestiona los metadatos y solo incrusta el renderizador compatible cuando hace falta.
// 中文：目录详情容器负责元数据，仅在需要时嵌入兼容渲染器。
class PTFuncDetailViewController: PTBaseViewController {

    private let descriptor: PTDemoDescriptor?
    private let legacyRoute: String?
    private var legacyController: PTLegacyDemoDetailViewController?

    init(typeString: String!) {
        let resolvedDescriptor = PTDemoRegistry.descriptor(forLegacyRoute: typeString)
        descriptor = resolvedDescriptor
        legacyRoute = resolvedDescriptor?.legacyRoute ?? typeString
        super.init(nibName: nil, bundle: nil)
    }

    init(descriptor: PTDemoDescriptor) {
        self.descriptor = descriptor
        legacyRoute = descriptor.legacyRoute
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        descriptor = nil
        legacyRoute = nil
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = descriptor?.titleKey ?? legacyRoute

        guard let legacyRoute, !legacyRoute.isEmpty else {
            let metadataLabel = UILabel()
            metadataLabel.text = descriptor?.moduleID
            metadataLabel.textAlignment = .center
            metadataLabel.numberOfLines = 0
            view.addSubview(metadataLabel)
            metadataLabel.snp.makeConstraints { make in
                make.edges.equalTo(view.safeAreaLayoutGuide).inset(20)
            }
            return
        }

        let legacyController = PTLegacyDemoDetailViewController(typeString: legacyRoute)
        self.legacyController = legacyController
        addChild(legacyController)
        view.addSubview(legacyController.view)
        legacyController.view.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        legacyController.didMove(toParent: self)
    }
}

// English: Legacy renderer retained only for compatibility with the original Example routes.
// Español: Renderizador heredado conservado solo para compatibilidad con las rutas originales del Example.
// 中文：旧渲染器仅作为 Example 原有路由的兼容实现保留。
private final class PTLegacyDemoDetailViewController: PTBaseViewController {

    var pickedPhoto: UIImage?
    var pickedVideoURL: URL?
    var disassembleImageURL: URL?

    private let pickedVideoName = "pickedExportedVideo.mov"
    
    enum PTLivePhotoMediaSelectedType {
        case Image
        case Video
        case LivePhoto
    }
    
    fileprivate var typeString:String!
    private let descriptor: PTDemoDescriptor?
    private var observationTask: Task<Void, Never>?
    private var segmentedPagingCoordinator: PTSegmentedPagingCoordinator?
    
    var webServer: PTHTTPFilePortal?
    fileprivate var localNetwork:Bool = false
    var appNetWorkStatus:NetworkStatus? = .unknown

    init(typeString: String!) {
        descriptor = nil
        super.init(nibName: nil, bundle: nil)
        self.typeString = typeString
    }

    init(descriptor: PTDemoDescriptor) {
        self.descriptor = descriptor
        super.init(nibName: nil, bundle: nil)
        self.typeString = descriptor.legacyRoute ?? descriptor.id.rawValue
    }
    
    required init?(coder: NSCoder) {
        descriptor = nil
        fatalError("init(coder:) has not been implemented")
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        
        observationTask?.cancel()
        observationTask = Task { [weak self] in
            // 只要 Task 存活，这个 for 循环就会一直等待最新的网络状态
            for await currentStatus in PTNetWorkStatus.shared.statusStream {
                guard let self else { return }
                self.appNetWorkStatus = currentStatus
            }
        }
    }
    
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        observationTask?.cancel()
        observationTask = nil
        Task { await webServer?.stop() }
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()

        if let descriptor {
            navigationItem.title = descriptor.titleKey
        }
        
        switch typeString {
        case String.localNetWork:
            PTGCDManager.shared.delayOnMain(time: 1) {
                Task { @MainActor in
                    var uploadInfoString = ""
                switch self.appNetWorkStatus {
                case .wifi:
                    self.localNetwork = !self.localNetwork
                    if self.localNetwork {
                        try? FileManager.default.createDirectory(
                            at: URL(fileURLWithPath: PTUploadFilePath, isDirectory: true),
                            withIntermediateDirectories: true
                        )
                        
                        let portalConfiguration = PTHTTPFilePortalConfiguration(
                            rootDirectory: URL(fileURLWithPath: PTUploadFilePath),
                            allowedFileExtensions: ["mp4", "mov", "doc", "docx", "xls", "xlsx", "txt", "pdf", "jpg", "jpeg", "png", "gif", "mp3"]
                        )
                        let serverConfiguration = PTHTTPServerConfiguration(
                            bindScope: .localNetwork,
                            serviceName: "PTools File Portal",
                            serviceType: "_ptools-http._tcp"
                        )
                        let portal = PTHTTPFilePortal(configuration: portalConfiguration, serverConfiguration: serverConfiguration)
                        self.webServer = portal
                        do {
                            let endpoint = try await portal.start()
                            let address = endpoint.urls.first?.absoluteString ?? ""
                            uploadInfoString = "请在上传设备浏览器上输入\(address)\n端口为:\(endpoint.port)\n例子:IP地址:端口地址"
                        } catch {
                            uploadInfoString = "PTools HTTP Server not running!"
                        }
                    } else {
                        uploadInfoString = "PTools HTTP Server not running!"
                    }
                    
                    let label = UILabel()
                    label.textColor = .black
                    label.textAlignment = .center
                    label.numberOfLines = 0
                    label.lineBreakMode = .byCharWrapping
                    label.text = uploadInfoString
                    self.view.addSubview(label)
                    label.snp.makeConstraints { make in
                        make.edges.equalToSuperview()
                    }
                default:
                    UIViewController.drop(title: "请先将设备连接到WIFI上方可操作")
                    self.localNetwork = false
                    }
                }
            }
        case String.dymanicCode:
            let stackView = UIStackView()
            stackView.axis = .vertical
            stackView.spacing = 12
            stackView.alignment = .fill
            view.addSubview(stackView)
            stackView.snp.makeConstraints { make in
                make.edges.equalTo(view.safeAreaLayoutGuide).inset(20)
            }

            let localCodeView = PTCodeView(numberOfCodes: 4, numberOfLines: 3, changeTimes: 3)
            let localTypePicker = UISegmentedControl(items: ["纯数字", "纯字母", "字母数字"])
            localTypePicker.selectedSegmentIndex = 2
            localTypePicker.addAction(UIAction { [weak localCodeView, weak localTypePicker] _ in
                let selection = localTypePicker?.selectedSegmentIndex ?? 2
                switch selection {
                case 0:
                    localCodeView?.characterType = .numeric
                case 1:
                    localCodeView?.characterType = .alphabetic
                default:
                    localCodeView?.characterType = .alphanumeric
                }
            }, for: .valueChanged)
            let externalCodeView = PTCodeView(numberOfCodes: 4, numberOfLines: 0, changeTimes: 0)
            let imageCodeView = PTCodeView(numberOfCodes: 4, numberOfLines: 0, changeTimes: 0)
            let input = UITextField()
            let setTextButton = UIButton(type: .system)
            let replaceImageButton = UIButton(type: .system)
            let eventLabel = UILabel()
            let localTitle = UILabel()
            let externalTextTitle = UILabel()
            let externalImageTitle = UILabel()

            input.borderStyle = .roundedRect
            input.placeholder = "输入外部验证码文本"
            input.text = "SERVER-001"
            setTextButton.setTitle("设置外部文本并刷新", for: .normal)
            replaceImageButton.setTitle("替换外部图片", for: .normal)
            localTitle.text = "本地生成（可选择字符类型，点击或定时刷新）"
            externalTextTitle.text = "外部文本（由宿主回调后设置）"
            externalImageTitle.text = "外部图片（由宿主回调后替换）"
            eventLabel.numberOfLines = 0
            eventLabel.textColor = .secondaryLabel

            let fallbackImage = UIGraphicsImageRenderer(size: CGSize(width: 80, height: 80)).image { context in
                UIColor.systemBlue.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 80, height: 80))
            }
            let demoImage = UIImage(named: "DemoImage") ?? fallbackImage
            imageCodeView.setCodeImage(demoImage)

            localCodeView.codeBlock = { [weak eventLabel] _, code in
                eventLabel?.text = "本地生成：\(code)"
            }
            externalCodeView.onRefreshRequested = { [weak externalCodeView, weak eventLabel] _, reason in
                eventLabel?.text = "外部文本刷新：\(reason)"
                externalCodeView?.setCode("SERVER-REFRESHED")
            }
            imageCodeView.onRefreshRequested = { [weak imageCodeView, weak eventLabel] _, reason in
                eventLabel?.text = "外部图片刷新：\(reason)"
                imageCodeView?.setCodeImage(demoImage)
            }
            setTextButton.addAction(UIAction { [weak externalCodeView, weak input, weak eventLabel] _ in
                externalCodeView?.setCode(input?.text ?? "")
                eventLabel?.text = "已设置外部文本"
            }, for: .touchUpInside)
            replaceImageButton.addAction(UIAction { [weak imageCodeView, weak eventLabel] _ in
                let image = PTSymbolResolver.image(.photoFill) ?? demoImage
                imageCodeView?.setCodeImage(image)
                eventLabel?.text = "已替换外部图片"
            }, for: .touchUpInside)

            [
                localTitle, localTypePicker, localCodeView,
                externalTextTitle, externalCodeView,
                input, setTextButton,
                externalImageTitle, imageCodeView,
                replaceImageButton, eventLabel
            ].forEach { stackView.addArrangedSubview($0) }
            localCodeView.snp.makeConstraints { make in make.height.equalTo(70) }
            externalCodeView.snp.makeConstraints { make in make.height.equalTo(70) }
            imageCodeView.snp.makeConstraints { make in make.height.equalTo(90) }
        case String.slider:
            let slider = PTSlider(showTitle: true, showRawValue: false)
            view.addSubview(slider)
            slider.snp.makeConstraints { make in
                make.width.equalTo(100)
                make.height.equalTo(80)
                make.centerX.centerY.equalToSuperview()
            }
        case String.rate:
            let rateConfig = PTRateConfig()
            rateConfig.canTap = true
            rateConfig.hadAnimation = true
            rateConfig.scorePercent = 0.8
            rateConfig.allowIncompleteStar = true
            
            let rate = PTRateView(viewConfig: rateConfig)
            rate.rateBlock = { score in
                Swift.print(score)
            }
            view.addSubview(rate)
            rate.snp.makeConstraints { make in
                make.left.right.equalToSuperview()
                make.height.equalTo(100)
                make.centerY.equalToSuperview()
            }
        case String.segment:
            let model1 = PTSegmentModel()
            model1.titles = "111111111111"
            model1.imageURL = "DemoImage"
            model1.selectedImageURL = "image_aircondition_gray"
            
            let model2 = PTSegmentModel()
            model2.titles = "2222222222222"
            model2.imageURL = "DemoImage"
            model2.selectedImageURL = "http://img.t.sinajs.cn/t35/style/images/common/face/ext/normal/7a/shenshou_thumb.gif"
            
            let model3 = PTSegmentModel()
            model3.titles = "3333333333333"
            model3.imageURL = "DemoImage"
            model3.selectedImageURL = "http://p3.music.126.net/VDn1p3j4g2z4p16Gux969w==/2544269907756816.jpg"
            
            let model4 = PTSegmentModel()
            model4.titles = "4444444444444"
            
            let config = PTSegmentConfig()
            config.showType = .SubBackground
            config.itemSpace = 0
            config.leftEdges = true
            config.originalX = 0
            
            let segView = PTSegmentView(config: config)
            segView.backgroundColor = DynamicColor.randomColor
            segView.viewDatas = [model1,model2,model3,model4]
            view.addSubview(segView)
            segView.snp.makeConstraints { make in
                make.left.right.equalToSuperview()
                make.height.equalTo(44)
                make.centerY.equalToSuperview()
            }
            segView.reloadViewData { index in
                
            }
            segView.segTapBlock = { index in
                segView.setSegBadge(indexView: 1, badgePosition: .BottomRight,badgeShowType: .new,badgeValue: "11")
            }

        // English: Demonstrates JX-compatible title transitions, average spacing, and typed badges.
        // Español: Demuestra transiciones de título compatibles con JX, espaciado promedio e insignias tipadas.
        // 中文：演示 JX 兼容标题过渡、平均间距和类型化角标。
        case String.segmentPagingRegression:
            let segmentedView = PTSegmentedView(frame: .zero)
            var segmentStyle = PTSegmentStyle(itemInsets: .init(top: 0, left: 12, bottom: 0, right: 12),
                                              distribution: .adaptive,
                                              selectedScale: 1.12,
                                              titleColorTransition: .gradient,
                                              titleZoomTransition: .selectedScale,
                                              selectionTransition: .animated,
                                              spacingDistribution: .averageWhenPossible)
            segmentStyle.isTitleColorGradientEnabled = true
            segmentStyle.isTitleZoomEnabled = true
            segmentStyle.isSelectedAnimable = true
            segmentStyle.isItemSpacingAverageEnabled = true
            segmentStyle.badgeConfiguration.borderColor = .systemBlue
            segmentStyle.badgeConfiguration.borderWidth = 1
            segmentStyle.badgeConfiguration.animType = .breathe
            segmentedView.style = segmentStyle
            segmentedView.indicators = [PTLineIndicator(color: .systemBlue, height: 2, widthPolicy: .content)]

            let pagingView = PTPagingView()
            pagingView.hostViewController = self
            pagingView.pageContainer.cachePolicy = .keepAllLoaded
            view.addSubview(pagingView)
            pagingView.snp.makeConstraints { make in
                make.edges.equalToSuperview()
            }
            pagingView.setPinnedHeader(PTPagingPinnedHeader(height: 44) { segmentedView })

            let ids = ["all", "pending", "shipping", "delivered", "problem"]
            let titles = ["全部", "待付款", "采购中", "已发货", "问题订单"]
            var items = [
                PTSegmentItem.title(id: ids[0], titles[0]),
                PTSegmentItem.title(id: ids[1],
                                    titles[1],
                                    badgeDescriptor: PTSegmentBadgeDescriptor(content: .number(21))),
                PTSegmentItem.title(id: ids[2],
                                    titles[2],
                                    badgeDescriptor: PTSegmentBadgeDescriptor(content: .number(999))),
                PTSegmentItem.title(id: ids[3],
                                    titles[3],
                                    badgeDescriptor: PTSegmentBadgeDescriptor(content: .text("NEW"))),
                PTSegmentItem.title(id: ids[4],
                                    titles[4],
                                    badgeDescriptor: PTSegmentBadgeDescriptor(content: .redDot))
            ]
            items[1].badgeDescriptor = PTSegmentBadgeDescriptor(content: .number(21), configuration: {
                var configuration = PTBadgeConfiguration()
                configuration.canDragToDelete = true
                configuration.longPressTime = 0.35
                configuration.animType = .scale
                return configuration
            }())
            segmentedView.onBadgeRemoved = { id in
                guard let index = items.firstIndex(where: { $0.id == id }) else { return }
                items[index].badgeDescriptor = nil
                segmentedView.apply(items: items, animatingDifferences: false)
            }
            let pages = zip(ids, titles).map { id, title in
                PTPageDescriptor(id: id, view: {
                    let label = UILabel()
                    label.text = title
                    label.textAlignment = .center
                    label.font = .preferredFont(forTextStyle: .title2)
                    label.textColor = .label
                    label.backgroundColor = .systemBackground
                    return label
                })
            }
            segmentedPagingCoordinator = PTSegmentedPagingCoordinator(segmentedView: segmentedView,
                                                                       pageContainer: pagingView.pageContainer)
            segmentedPagingCoordinator?.apply(items: items, pages: pages, animated: false)

        // English: Shows the supported separator styles, placement rules, spacing policies, badges and RTL.
        // Español: Muestra los estilos, posiciones, políticas de espaciado, insignias y RTL compatibles.
        // 中文：演示支持的分隔线样式、位置规则、间距策略、角标和 RTL。
        case String.segmentItemSeparator:
            let scrollView = UIScrollView()
            let stackView = UIStackView()
            stackView.axis = .vertical
            stackView.spacing = 8
            stackView.alignment = .fill
            view.addSubview(scrollView)
            scrollView.addSubview(stackView)
            scrollView.snp.makeConstraints { make in
                make.edges.equalTo(view.safeAreaLayoutGuide)
            }
            stackView.snp.makeConstraints { make in
                make.edges.equalToSuperview().inset(12)
                make.width.equalTo(scrollView.snp.width).offset(-24)
            }

            let items = [
                PTSegmentItem.title(id: "home", "首页"),
                PTSegmentItem.title(id: "orders", "订单"),
                PTSegmentItem.title(id: "profile", "我的")
            ]
            var badgeConfiguration = PTBadgeConfiguration()
            badgeConfiguration.maximumNumber = 99
            let badgeItems = [
                PTSegmentItem.title(id: "home", "首页"),
                PTSegmentItem.title(id: "orders", "订单", badgeDescriptor: PTSegmentBadgeDescriptor(content: .number(120), configuration: badgeConfiguration)),
                PTSegmentItem.title(id: "profile", "我的")
            ]
            let dynamicSeparatorColor = UIColor { trait in
                trait.userInterfaceStyle == .dark ? .systemGray3 : .systemGray5
            }
            let cases: [(String, PTSegmentItemSeparatorStyle, PTSegmentDistribution, PTSegmentSpacingDistribution, [PTSegmentItem], UISemanticContentAttribute)] = [
                ("Legacy default / 全部兼容", .legacyDefault, .adaptive, .fixed, items, .unspecified),
                ("None / 关闭", .none, .adaptive, .fixed, items, .unspecified),
                ("Between items / Leading", .line(.init(visibility: .betweenItems)), .adaptive, .fixed, items, .unspecified),
                ("Between items / Trailing", .line(.init(color: .systemBlue, placement: .trailing, visibility: .betweenItems)), .adaptive, .fixed, items, .unspecified),
                ("Hairline / 细线", .line(.init(thickness: 1 / UIScreen.main.scale, topInset: 8, bottomInset: 8)), .adaptive, .fixed, items, .unspecified),
                ("Dynamic color + 2pt", .line(.init(color: dynamicSeparatorColor, thickness: 2, topInset: 6, bottomInset: 6, placement: .trailing, visibility: .allItems)), .adaptive, .fixed, items, .unspecified),
                ("Average spacing + badge", .line(.init(color: .systemBlue, visibility: .betweenItems)), .intrinsic, .averageWhenPossible, badgeItems, .unspecified),
                ("Equal + RTL", .line(.init(color: .systemOrange, visibility: .betweenItems)), .equal, .fixed, items, .forceRightToLeft)
            ]
            for (title, separatorStyle, distribution, spacingDistribution, rowItems, semanticAttribute) in cases {
                let label = UILabel()
                label.text = title
                label.font = .preferredFont(forTextStyle: .footnote)
                label.textColor = .secondaryLabel
                let row = PTSegmentedView(frame: .zero)
                var style = PTSegmentStyle(itemInsets: .init(top: 0, left: 12, bottom: 0, right: 12),
                                            distribution: distribution,
                                            spacingDistribution: spacingDistribution)
                style.itemSeparatorStyle = separatorStyle
                row.style = style
                row.semanticContentAttribute = semanticAttribute
                row.apply(items: rowItems, animatingDifferences: false)
                stackView.addArrangedSubview(label)
                stackView.addArrangedSubview(row)
                row.snp.makeConstraints { make in
                    make.height.equalTo(44)
                }
            }
            
        case String.countLabel:
            let countLabel = PTCountingLabel()
            countLabel.textAlignment = .center
            countLabel.font = .appfont(size: 30)
            countLabel.textColor = .black
            view.addSubview(countLabel)
            countLabel.format = "%.2f"
            countLabel.countFrom(starValue: 99999999.99, toValue: 0, duration: 1)
            countLabel.snp.makeConstraints { make in
                make.left.right.equalToSuperview().inset(PTAppBaseConfig.share.defaultViewSpace)
                make.top.equalToSuperview().inset(20)
                make.bottom.equalTo(self.view.snp.centerY)
            }
            
            let countLabelEx = UILabel()
            countLabelEx.enableCopy = true
            countLabelEx.textAlignment = .center
            countLabelEx.font = .appfont(size: 30)
            countLabelEx.count(fromValue: 99999999.99, to: 0, duration: 1,formatter: "%.2f")
            view.addSubview(countLabelEx)
            countLabelEx.snp.makeConstraints { make in
                make.left.right.equalToSuperview().inset(PTAppBaseConfig.share.defaultViewSpace)
                make.top.equalTo(countLabel.snp.bottom)
                make.bottom.equalToSuperview()
            }
            
        case String.throughLabel:
            let throughLabel = PTLabel()
            throughLabel.text = "111111111"
            throughLabel.backgroundColor = DynamicColor.randomColor
            throughLabel.verticalAlignment = .middle
            throughLabel.strikeThroughAlignment = .middle
            throughLabel.strikeThroughColor = DynamicColor.randomColor
            PTGCDManager.shared.delayOnMain(time: 2) {
                throughLabel.strikeThroughEnabled = true
            }
            view.addSubview(throughLabel)
            throughLabel.snp.makeConstraints { make in
                make.top.equalToSuperview().inset(16)
                make.left.right.equalToSuperview()
                make.height.equalTo(44)
            }
            
            let setBtn = UIButton(type: .custom)
            setBtn.backgroundColor = DynamicColor.randomColor
            view.addSubview(setBtn)
            setBtn.snp.makeConstraints { make in
                make.size.equalTo(64)
                make.top.equalTo(throughLabel.snp.bottom).offset(10)
                make.centerX.equalToSuperview()
            }
            setBtn.addActionHandlers { sender in
                throughLabel.verticalAlignment = PTVerticalAlignment(rawValue: Int(arc4random())%3)!
                throughLabel.strikeThroughAlignment = PTStrikeThroughAlignment(rawValue: Int(arc4random())%3)!
                throughLabel.strikeThroughEnabled = (Int(arc4random())%2 == 1 ? true : false)
            }
        case String.vision:
            
            let view = UIButton(type: .custom)
            view.backgroundColor = DynamicColor.randomColor
            self.view.addSubview(view)
            view.snp.makeConstraints { make in
                make.size.equalTo(64)
                make.centerX.centerY.equalToSuperview()
            }
            view.addActionHandlers { sender in
                self.dismiss(animated: true, completion: {
                    let vc = PTMediaLibViewController()
                    vc.selectionOptions = PTMediaLibSelectionOptions(
                        allowSelectImage: true,
                        allowSelectVideo: false,
                        allowSelectGif: false,
                        maxSelectCount: 2,
                        allowEditImage: true,
                        allowMixSelect: false,
                        allowTakePhotoInLibrary: false,
                        cameraOptions: PTMediaLibCameraOptions(allowTakePhoto: false, allowRecordVideo: false),
                        maxVideoSelectCount: 1
                    )
                    vc.mediaLibShow()
                    vc.selectImageBlock = { result, isOriginal in
                        let vision = PTVision.share
                        
                        let visionVersion:Int = VNRecognizeTextRequestRevision3
                        
                        guard let firstResult = result.first else {
                            UIViewController.drop(title: "没有可识别的图片")
                            return
                        }
                        let image = firstResult.image

                        vision.findText(withImage: image, revision: visionVersion) { resultText, textObservations in
                            Task { @MainActor in
                                UIViewController.drop(title: resultText)
                            }
                        }
                    }
                })
            }
        case String.twitterLabel:
            let customType = PTActiveType.custom(pattern: "\\s克狗扑\\b") //Looks for "克狗扑"
            let customType2 = PTActiveType.custom(pattern: "\\s标签\\b") //Looks for "标签"
            let customType3 = PTActiveType.custom(pattern: "\\s支持\\b") //Looks for "支持"
            
            let label = PTActiveLabel()
            
            label.enabledTypes.append(customType)
            label.enabledTypes.append(customType2)
            label.enabledTypes.append(customType3)
            
            label.urlMaximumLength = 10
            
            label.customize { label in
                label.text = "我是一个推文 13800138000 微信号:xxxx123 t:aaaaaaaaaaa #推文1 #我是辣鸡 @crazypoo. 推文发自" +
                " https://192.168.0.1 . 13800138000 我顺便 支持 自定义 标签 -> 克狗扑\n\n" +
                "还可以缩短链接长度: \n https://github.com/crazypoo"
                label.numberOfLines = 0
                label.lineSpacing = 4
                
                label.textColor = UIColor(red: 102.0/255, green: 117.0/255, blue: 127.0/255, alpha: 1)
                label.hashtagColor = UIColor(red: 85.0/255, green: 172.0/255, blue: 238.0/255, alpha: 1)
                label.mentionColor = UIColor(red: 238.0/255, green: 85.0/255, blue: 96.0/255, alpha: 1)
                label.URLColor = UIColor(red: 85.0/255, green: 238.0/255, blue: 151.0/255, alpha: 1)
                label.URLSelectedColor = UIColor(red: 82.0/255, green: 190.0/255, blue: 41.0/255, alpha: 1)
                label.chinaCellPhoneColor = DynamicColor.randomColor
                
                label.handleMentionTap { text in
                    self.alert(title:"Mention", message: text)
                }
                label.handleHashtagTap { text in
                    self.alert(title:"Hashtag", message: text)
                }
                label.handleURLTap { url in
                    self.alert(title:"URL", message: url.absoluteString)
                }
                label.handleChinaCellPhoneTap { phone in
                    self.alert(title:"CellPhone", message: phone)
                }
                
                //Custom types
                
                label.customColor[customType] = UIColor.purple
                label.customSelectedColor[customType] = UIColor.green
                label.customColor[customType2] = UIColor.magenta
                label.customSelectedColor[customType2] = UIColor.green
                
                label.configureLinkAttribute = { (type, attributes, isSelected) in
                    var atts = attributes
                    switch type {
                    case PTActiveType.hashtag:
                        atts[NSAttributedString.Key.font] = isSelected ? UIFont.boldSystemFont(ofSize: 16) : UIFont.boldSystemFont(ofSize: 16)
                    case customType3:
                        atts[NSAttributedString.Key.font] = isSelected ? UIFont.boldSystemFont(ofSize: 16) : UIFont.boldSystemFont(ofSize: 14)
                    default: ()
                    }
                    
                    return atts
                }
                
                label.handleCustomTap(for: customType) { text in
                    self.alert(title:"Custom type", message: text)
                }
                label.handleCustomTap(for: customType2) { text in
                    self.alert(title:"Custom type", message: text)
                }
                label.handleCustomTap(for: customType3) { text in
                    self.alert(title:"Custom type", message: text)
                }
            }
            
            view.addSubview(label)
            label.snp.makeConstraints { make in
                make.left.right.equalToSuperview().inset(20)
                make.top.equalToSuperview().inset(40)
                make.height.equalTo(300)
            }
        case String.movieCutOutput,String.share,String.menu:
            let layoutBtn = PTActionLayoutButton()
            layoutBtn.layoutStyle = .leftImageRightTitle
            layoutBtn.normalTitle = "Title"
            layoutBtn.selectedTitleColor = .red
            layoutBtn.selectedTitleFont = .appfont(size: 16)
            layoutBtn.midSpacing = 0
            layoutBtn.titlePadding = 20
            layoutBtn.imageSize = CGSizeMake(30, 30)
            layoutBtn.normalImage = UIImage(named: "DemoImage")!
            layoutBtn.selectedImage = UIImage(named: "image_day_normal_3")!
            let normalRichText = PTRichText("Title", .foreground(.label), .font(.appfont(size: 14)))
                + "\n"
                + PTRichText("SubTitle", .foreground(.secondaryLabel), .font(.appfont(size: 12)))
            let selectedRichText = PTRichText("Title", .foreground(.red), .font(.appfont(size: 16)))
                + "\n"
                + PTRichText("SubTitle", .foreground(.secondaryLabel), .font(.appfont(size: 12)))
            layoutBtn.setAtt(normalRichText, state: .normal)
            layoutBtn.setAtt(selectedRichText, state: .selected)
//            layoutBtn.configBackgroundColor = .AlmondColor
//            layoutBtn.configBackgroundSelectedColor = .systemBlue
            view.addSubview(layoutBtn)
            layoutBtn.snp.makeConstraints { make in
                make.width.height.equalTo(100)
                make.centerX.centerY.equalToSuperview()
            }
            layoutBtn.superGradient(
                bgType: .TopToBottom,
                bgColors: [.black, .darkGray],
                borderType: .LeftToRight,
                borderColors: [.GoldColor, .white, .GoldColor], // 假设你有自定义颜色
                borderWidth: 3,
                radius:50,
                capsule: false // 胶囊形态
            )

            switch typeString {
            case String.movieCutOutput:
                PTGCDManager.shared.delayOnMain(time: 1) {
                    let startTime = CACurrentMediaTime()
                    Task { @MainActor [weak layoutBtn = layoutBtn] in
                        // English: Keep the demo progress loop on MainActor without crossing Timer's nonisolated callback.
                        // Español: Mantén el progreso de demostración en MainActor sin cruzar el callback no aislado de Timer.
                        // 中文：将演示进度循环固定在 MainActor，避免跨越 Timer 的非隔离回调。
                        while !Task.isCancelled {
                            let value = min(CGFloat((CACurrentMediaTime() - startTime) / 5), 1)
                            layoutBtn?.layerProgress(value: value,radius: 50,borderWidth: 4)
                            if value >= 1 {
                                break
                            }
                            do {
                                try await Task.sleep(for: .milliseconds(500))
                            } catch {
                                break
                            }
                        }
                    }
                }
            default:
                break
            }
            layoutBtn.addActionHandlers { sender in
                layoutBtn.isSelected = !sender.isSelected
                switch self.typeString {
                case String.menu:
                    
                    DispatchQueue.main.async { [weak sender] in
                        guard let sender = sender, sender.window != nil else { return }
                        let aaaaaaa = PTEditMenuAction(title: "111111") {
                            PTNSLogConsole("我点击了")
                        }
                        sender.pt_bindEditMenu(actions: [aaaaaaa])
                    }
                default:
                    break
                }
            }
        case String.progressBar:
            let verProgress = PTProgressBar(showType: .Vertical)
            let horProgress = PTProgressBar(showType: .Horizontal)
            let progressBar = PTFlexibleSteppedProgressBar()
            progressBar.numberOfPoints = 5
            progressBar.currentIndex = 1
            progressBar.radius = 15
            progressBar.progressRadius = 15
            progressBar.lineHeight = 5
            progressBar.textDistance = 15
            progressBar.delegate = self
            view.addSubviews([verProgress,horProgress,progressBar])
            verProgress.snp.makeConstraints { make in
                make.top.equalToSuperview().inset(20)
                make.left.equalToSuperview().inset(PTAppBaseConfig.share.defaultViewSpace)
                make.bottom.equalToSuperview().inset(CGFloat.kTabbarSaveAreaHeight)
                make.width.equalTo(22)
            }
            
            horProgress.snp.makeConstraints { make in
                make.top.equalTo(verProgress)
                make.left.equalTo(verProgress.snp.right).offset(10)
                make.right.equalToSuperview().inset(PTAppBaseConfig.share.defaultViewSpace)
                make.height.equalTo(22)
            }
            
            progressBar.snp.makeConstraints { make in
                make.centerY.equalToSuperview()
                // 只需要指定左右边距，高度会自动根据 intrinsicContentSize 撑开！
                make.left.equalTo(verProgress.snp.right).offset(20)
//                make.right.equalToSuperview().inset(20)
                make.right.equalTo(horProgress)
                make.height.equalTo(64)
            }

            Task { @MainActor in
                verProgress.viewCorner(radius: 11, borderWidth: 1, borderColor: .lightGray)
                horProgress.viewCorner(radius: 11, borderWidth: 1, borderColor: .lightGray)
                
            }
            
            PTGCDManager.shared.delayOnMain(time: 1) {
                verProgress.animationProgress(duration: 1, value: 0.5)
                horProgress.animationProgress(duration: 1, value: 0.75)
            }
            
        case String.encryption:
            
            let testKey = "0523iZTd7tkX0820"
            let testIV = "1333000000000000"
            
            let returnButton = UIButton(type: .custom)
            returnButton.setImage(UIImage.system("arrowshape.turn.up.left"), for: .normal)
            
            let switchDES = UISwitch()
            switchDES.onTintColor = .systemBlue
            switchDES.isOn = false
            
            let switchAESECB = UISwitch()
            switchAESECB.onTintColor = .systemRed
            switchAESECB.isOn = false
            
            let switchAESCBC = UISwitch()
            switchAESCBC.onTintColor = .systemGreen
            switchAESCBC.isOn = false
            
            let contentLabel = UILabel()
            contentLabel.textColor = .black
            contentLabel.text = "潮州周杰伦是GAY"
            contentLabel.numberOfLines = 0
            contentLabel.textAlignment = .center

            // 6.0 exposes only the native PTSecurity AES-GCM path. The three
            // controls remain as a demo interaction surface, but all use the
            // same authenticated transform so an old DES/ECB/CBC API is not
            // reintroduced through the Demo.
            let securityKey = PTSecurity.digest(Data("\(testKey):\(testIV)".utf8))
            func encryptCurrentText() throws -> String {
                guard let text = contentLabel.text, let data = text.data(using: .utf8) else {
                    throw PTSecurityError.encodingFailed
                }
                return try PTSecurity.encrypt(data, key: securityKey).base64EncodedString()
            }
            func decryptCurrentText() throws -> String {
                guard let text = contentLabel.text, let data = Data(base64Encoded: text) else {
                    throw PTSecurityError.invalidInput
                }
                let decrypted = try PTSecurity.decrypt(data, key: securityKey)
                guard let value = String(data: decrypted, encoding: .utf8) else {
                    throw PTSecurityError.encodingFailed
                }
                return value
            }
            view.addSubviews([returnButton,contentLabel,switchDES,switchAESECB,switchAESCBC])
            returnButton.snp.makeConstraints { make in
                make.size.equalTo(34)
                make.top.equalToSuperview().inset(20)
                make.right.equalToSuperview().inset(PTAppBaseConfig.share.defaultViewSpace)
            }
            contentLabel.snp.makeConstraints { make in
                make.top.equalTo(returnButton.snp.bottom).offset(5)
                make.left.right.equalToSuperview().inset(PTAppBaseConfig.share.defaultViewSpace)
            }
            
            switchDES.snp.makeConstraints { make in
                make.left.equalToSuperview().inset(PTAppBaseConfig.share.defaultViewSpace)
                make.height.equalTo(34)
                make.top.equalTo(contentLabel.snp.bottom).offset(10)
            }
            
            switchAESECB.snp.makeConstraints { make in
                make.top.bottom.equalTo(switchDES)
                make.left.equalTo(switchDES.snp.right).offset(20)
            }
            
            switchAESCBC.snp.makeConstraints { make in
                make.top.bottom.equalTo(switchDES)
                make.left.equalTo(switchAESECB.snp.right).offset(20)
            }
            
            switchDES.addSwitchAction { sender in
                if !(contentLabel.text ?? "").stringIsEmpty() {
                    do {
                        contentLabel.text = sender.isOn ? try encryptCurrentText() : try decryptCurrentText()
                    } catch {
                        PTNSLogConsole(error.localizedDescription)
                    }
                } else {
                    PTNSLogConsole("nill value")
                }
            }
            
            switchAESECB.addSwitchAction { sender in
                if !(contentLabel.text ?? "").stringIsEmpty() {
                    do {
                        contentLabel.text = sender.isOn ? try encryptCurrentText() : try decryptCurrentText()
                    } catch {
                        PTNSLogConsole(error.localizedDescription)
                    }
                } else {
                    PTNSLogConsole("nill value")
                }
            }
            
            switchAESCBC.addSwitchAction { sender in
                if !(contentLabel.text ?? "").stringIsEmpty() {
                    do {
                        contentLabel.text = sender.isOn ? try encryptCurrentText() : try decryptCurrentText()
                    } catch {
                        PTNSLogConsole(error.localizedDescription)
                    }
                } else {
                    PTNSLogConsole("nill value")
                }
            }
            
            returnButton.addActionHandlers { sender in
                contentLabel.text = "潮州周杰伦是GAY"
                switchDES.isOn = false
                switchAESECB.isOn = false
                switchAESCBC.isOn = false
            }
        case String.sortButton:
            
            let sortButton = PTSortButton(showType: .Dos)
            sortButton.buttonTitle = "111111111111111111111111111111111111111111111111111!!!!!!!!!!!!!!!!!!"
            sortButton.buttonTitleSelectedColor = .random
            sortButton.imageSize = CGSizeMake(10, 24)
            view.addSubviews([sortButton])
            sortButton.sortTypeHandler = { type in
                PTNSLogConsole("\(type.rawValue)")
            }
            sortButton.snp.makeConstraints { make in
                make.height.equalTo(44)
                make.left.right.equalToSuperview()
                make.top.equalToSuperview().inset(20)
            }
        case String.CycleBanner:
            let att1:PTRichText = """
                    \(wrap: .embedding("""
                    \("1112312312312312312312312312323",.foreground(.init(hexString: "de1e50")!),.font(.appfont(size: 15)),.paragraph(.alignment(.left)))
                    \("112123123123123123",.foreground(.systemBlue),.font(.appfont(size: 15)),.paragraph(.alignment(.left)))
                    """))
                    """            
            
            let newBannerModel = ["https://cloud.video.taobao.com/play/u/2218025106300/p/1/e/6/t/1/475055174931.mp4","http://p3.music.126.net/VDn1p3j4g2z4p16Gux969w==/2544269907756816.jpg","http://p3.music.126.net/VDn1p3j4g2z4p16Gux969w==/2544269907756816.jpg","http://yuliao202310.oss-cn-beijing.aliyuncs.com/我的二维码 (7).jpg".urlToUnicodeURLString()!].map { value in
                let model = PTBannerModel()
                model.media = value
                model.att = att1
                return model
            }
            
            let config = PTBannerConfiguration()
            let banner1 = PTBannerView(viewConfig: config)
            view.addSubviews([banner1])
            banner1.snp.makeConstraints { make in
                make.left.right.equalToSuperview().inset(PTAppBaseConfig.share.defaultViewSpace)
                make.top.equalToSuperview().inset(20)
                make.height.equalTo(190)
            }
            banner1.bannerModel = newBannerModel
            banner1.viewCorner(radius: 8)
        case String.CollectionTag:
            
            let tagValue = ["1123123","1","123123123123123","22222","1233"]
            
            let tagModels = tagValue.map { value in
                let tagModel = PTTagLayoutModel()
                tagModel.name = value
                return tagModel
            }
            
            let cConfig = PTCollectionViewConfig()
            cConfig.viewType = .Custom
            cConfig.itemOriginalX = PTAppBaseConfig.share.defaultViewSpace
            cConfig.itemHeight = 32
            cConfig.cellLeadingSpace = 10
            cConfig.cellTrailingSpace = 10
            cConfig.contentTopSpace = 10
            cConfig.contentBottomSpace = 10
            let aaaaaaa = PTCollectionView(viewConfig: cConfig)
            aaaaaaa.backgroundColor = DynamicColor.randomColor
            aaaaaaa.registerClassCells(classs: [PTTagCell.ID:PTTagCell.self])
            aaaaaaa.customerLayout = { indexPath,sectionModel in
                return UICollectionView.tagShowLayout(data: tagModels,itemHeight: cConfig.itemHeight, topContentSpace: cConfig.contentTopSpace, bottomContentSpace: cConfig.contentBottomSpace,itemLeadingSpace: cConfig.cellLeadingSpace,itemTrailingSpace: cConfig.cellTrailingSpace)
            }
            aaaaaaa.cellInCollection = { collectionView ,dataModel,indexPath in
                if let itemRow = dataModel.rows?[indexPath.row],let cellModel = itemRow.dataModel as? PTTagLayoutModel,let cell = collectionView.dequeueReusableCell(withReuseIdentifier: itemRow.ID, for: indexPath) as? PTTagCell {
                    cell.cellModel = cellModel
                    return cell
                }
                return nil
            }
            view.addSubviews([aaaaaaa])
            aaaaaaa.snp.makeConstraints { make in
                make.left.right.equalToSuperview()
                make.top.equalToSuperview().inset(20)
                make.height.equalTo(UICollectionView.tagShowLayoutHeight(data: tagModels,topContentSpace: cConfig.contentTopSpace, bottomContentSpace: cConfig.contentBottomSpace,itemLeadingSpace: cConfig.cellLeadingSpace,itemTrailingSpace: cConfig.cellTrailingSpace,itemContentSpace: cConfig.tagCellContentSpace).groupHeight)
            }
            
            
            let tagRows = tagModels.map {
                PTRows(ID: PTTagCell.ID,dataModel: $0)
            }
            let tagSection = [PTSection(rows: tagRows)]
            aaaaaaa.showCollectionDetail(collectionData: tagSection)
        case String.InputBox:
            let config = PTFloatingPlaseholderConfig()
            config.actionNormal = UIImage(named: "image_aircondition_gray")
            config.actionSelected = UIImage(named: "DemoImage")
            let aaaaaa = PTFloatingPlaseholderTextField(config: config)
            aaaaaa.actionTouchBlock = { sender in
                sender.isSelected .toggle()
            }
            aaaaaa.configure(placeholder: "123123123123123123")
            
            
            let GobalPaymentSmallBoxWidth:CGFloat = (CGFloat.kSCREEN_WIDTH - 48 - 8 * 5) / 6

            let inputConfig = PTInputBoxConfiguration()
            inputConfig.inputBoxNumber = 6
            inputConfig.inputBoxWidth = GobalPaymentSmallBoxWidth
            inputConfig.inputBoxHeight = GobalPaymentSmallBoxWidth
            inputConfig.inputBoxSpacing = 8
            inputConfig.inputBoxBorderWidth = 1
            inputConfig.inputBoxCornerRadius = 4
            inputConfig.inputBoxColor = DynamicColor(hexString: "cacaca")!
            inputConfig.inputType = .Number
            inputConfig.autoShowKeyboard = true
//            inputConfig.inputBoxFinishColors = [UIColor.systemRed]
            inputConfig.inputBoxHighlightedColor = UIColor.systemRed
//            inputConfig.finishTextColors = [UIColor.black]
            inputConfig.secureTextEntry = true
            inputConfig.keyboardType = .numberPad
            inputConfig.textColor = UIColor.black
            
            let codeInputView = PTInputBoxView(config: inputConfig)
            codeInputView.finishBlock = { (view: PTInputBoxView, code: String) -> () in
            }
            
            view.addSubviews([aaaaaa,codeInputView])
            aaaaaa.snp.makeConstraints { make in
                make.left.right.equalToSuperview().inset(PTAppBaseConfig.share.defaultViewSpace)
                make.height.equalTo(56)
                make.top.equalToSuperview().inset(20)
            }
            
            codeInputView.snp.makeConstraints { make in
                make.centerX.equalToSuperview()
                make.width.equalTo(CGFloat.kSCREEN_WIDTH - 48)
                make.height.equalTo(GobalPaymentSmallBoxWidth + 2)
                make.top.equalTo(aaaaaa.snp.bottom).offset(10)
            }
        case String.Stepper:
            let stepper = PTStepper()
            stepper.viewShowType = .RTL
            stepper.contentSpace = 6
            stepper.baseNum = "10"
            stepper.minNum = 1
            stepper.maxNum = 99
            stepper.inputBackgroundColor = .clear
            stepper.addImage = UIImage(named: "image_day_normal_1")!.transformImage(size: CGSizeMake(24, 24))
            stepper.reduceImage = UIImage(named: "image_day_normal_1")!.transformImage(size: CGSizeMake(24, 24))
            stepper.numberTextColor = .black
            stepper.numberTextFont = .appfont(size: 12)
            stepper.valueBlock = { value,type in
                PTNSLogConsole("\(type),\(value)")
            }
            view.addSubviews([stepper])
            stepper.snp.makeConstraints { make in
                make.centerX.centerY.equalToSuperview()
                make.width.equalTo(100)
                make.height.equalTo(24)
            }
        case String.LoginDesc:
            let aaaaa = PTLoginDescButton(config: PTLoginDescConfig())
            view.addSubviews([aaaaa])
            aaaaa.snp.makeConstraints { make in
                make.centerX.centerY.equalToSuperview()
//                make.width.equalTo(100)
                make.height.equalTo(24)
            }
            aaaaa.descHandler = { type in
                PTNSLogConsole("123123123123123123123\(type)")
            }
            
        case String.StepperList:
            
            let stepperModel1 = PTStepperListModel()
            stepperModel1.title = "1111111111"
            stepperModel1.desc = "12312312312312313123123123"
            stepperModel1.stopFinish = true
            
            let stepperModel2 = PTStepperListModel()
            stepperModel2.title = "22222222"
            stepperModel2.stopFinish = true

            let stepperModel3 = PTStepperListModel()
            stepperModel3.title = "33333333333"
            stepperModel3.stopFinish = false

            let stepperModel4 = PTStepperListModel()
            stepperModel4.title = "444444444"
            stepperModel4.stopFinish = false

            let stepperModel5 = PTStepperListModel()
            stepperModel5.title = "5555555"
            stepperModel5.stopFinish = false

            let config = PTStepperListConfig()
            config.type = .Vertical(type: .Normal)
            config.stepperModels = [stepperModel1,stepperModel2,stepperModel3,stepperModel4,stepperModel5]
            config.itemOriginalX = 16
            
            let stepper = PTStepperView()
            stepper.viewConfigSet(viewConfig: config)
            view.addSubviews([stepper])
            stepper.snp.makeConstraints { make in
                make.left.right.equalToSuperview()
                make.top.equalToSuperview().inset(self.sheetViewController?.options.pullBarHeight ?? 0)
                make.bottom.equalToSuperview()
            }
        case String.LivePhoto,String.LivePhotoDisassemble:
            
            let livePhotoView = PHLivePhotoView()
            livePhotoView.contentMode = .scaleAspectFit
            livePhotoView.delegate = self
            livePhotoView.backgroundColor = .randomColor
            
            let showImageView = UIImageView()
            showImageView.isUserInteractionEnabled = true
            showImageView.contentMode = .scaleAspectFill
            showImageView.clipsToBounds = true
            showImageView.backgroundColor = .randomColor
            
            let videoImageView = UIImageView()
            videoImageView.isUserInteractionEnabled = true
            videoImageView.contentMode = .scaleAspectFill
            videoImageView.clipsToBounds = true
            videoImageView.backgroundColor = .randomColor
            
            switch typeString {
            case String.LivePhoto:
                let tap_image = UITapGestureRecognizer { sender in
                    self.livePhotoMediaSelect(type: .Image) { result in
                        self.pickedPhoto = result.image
                        showImageView.image = result.image
                    }
                }
                showImageView.addGestureRecognizer(tap_image)

                let tap_video = UITapGestureRecognizer { sender in
                    self.livePhotoMediaSelect(type: .Video) { result in
                        result.asset.converPHAssetToAVURLAsset { avAsset in
                            if let avURLAsset = avAsset {
                                Task { @MainActor in
                                    let _ = avURLAsset.exportToDocuments(filename: self.pickedVideoName) { outputURL in
                                        let finalURL = URL(fileURLWithPath: outputURL.absoluteString)
                                        UIImage.pt.getVideoFirstImage(videoUrl: finalURL.absoluteString) { image in
                                            PTGCDManager.shared.runOnMain {
                                                self.pickedVideoURL = finalURL
                                                videoImageView.image = image
                                            }
                                        }
                                    }
                                }
                            } else {
                                PTNSLogConsole("没有这个文件")
                            }
                        }
                    }
                }
                videoImageView.addGestureRecognizer(tap_video)
            case String.LivePhotoDisassemble:
                let tap_image = UITapGestureRecognizer { sender in
                    if let imagePath = self.disassembleImageURL?.path {
                        if FileManager.pt.judgeFileOrFolderExists(filePath: imagePath) {
                            let imageURL = URL(fileURLWithPath: imagePath)
                            Task { @MainActor in
                                guard let image = UIImage(contentsOfFile: imageURL.path) else {
                                    PTAlertTipsViewController.tipsAlertShow(title: "Photo Not Saved", icon: .Error)
                                    return
                                }
                                PTMediaSaveService.save(image: image) { result in
                                    switch result {
                                    case .success:
                                        PTAlertTipsViewController.tipsAlertShow(title: "Photo Saved.The photo was successfully saved to Photos.", icon: .Done)
                                    case .failure:
                                        PTAlertTipsViewController.tipsAlertShow(title: "Photo Not Saved", icon: .Error)
                                    }
                                }
                            }
                        } else {
                            Task { @MainActor in
                                PTAlertTipsViewController.tipsAlertShow(title: "Photo cannot be Saved", icon: .Error)
                            }
                        }
                    } else {
                        Task { @MainActor in
                            PTAlertTipsViewController.tipsAlertShow(title: "Photo url error", icon: .Error)
                        }
                    }
                }
                showImageView.addGestureRecognizer(tap_image)

                let tap_video = UITapGestureRecognizer { sender in
                    if let videoPath = self.pickedVideoURL?.path {
                        if FileManager.pt.judgeFileOrFolderExists(filePath: videoPath) {
                            let videoURL = URL(fileURLWithPath: videoPath)
                            Task { @MainActor in
                                PTMediaSaveService.save(videoURL: videoURL) { result in
                                    switch result {
                                    case .success:
                                        PTAlertTipsViewController.tipsAlertShow(title: "Video Saved.The Video was successfully saved to Video.", icon: .Done)
                                    case .failure:
                                        PTAlertTipsViewController.tipsAlertShow(title: "Video Not Saved", icon: .Error)
                                    }
                                }
                            }
                        } else {
                            Task { @MainActor in
                                PTAlertTipsViewController.tipsAlertShow(title: "Video cannot be Saved", icon: .Error)
                            }
                        }
                    } else {
                        Task { @MainActor in
                            PTAlertTipsViewController.tipsAlertShow(title: "Video url error", icon: .Error)
                        }
                    }
                }
                videoImageView.addGestureRecognizer(tap_video)
            default: break
            }

            let progressView = UIProgressView()
            progressView.trackTintColor = DynamicColor.randomColor
            
            let createButton = UIButton(type: .custom)
            createButton.setTitleColor(DynamicColor.randomColor, for: .normal)
            switch self.typeString {
            case String.LivePhoto:
                createButton.setTitle("Create LivePhoto Button", for: .normal)
            case String.LivePhotoDisassemble:
                createButton.setTitle("Select LivePhoto Button", for: .normal)
            default:break
            }
            createButton.addActionHandlers { sender in
                switch self.typeString {
                case String.LivePhoto:
                    Task {
                        do {
                            guard let sourceVideoPath = self.pickedVideoURL else {
                                Task { @MainActor in
                                    PTAlertTipsViewController.tipsAlertShow(title: "It seems a video was not selected.Try again.", icon: .Error)
                                }
                                return
                            }
                            var photoURL: URL?
                            if let sourceKeyPhoto = self.pickedPhoto {
                                guard let data = sourceKeyPhoto.jpegData(compressionQuality: 1.0) else { return }
                                photoURL = URL(fileURLWithPath: FileManager.pt.DocumentsDirectory())
                                    .appendingPathComponent("photo.jpg")
                                if let photoURL = photoURL {
                                    try? data.write(to: photoURL)
                                }
                            }
                            
                            let results = try await PTLivePhoto.generate(from: photoURL, videoURL: sourceVideoPath) { percent in
                                Task { @MainActor in
                                    progressView.progress = Float(percent)
                                }
                            }
                            livePhotoView.livePhoto = results.0
                            livePhotoView.startPlayback(with: .hint)

                            Task {
                                do {
                                    let success = try await PTLivePhoto.saveToLibrary(results.1)
                                    if success {
                                        PTAlertTipsViewController.tipsAlertShow(title: "Live Photo Saved.The live photo was successfully saved to Photos.", icon: .Done)
                                    } else {
                                        PTAlertTipsViewController.tipsAlertShow(title: "Live Photo Not Saved.The live photo was not saved to Photos.", icon: .Error)
                                    }
                                } catch {
                                    PTAlertTipsViewController.tipsAlertShow(title: error.localizedDescription, icon: .Error)
                                }
                            }
                        } catch {
                            PTAlertTipsViewController.tipsAlertShow(title: error.localizedDescription, icon: .Error)
                        }
                    }
                case String.LivePhotoDisassemble:
                    self.livePhotoMediaSelect(type: .LivePhoto) { result in
                        if result.asset.pt.isLivePhoto() {
                            result.asset.pt.convertPHAssetToPHLivePhoto { livePhoto in
                                if let lPhoto = livePhoto {
                                    Task { @MainActor in
                                        livePhotoView.livePhoto = lPhoto
                                        livePhotoView.startPlayback(with: .hint)
                                        Task { @MainActor in
                                            do {
                                                let result = try await PTLivePhoto.extractResources(from: lPhoto)
                                                self.disassembleImageURL = result.pairedImage
                                                self.pickedVideoURL = result.pairedVideo
                                                if let keyPhotoPath = self.disassembleImageURL {
                                                    if FileManager.pt.judgeFileOrFolderExists(filePath: keyPhotoPath.path) {
                                                        guard let keyPhotoImage = UIImage(contentsOfFile: keyPhotoPath.path) else {
                                                            return
                                                        }
                                                        showImageView.image = keyPhotoImage
                                                    }
                                                }
                                                if let pairedVideoPath = self.pickedVideoURL?.path  {
                                                    if FileManager.pt.judgeFileOrFolderExists(filePath: pairedVideoPath) {
                                                        let fileURL = URL(fileURLWithPath: pairedVideoPath)
                                                        UIImage.pt.getVideoFirstImage(videoUrl: fileURL.absoluteString) { image in
                                                            videoImageView.image = image
                                                        }
                                                    }
                                                }
                                            } catch {
                                                PTNSLogConsole("Live Photo 资源提取失败：\(error)")
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                default: break
                }
            }
            
            view.addSubviews([livePhotoView,showImageView,videoImageView,progressView,createButton])
            livePhotoView.snp.makeConstraints { make in
                make.left.right.equalToSuperview().inset(PTAppBaseConfig.share.defaultViewSpace)
                make.top.equalToSuperview().inset(self.sheetViewController?.options.pullBarHeight ?? 0)
                make.height.equalTo(150)
            }
            
            showImageView.snp.makeConstraints { make in
                make.left.equalTo(livePhotoView)
                make.top.equalTo(livePhotoView.snp.bottom).offset(10)
                make.right.equalTo(self.view.snp.centerX).offset(-5)
                make.height.equalTo(livePhotoView)
            }
            
            videoImageView.snp.makeConstraints { make in
                make.left.equalTo(self.view.snp.centerX).offset(5)
                make.top.bottom.equalTo(showImageView)
                make.right.equalTo(livePhotoView)
            }
            
            progressView.snp.makeConstraints { make in
                make.top.equalTo(showImageView.snp.bottom).offset(10)
                make.left.right.equalTo(livePhotoView)
                make.height.equalTo(20)
            }
            
            createButton.snp.makeConstraints { make in
                make.left.right.equalTo(livePhotoView)
                make.height.equalTo(34)
                make.top.equalTo(progressView.snp.bottom).offset(10)
            }
        default:
            break
        }
    }
    
    func livePhotoMediaSelect(type:PTLivePhotoMediaSelectedType,mediaSelectedCallback:@escaping ((PTResultModel)->Void)) {
        var selectionOptions = PTMediaLibSelectionOptions.singleImage
        switch type {
        case .Image:
            selectionOptions.allowSelectImage = true
            selectionOptions.allowSelectVideo = false
            selectionOptions.imageFilter = .regularImageOnly
        case .Video:
            selectionOptions.allowSelectImage = false
            selectionOptions.allowSelectVideo = true
            selectionOptions.imageFilter = .all
        case .LivePhoto:
            selectionOptions.allowSelectImage = true
            selectionOptions.allowSelectVideo = false
            selectionOptions.imageFilter = .livePhotoOnly
        }
        selectionOptions.allowSelectGif = false
        selectionOptions.allowEditVideo = false
        selectionOptions.maxSelectCount = 1
        selectionOptions.maxVideoSelectCount = 1
        selectionOptions.allowTakePhotoInLibrary = false

        let vc = PTMediaLibViewController()
        vc.selectionOptions = selectionOptions
        vc.mediaLibShow()
        vc.selectedHudStatusBlock = { result in
            Task { @MainActor in
                if result {
                    PTAlertTipsViewController.tipsAlertShow(icon: .Heart)
                } else {
                    PTAlertTipsViewController.tipsAlertShow(icon: .Done)
                }
            }
        }
        vc.selectImageBlock = { result, isOriginal in
            if result.count > 0 {
                PTNSLogConsole("选择了视频\(result)")
                guard let firstResult = result.first else { return }
                mediaSelectedCallback(firstResult)
            } else {
                Task { @MainActor in
                    PTAlertTipsViewController.tipsAlertShow(title:"沒有選擇媒体",icon: .Error)
                }
            }
        }
    }
}

extension PTLegacyDemoDetailViewController {
    func alert(title:String,message:String) {
        UIViewController.drop(title: title,subTitle: message)
    }
}

extension PTLegacyDemoDetailViewController : PHLivePhotoViewDelegate { }

extension PTLegacyDemoDetailViewController : PTFlexibleSteppedProgressBarDelegate {
    func progressBar(_ progressBar: PTFlexibleSteppedProgressBar,
                 didSelectItemAtIndex index: Int) {
        PTNSLogConsole("Index selected!")
    }
    
    func progressBar(_ progressBar: PTFlexibleSteppedProgressBar,
                 willSelectItemAtIndex index: Int) {
        PTNSLogConsole("Index selected!")
    }

    func progressBar(_ progressBar: PTFlexibleSteppedProgressBar,
                     canSelectItemAtIndex index: Int) -> Bool {
        return false
    }

    func progressBar(_ progressBar: PTFlexibleSteppedProgressBar,
                     textAtIndex index: Int, position: PTFlexibleSteppedProgressBarTextLocation) -> String {
        switch position {
        case .top:
            return ""
        case .bottom:
            switch index {
                
            case 0: return "First"
            case 1: return "Second"
            case 2: return "Third"
            case 3: return "Fourth"
            case 4: return "Fifth"
            default: return "Date"
                
            }
        case .center:
            return ""
        }
    }
}
