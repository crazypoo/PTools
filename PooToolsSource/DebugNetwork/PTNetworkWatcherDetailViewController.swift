//
//  PTNetworkWatcherDetailViewController.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 2024/5/27.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit
#if SWIFT_PACKAGE
import ptools
import PooToolsSearchBar
#endif
import SnapKit
#if SWIFT_PACKAGE
import PToolsSymbols
#endif

// MARK: - 单条请求深度详情展示页面
class PTNetworkWatcherDetailViewController: PTBaseViewController {

    private var localLayoutWidth: CGFloat {
        max(viewIfLoaded?.bounds.width ?? PTSceneContext.activeWindow()?.bounds.width ?? 0, 0)
    }

    fileprivate var viewModel: PTHttpModel!
    private var infos: [Config]!
    private var filteredInfos: [Config] = []
    private var currentInfos: [Config] {
        return searchIsActivity ? filteredInfos : infos
    }
    
    fileprivate var searchIsActivity: Bool = false

    private lazy var timelineView: PTNetworkTimelineView = {
        let view = PTNetworkTimelineView()
        view.configure(metrics: viewModel.networkMetrics,
                       responseBytes: Int64(viewModel.responseData?.count ?? 0))
        return view
    }()
        
    lazy var searchBar: PTSearchBar = {
        let view = PTSearchBar()
        view.searchBarOutViewColor = .clear
        view.searchTextFieldBackgroundColor = .lightGray
        view.searchBarTextFieldCornerRadius = 0
        view.searchBarTextFieldBorderWidth = 0
        view.searchPlaceholderColor = .gray
        view.searchPlaceholder = "Search"
        view.viewCorner(radius: 17)
        view.bounds = CGRect(origin: .zero, size: CGSizeMake(320, 34))
        return view
    }()

    private lazy var titleViewContailer: PTNavTitleContainer = {
        let view = PTNavTitleContainer()
        view.addSubviews([searchBar])
        searchBar.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        view.snp.makeConstraints { make in
            make.width.equalTo(max(0, self.localLayoutWidth - PTAppBaseConfig.share.defaultViewSpace * 4 - 88))
            make.height.equalTo(32)
        }
        return view
    }()

