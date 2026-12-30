//
//  PTUserDefultsViewController.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 8/6/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import UIKit
#if SWIFT_PACKAGE
import ptools
#endif
import SnapKit

class PTUserDefultsViewController: PTBaseViewController {
    
    fileprivate let userdefaultShares = PTUserDefaultKeysAndValues.shares
    
    var showAllUserDefaultsKeys:Bool! = false {
        didSet {
            userdefaultShares.showAllUserDefaultsKeys = showAllUserDefaultsKeys
        }
    }
    
    lazy var newCollectionView:PTCollectionView = {
        let config = PTCollectionViewConfig()
        config.viewType = .Normal
        config.itemOriginalX = 0
        config.itemHeight = 64
        config.sectionEdges = NSDirectionalEdgeInsets(top: 10, leading: 0, bottom: 0, trailing: 0)
        
        let view = PTCollectionView(viewConfig: config)
        view.registerClassCells(classs: [PTFusionCell.ID:PTFusionCell.self])
        view.cellInCollection = { collection,itemSection,indexPath in
            if let itemRow = itemSection.rows?[indexPath.row],let cellModel = itemRow.dataModel as? PTFusionCellModel,let cell = collection.dequeueReusableCell(withReuseIdentifier: itemRow.ID, for: indexPath) as? PTFusionCell {
                cell.contentView.backgroundColor = .white
                cell.cellModel = cellModel
                return cell
            }
            return nil
        }
        view.collectionDidSelect = { collection,model,indexPath in
            if let itemRow = model.rows?[indexPath.row],let cellModel = itemRow.dataModel as? PTFusionCellModel,
               let entry = self.userdefaultShares.entry(for: cellModel.name),
               entry.canEdit,
               entry.editValue != nil {
                UIAlertController.base_textfield_alertVC(title:"Edit\n" + cellModel.name,okBtn: "⭕️", cancelBtn: "Cancel", placeHolders: [cellModel.name], textFieldTexts: [entry.editValue ?? cellModel.desc], keyboardType: [.default], textFieldDelegate: self) { result in
                    guard let newValue = result.values.first,
                          self.userdefaultShares.setValue(newValue, for: entry) else { return }
                    self.showDetail()
                }
            }
        }
        return view
    }()
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        let backBtn = PTBaseButton(type: .custom)
        backBtn.setImage("❌".emojiToImage(emojiFont: .appfont(size: 20)), for: .normal)
        backBtn.addActionHandlers { sender in
            self.returnFrontVC()
        }
        
        let cleanBtn = PTBaseButton(type: .custom)
        cleanBtn.setImage("🗑️".emojiToImage(emojiFont: .appfont(size: 20)), for: .normal)
        cleanBtn.addActionHandlers { sender in
            self.clearUserdefults()
        }
        backBtn.frame = CGRectMake(0, 0, PTAppBaseConfig.share.navBarButtonSize, PTAppBaseConfig.share.navBarButtonSize)
        cleanBtn.frame = CGRectMake(0, 0, PTAppBaseConfig.share.navBarButtonSize, PTAppBaseConfig.share.navBarButtonSize)
        setCustomBackButtonView(backBtn)
        setCustomRightButtons(buttons: [cleanBtn])
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        // Do any additional setup after loading the view.
        
        view.backgroundColor = PTAppBaseConfig.share.viewControllerBaseBackgroundColor
        
        let dic = UserDefaults.standard.dictionaryRepresentation()
        PTNSLogConsole(dic,levelType: PTLogMode,loggerType: .userDefaults)
        
        view.addSubview(newCollectionView)
        newCollectionView.snp.makeConstraints { make in
            make.left.right.bottom.equalToSuperview()
            make.top.equalToSuperview()
        }
        
        showDetail()
    }
    
    func showDetail() {
        var mSections = [PTSection]()

        let userdefultArrs = userdefaultShares.entries().map { entry in
            let model = PTFusionCellModel()
            // English: Debug values are dynamic; render them descriptively instead of forcing a CVarArg cast.
            // Español: Los valores de depuración son dinámicos; se representan descriptivamente sin forzar CVarArg.
            // 中文：调试值是动态类型，使用描述性字符串展示，避免强制转换为 CVarArg。
            model.name = entry.key
            model.desc = entry.displayValue
            model.haveLine = .Normal
            model.haveTopLine = .NO
            model.accessoryType = .DisclosureIndicator
            model.disclosureIndicatorImage = "➡️".emojiToImage(emojiFont: .appfont(size: 14))
            return model
        }
        
        let rows = userdefultArrs.map { PTRows(ID: PTFusionCell.ID, dataModel: $0) }
        let cellSection = PTSection(rows: rows)
        mSections.append(cellSection)
        
        newCollectionView.showCollectionDetail(collectionData: mSections)
    }
    
    func clearUserdefults() {
        UIAlertController.base_alertVC(title: "PT Alert Opps".localized(),msg: "PT UserDefault delete".localized(),okBtns: ["PT Button comfirm".localized()],cancelBtn: "PT Button cancel".localized()) {
            
        } moreBtn: { index, title in
            // Never remove the whole persistent domain from a Debug browser.
            // Delete only the explicitly displayed keys after confirmation.
            self.userdefaultShares.entries().forEach { entry in
                _ = self.userdefaultShares.removeValue(for: entry)
            }
            self.showDetail()
        }
    }
}

extension PTUserDefultsViewController:UITextFieldDelegate {}

#if POOTOOLS_ROUTER
extension PTUserDefultsViewController:@MainActor PTRouterable {
    public static var priority: UInt {
        PTRouterDefaultPriority
    }

    public static var patternString: [String] {
        ["scheme://route/userdefault"]
    }
    
    public static func registerAction(info: [String : Any]) -> Any {
        let vc = PTUserDefultsViewController()
        return vc
    }
}
#endif
