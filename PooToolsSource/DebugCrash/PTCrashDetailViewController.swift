//
//  PTCrashDetailViewController.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 2024/5/27.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit
#if SWIFT_PACKAGE
import ptools
import PooToolsPDF
#endif
import SnapKit
#if SWIFT_PACKAGE
import PToolsSymbols
#endif

class PTCrashDetailViewController: PTBaseViewController {
    
    fileprivate var viewModel:PTCrashDetailModel!
        
    lazy var newCollectionView:PTCollectionView = {
        let config = PTCollectionViewConfig()
        config.viewType = .Custom
        config.refreshWithoutAnimation = true
        
        let view = PTCollectionView(viewConfig: config)
        view.customerLayout = { index,model in
            return UICollectionView.waterFallLayout(data: model.rows,rowCount: 1,itemOriginalX: 0, itemSpace: 0) { subIndex, objc in
                var baseRowHeight:CGFloat = 44
                let font:UIFont = .appfont(size: 16)
                if let rowModel = objc as? PTRows,let cellModel = rowModel.dataModel as? PTFusionCellModel {
                    let viewHeight = UIView.sizeFor(string: (cellModel.name + cellModel.content), font: font,width: CGFloat.kSCREEN_WIDTH).height
                    if viewHeight > baseRowHeight {
                        baseRowHeight = viewHeight
                    }
                }
                return baseRowHeight
            }
        }
        view.headerInCollection = { kind,collectionView,model,index in
            if let headerId = model.headerReuseID,!headerId.stringIsEmpty(),let header = collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: headerId, for: index) as? PTFusionHeader,let headerModel = model.headerDataModel as? PTFusionCellModel {
                header.sectionModel = headerModel
                return header
            }
            return nil
        }
        view.cellInCollection = { collection,itemSection,indexPath in
            if let itemRow = itemSection.rows?[indexPath.row],let cell = collection.dequeueReusableCell(withReuseIdentifier: itemRow.reuseID, for: indexPath) as? PTFusionCell,let cellModel = itemRow.dataModel as? PTFusionCellModel {
                cell.cellModel = cellModel
                return cell
            }
            return nil
        }
        view.collectionDidSelect = { collection,model,indexPath in
            if PTCrashDetailViewController.Features(rawValue: indexPath.section)?.title == "Context" {
                let cellModel = self.viewModel.dataSourceForItem(indexPath)
                if cellModel?.title == "Snapshot" {
                    let image = self.viewModel.data.context.uiImage
                    let vc = PTDebugSnapshotViewController(snapshotImage: image)
                    self.navigationController?.pushViewController(vc, animated: true)
                }
            }
        }
        return view
    }()
    
    lazy var backButton:UIButton = {
        let button = baseButtonCreate(image: UIImage(.arrow.uturnLeftCircle))
        button.addActionHandlers(handler: { _ in
            self.navigationController?.popViewController(animated: true)
        })
        return button
    }()

    lazy var shareButton:UIButton = {
        let shareButton = baseButtonCreate(image: UIImage(.square.andArrowUp))
        shareButton.addActionHandlers { sender in
            guard PTDebugManager.shared.isAllowed(.share, capability: .crash) else { return }
            // Crash export is a deliberately narrow, typed safe section. A
            // screenshot can contain user data and consoleOutput can contain
            // raw headers, so neither is exported by the default action.
            let body = PTDebugShareManager.redactedText(self.viewModel.getAllValues())
            guard let pdf = PTPDFManager.generatePDF(title: "Crash",
                                                     body: body,
                                                     image: nil,
                                                     logs: "") else {
                PTNSLogConsole("Failure in create PDF")
                return
            }
            guard let package = PTDebugShareManager.authorizedDiagnosticPackage(
                data: pdf,
                fileName: "Crash-\(UUID().uuidString).pdf",
                capability: .crash) else { return }
            PTDebugShareManager.shareDiagnosticPackage(package)
        }
        return shareButton
    }()

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        setCustomBackButtonView(backButton)
        setCustomRightButtons(buttons: [shareButton])
        shareButton.isEnabled = PTDebugManager.shared.isAllowed(.share, capability: .crash)
    }
    
    init(viewModel: PTCrashDetailModel!) {
        self.viewModel = viewModel
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        
        let collectionInset:CGFloat = CGFloat.kTabbarSaveAreaHeight
        let collectionInset_Top:CGFloat = CGFloat.kNavBarHeight_Total
        
        newCollectionView.contentCollectionView.contentInsetAdjustmentBehavior = .never
        newCollectionView.contentCollectionView.contentInset.top = collectionInset_Top
        newCollectionView.contentCollectionView.contentInset.bottom = collectionInset
        newCollectionView.contentCollectionView.verticalScrollIndicatorInsets.bottom = collectionInset

        view.addSubviews([newCollectionView])
        newCollectionView.snp.makeConstraints { make in
            make.left.right.bottom.equalToSuperview()
            make.top.equalToSuperview()
        }
                
        loadListData()
    }
    
    func loadListData() {
        var sections = [PTSection]()
        
        PTCrashDetailViewController.Features.allCases.enumerated().forEach { index,value in
            var rows = [PTRows]()
            let rowCount = self.viewModel.numberOfItems(section: index)
            for i in 0..<rowCount {
                let cellRealModel = self.viewModel.dataSourceForItem(IndexPath(row: i, section: index))
                switch PTCrashDetailViewController.Features(rawValue: index) {
                case .details,.stackTrace:
                    let cellModel = self.normalCellModel(name: cellRealModel?.title ?? "", content: cellRealModel?.detail ?? "")
                    let row = PTRows(dataModel: cellModel)
                    row.cellClass = PTFusionCell.self
                    rows.append(row)
                case .context:
                    let cellModel = self.tapCellModel(name: cellRealModel?.title ?? "")
                    let row = PTRows(dataModel: cellModel)
                    row.cellClass = PTFusionCell.self
                    rows.append(row)
                default:
                    break
                }
            }
            let headerModel = PTFusionCellModel()
            headerModel.name = value.title
            headerModel.cellFont = .appfont(size: 18,bold: true)
            let section = PTSection(headerHeight: 34,rows: rows,headerDataModel: headerModel)
            section.headerClass = PTFusionHeader.self
            sections.append(section)
        }
        
        newCollectionView.showCollectionDetail(collectionData: sections)
    }
    
    func normalCellModel(name:String,content:String) -> PTFusionCellModel {
        let model = PTFusionCellModel()
        model.name = name
        model.content = content
        return model
    }
    
    func tapCellModel(name:String) -> PTFusionCellModel {
        let model = PTFusionCellModel()
        model.name = name
        model.accessoryType = .DisclosureIndicator
        model.disclosureIndicatorImage = "▶️".emojiToImage(emojiFont: .appfont(size: 14))
        return model
    }
}

extension PTCrashDetailViewController {
    enum Features: Int, CaseIterable {
        case details
        case context
        case stackTrace

        var title: String {
            switch self {
            case .details:
                return "Detail"
            case .context:
                return "Context"
            case .stackTrace:
                return "Stack Trace"
            }
        }
    }
}