    lazy var newCollectionView: PTCollectionView = {
        let config = PTCollectionViewConfig()
        config.viewType = .Custom
        config.refreshWithoutAnimation = true
        
        let view = PTCollectionView(viewConfig: config)
        view.headerInCollection = { kind, collectionView, model, index in
            if let header = collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: model.headerReuseID ?? "", for: index) as? PTFusionHeader, let headerModel = model.headerDataModel as? PTFusionCellModel {
                header.sectionModel = headerModel
                return header
            }
            return nil
        }
        view.customerLayout = { sectionIndex, sectionModel in
            if let headerModel = sectionModel.headerDataModel as? PTFusionCellModel {
                if headerModel.name == "Simple info" {
                    return UICollectionView.girdCollectionLayout(data: sectionModel.rows, groupWidth: self.localLayoutWidth, itemHeight: 64, cellRowCount: 1, originalX: 0)
                } else {
                    var customers = [NSCollectionLayoutGroupCustomItem]()
                    var groupH: CGFloat = 0
                    let screenW: CGFloat = self.localLayoutWidth
                    let cellModel = self.currentInfos[sectionIndex - 1]
                    var cellHeight: CGFloat = UIView.sizeFor(string: cellModel.description, font: .appfont(size: 12), width: screenW - PTAppBaseConfig.share.defaultViewSpace * 2).height + 10
                    if cellHeight < 64 { cellHeight = 64 }
                    
                    let customItem = NSCollectionLayoutGroupCustomItem(frame: CGRect(x: 0, y: groupH, width: screenW, height: cellHeight), zIndex: 1000)
                    customers.append(customItem)
                    groupH = cellHeight

                    let bannerGroupSize = NSCollectionLayoutSize(widthDimension: .absolute(screenW), heightDimension: .absolute(groupH))
                    return NSCollectionLayoutGroup.custom(layoutSize: bannerGroupSize, itemProvider: { _ in customers })
                }
            } else {
                return UICollectionView.girdCollectionLayout(data: sectionModel.rows, itemHeight: 0)
            }
        }
        view.cellInCollection = { collection, itemSection, indexPath in
            if let itemRow = itemSection.rows?[indexPath.row], let _ = itemSection.headerDataModel as? PTFusionCellModel {
                let baseCell = collection.dequeueReusableCell(withReuseIdentifier: itemRow.reuseID, for: indexPath)
                switch baseCell {
                case let cell as PTNetworkWatcherCell:
                    if let cellModel = itemRow.dataModel as? PTHttpModel { cell.configure(legacyModel: cellModel) }
                    return cell
                case let cell as PTNetworkWatcherDetailCell:
                    let cellModel = self.currentInfos[indexPath.section - 1]
                    cell.setup(cellModel.description, self.searchBar.text)
                    return cell
                default:
                    return nil
                }
            }
            return nil
        }
        return view
    }()

    lazy var backButton: UIButton = {
        let button = baseButtonCreate(image: UIImage(.arrow.uturnLeftCircle))
        button.addActionHandlers { [weak self] _ in self?.navigationController?.popViewController(animated: true) }
        return button
    }()

    lazy var shareButton: UIButton = {
        let shareButton = baseButtonCreate(image: UIImage(.square.andArrowUp))
        shareButton.addActionHandlers { [weak self] _ in
            guard let self = self else { return }
            let logText = self.formatLog(model: self.viewModel)
            var fileName = self.viewModel.url?.path.replacingOccurrences(of: "/", with: "-") ?? "-log"
            if !fileName.isEmpty { fileName.removeFirst() }
            PTDebugShareManager.generateFileAndShare(text: logText,
                                                     fileName: fileName,
                                                     capability: .network)
        }
        return shareButton
    }()

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        setCustomBackButtonView(backButton)
        setCustomTitleView(titleViewContailer)
        setCustomRightButtons(buttons: [shareButton])
    }

    init(viewModel: PTHttpModel!) {
        self.viewModel = viewModel
        self.infos = .init(model: viewModel)
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
        
    override func viewDidLoad() {
        super.viewDidLoad()
        let collectionInset: CGFloat = max(0, view.safeAreaInsets.bottom)
        let collectionInset_Top = PTNavigationBarManager.shared.currentNavigationTopInset(in: view,
                                                                                             navigationController: navigationController)
        
        newCollectionView.contentCollectionView.contentInsetAdjustmentBehavior = .never
        newCollectionView.contentCollectionView.contentInset.top = 0
        newCollectionView.contentCollectionView.contentInset.bottom = collectionInset
        newCollectionView.contentCollectionView.verticalScrollIndicatorInsets.bottom = collectionInset

        view.addSubviews([timelineView, newCollectionView])
        timelineView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(collectionInset_Top)
            make.left.right.equalToSuperview().inset(PTAppBaseConfig.share.defaultViewSpace)
            make.height.equalTo(154)
        }
        newCollectionView.snp.makeConstraints { make in
            make.left.right.bottom.equalToSuperview()
            make.top.equalTo(timelineView.snp.bottom).offset(8)
        }
        loadListModel()
    }
    
    func loadListModel() {
        var sections = [PTSection]()
        
        let simpleData_row = PTRows(dataModel: viewModel)
        simpleData_row.cellClass = PTNetworkWatcherCell.self
        let headerModel_simple = PTFusionCellModel()
        headerModel_simple.name = "Simple info"
        let section = PTSection(headerHeight: 34, rows: [simpleData_row], headerDataModel: headerModel_simple)
        section.headerClass = PTFusionHeader.self
        sections.append(section)
        
        if !currentInfos.isEmpty {
            let sectionInfos = currentInfos.map { value in
                let headerModel = PTFusionCellModel()
                headerModel.name = value.title
                let row = PTRows()
                row.cellClass = PTNetworkWatcherDetailCell.self
                let section_detail = PTSection(headerHeight: 34, rows: [row], headerDataModel: headerModel)
                section_detail.headerClass = PTFusionHeader.self
                return section_detail
            }
            sections.append(contentsOf: sectionInfos)
        }
        newCollectionView.showCollectionDetail(collectionData: sections)
    }
    
    private func formatLog(model: PTHttpModel) -> String {
        return """
        [\(model.method ?? "")] \(model.startTime ?? "") (\(model.statusCode ?? ""))

        ------- URL -------
        \(model.url?.absoluteString ?? "No data")

        ------- REQUEST HEADER -------
        \(model.requestHeaderFields?.formattedString() ?? "No data")

        ------- REQUEST -------
        \(model.requestData?.formattedString() ?? "No data")

        ------- RESPONSE HEADER -------
        \(model.responseHeaderFields?.formattedString() ?? "No data")

        ------- RESPONSE -------
        \(model.responseData?.formattedString() ?? "No data")

        ------- RESPONSE SIZE -------
        \(model.responseData?.formattedSize() ?? "No data")

        ------- TOTAL TIME -------
        \(model.totalDuration ?? "No data")

        ------- MIME TYPE -------
        \(model.mimeType ?? "No data")
        """
    }
}

extension PTNetworkWatcherDetailViewController {
    struct Config {
        let title: String
        let description: String
    }
}

// 🌟 全面切换至标准化命名的 mimeType 字段
extension [PTNetworkWatcherDetailViewController.Config] {
    init(model: PTHttpModel) {
        self = [
            .init(title: "TOTAL TIME", description: model.totalDuration ?? "No data"),
            .init(title: "REQUEST HEADER", description: model.requestHeaderFields?.formattedString() ?? "No data"),
            .init(title: "REQUEST", description: model.requestData?.formattedString() ?? "No data"),
            .init(title: "RESPONSE HEADER", description: model.responseHeaderFields?.formattedString() ?? "No data"),
            .init(title: "RESPONSE", description: model.responseData?.formattedString() ?? "No data"),
            .init(title: "RESPONSE SIZE", description: model.responseData?.formattedSize() ?? "No data"),
            .init(title: "MIME TYPE", description: model.mimeType ?? "No data")
        ]
    }
}

extension PTNetworkWatcherDetailViewController: UISearchBarDelegate {
    func searchBarShouldBeginEditing(_ searchBar: UISearchBar) -> Bool {
        searchIsActivity = true
        return true
    }
    
    func searchBarShouldEndEditing(_ searchBar: UISearchBar) -> Bool {
        searchIsActivity = false
        return true
    }
    
    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        filteredInfos = searchText.isEmpty ? infos : infos.filter { $0.description.localizedCaseInsensitiveContains(searchText) }
        newCollectionView.clearAllData { [weak self] _ in self?.loadListModel() }
    }
}
