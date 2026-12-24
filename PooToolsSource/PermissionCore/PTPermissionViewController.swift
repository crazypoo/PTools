//
//  PTPermissionViewController.swift
//  PT
//
//  Created by jax on 2022/9/3.
//  Copyright © 2022 Respect. All rights reserved.
//

import UIKit
import SnapKit
#if POOTOOLS_PERMISSION_HEALTH
import HealthKit
#endif

@MainActor
@objcMembers
public class PTPermissionStatic:NSObject {
    public static let share = PTPermissionStatic()
    public var permissionModels:[PTPermissionModel] = [PTPermissionModel]()
    public var permissionSettingFont:UIFont = .appfont(size: 16)
}

@MainActor
@objcMembers
public class PTPermissionViewController: PTListViewController {
    
    fileprivate var permissions:[PTPermissionModel] = []
    fileprivate var permissionStatic = PTPermissionStatic.share
    
    public var viewDismissBlock:PTActionTask?
    
    fileprivate var trackingRequest = false {
        didSet {
            if trackingRequest {
                showRequestFunction()
            }
        }
    }
    
    private lazy var closeButton: PTBaseButton = {
        let button = PTBaseButton(type: .close)
        button.bounds = CGRect(origin: .zero, size: .init(width: PTAppBaseConfig.share.navBarButtonSize, height: PTAppBaseConfig.share.navBarButtonSize))
        button.addActionHandlers { [weak self] _ in
            guard let self else { return }
            self.returnFrontVC { [weak self] in
                PTGCDManager.shared.runOnMain { [weak self] in
                    self?.viewDismissBlock?()
                }
            }
        }
        return button
    }()

    public override func makeListViewConfiguration() -> PTCollectionViewConfig {
        let cConfig = PTCollectionViewConfig()
        cConfig.viewType = .Normal
        cConfig.itemOriginalX = PTAppBaseConfig.share.defaultViewSpace
        cConfig.itemHeight = 88
        cConfig.headerWidthOffset = PTAppBaseConfig.share.defaultViewSpace
        cConfig.decorationItemsType = .Corner
        cConfig.decorationItemsEdges = NSDirectionalEdgeInsets(top: 0, leading: PTAppBaseConfig.share.defaultViewSpace, bottom: 0, trailing: PTAppBaseConfig.share.defaultViewSpace)
        return cConfig
    }

    public override func configureListView(_ listView: PTCollectionView) {
        let decorationEdges = listView.viewConfig.decorationItemsEdges
        listView.decorationViewReset = { [weak self] collection,decorationView,kind,indexPath,sectionModel in
            guard let self, deviceInfo.isPad else { return }
            let width = max(collection.bounds.width, self.view.bounds.width)
            decorationView.frame = CGRectMake(decorationEdges.leading,
                                              0,
                                              max(0, width - decorationEdges.leading - decorationEdges.trailing),
                                              CGFloat(self.permissions.count * 88) + PTPermissionHeader.cellHeight(forWidth: width))
        }

        listView.headerInCollection = { kind,collectionView,model,indexPath in
            if let header = collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: model.headerReuseID ?? "", for: indexPath) as? PTPermissionHeader {
                return header
            }
            return nil
        }
        listView.cellInCollection = { collectionView ,dataModel,indexPath in
            if let itemRow = dataModel.rows?[indexPath.row],let cell = collectionView.dequeueReusableCell(withReuseIdentifier: itemRow.reuseID, for: indexPath) as? PTPermissionCell,let cellModel = itemRow.dataModel as? PTPermissionModel {
                cell.cellModel  = cellModel
                return cell
            }
            return nil
        }

        listView.collectionDidSelect = { [weak self] collectionView, sectionModel, indexPath in
            guard let self else { return }
            if let itemRow = sectionModel.rows?[indexPath.row],let cellModel = itemRow.dataModel as? PTPermissionModel, let cell = collectionView.cellForItem(at: indexPath) as? PTPermissionCell {
                switch cell.cellStatus {
                case .authorized:
                    break
                case .denied:
                    switch cellModel.type {
                    case .tracking:
    #if POOTOOLS_PERMISSION_TRACKING
                        PTPermission.tracking.openSettingPage()
    #endif
                    case .camera:
    #if POOTOOLS_PERMISSION_CAMERA
                        PTPermission.camera.openSettingPage()
    #endif
                    case .photoLibrary:
    #if POOTOOLS_PERMISSION_PHOTO
                        PTPermission.photoLibrary.openSettingPage()
    #endif
                    case .calendar(access: .full):
    #if POOTOOLS_PERMISSION_CALENDAR
                        PTPermission.calendar(access: .full).openSettingPage()
    #endif
                    case .calendar(access: .write):
    #if POOTOOLS_PERMISSION_CALENDAR
                        PTPermission.calendar(access: .write).openSettingPage()
    #endif
                    case .reminders:
    #if POOTOOLS_PERMISSION_REMINDERS
                        PTPermission.reminders.openSettingPage()
    #endif
                    case .notification:
    #if POOTOOLS_PERMISSION_NOTIFICATION
                        PTPermission.notification.openSettingPage()
    #endif
                    case .location(access: .whenInUse):
    #if POOTOOLS_PERMISSION_LOCATION
                        PTPermission.location(access: .whenInUse).openSettingPage()
    #endif
                    case .location(access: .always):
    #if POOTOOLS_PERMISSION_LOCATION
                        PTPermission.location(access: .always).openSettingPage()
    #endif
                    case .motion:
    #if POOTOOLS_PERMISSION_MOTION
                        PTPermission.motion.openSettingPage()
    #endif
                    case .faceID:
    #if POOTOOLS_PERMISSION_FACEIDPERMISSION
                        PTPermission.faceID.openSettingPage()
    #endif
                    case .health:
    #if POOTOOLS_PERMISSION_HEALTH
                        PTPermission.health.openSettingPage()
    #endif
                    case .speech:
    #if POOTOOLS_PERMISSION_SPEECH
                        PTPermission.speech.openSettingPage()
    #endif
                    case .contacts:
    #if POOTOOLS_PERMISSION_CONTACTS
                        PTPermission.contacts.openSettingPage()
    #endif
                    case .microphone:
    #if POOTOOLS_PERMISSION_MIC
                        PTPermission.microphone.openSettingPage()
    #endif
                    case .mediaLibrary:
    #if POOTOOLS_PERMISSION_MEDIA
                        PTPermission.mediaLibrary.openSettingPage()
    #endif
                    case .bluetooth:
    #if POOTOOLS_PERMISSION_BLUETOOTH
                        PTPermission.bluetooth.openSettingPage()
    #endif
                    case .siri:
    #if POOTOOLS_PERMISSION_SIRI
                        PTPermission.siri.openSettingPage()
    #endif
#if POOTOOLS_SPLIT_PERMISSION_CORE || canImport(PToolsPermissionCore)
                    case .custom:
                        break
#endif
                    }
                case .notDetermined:
                    self.permissionRequest(type: cellModel.type)
                case .notSupported:
                    break
                default:
                    break
                }
            }
        }
    }

    public override func prepareListViewLayout(_ listView: PTCollectionView) {
        view.addSubview(closeButton)
        closeButton.snp.makeConstraints { make in
            make.right.equalToSuperview().inset(PTAppBaseConfig.share.defaultViewSpace)
            make.size.equalTo(PTAppBaseConfig.share.navBarButtonSize)
            make.top.equalToSuperview().inset(5)
        }
    }

    public override func installListViewConstraints(_ listView: PTCollectionView) {
        listView.snp.makeConstraints { make in
            make.left.right.bottom.equalToSuperview()
            make.top.equalTo(closeButton.snp.bottom).offset(10)
        }
    }
    
    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        PTCoreUserDefaultsWrapper.shared.AppFirstPermissionShowed = true
    }
    
    public override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        
        viewDismissBlock?()
    }
    
    public override func viewDidLoad() {
        super.viewDidLoad()
        permissions = permissionStatic.permissionModels

        showDetail()
        
        var haveTracking = false
        for value in permissions {
            if value.type.name == PTPermission.Kind.tracking.name {
                haveTracking = true
                break
            }
        }
        
        if haveTracking {
#if POOTOOLS_PERMISSION_TRACKING
                PTPermission.tracking.request {
                    self.trackingRequest = true
                }
#endif
        } else {
            showRequestFunction()
        }
    }
    
    func showRequestFunction() {
        permissions.enumerated().forEach({ index,value in
            permissionRequest(showTracking: false,type: value.type)
        })
    }
    
    func showDetail() {
        var mSections = [PTSection]()
        let permissionRows = permissions.map {
            let row = PTRows(dataModel: $0)
            row.cellClass = PTPermissionCell.self
            return row
        }
        let width = max(listView.bounds.width, view.bounds.width)
        let section = PTSection(headerHeight: PTPermissionHeader.cellHeight(forWidth: width), rows: permissionRows)
        section.headerClass = PTPermissionHeader.self
        mSections.append(section)
        
        listView.layoutIfNeeded()
        listView.showCollectionDetail(collectionData: mSections)
    }
    
    func permissionRequest(showTracking:Bool = true,type:PTPermission.Kind) {
        switch type {
        case .tracking:
#if POOTOOLS_PERMISSION_TRACKING
            if !showTracking {
                PTPermission.tracking.request {
                    Task { @MainActor in
                        self.showDetail()
                    }
                }
            }
#endif
        case .camera:
#if POOTOOLS_PERMISSION_CAMERA
            PTPermission.camera.request {
                Task { @MainActor in
                    self.showDetail()
                }
            }
#endif
        case .photoLibrary:
#if POOTOOLS_PERMISSION_PHOTO
            PTPermission.photoLibrary.request {
                Task { @MainActor in
                    self.showDetail()
                }
            }
#endif
        case .calendar(access: .full):
#if POOTOOLS_PERMISSION_CALENDAR
            PTPermission.calendar(access: .full).request {
                Task { @MainActor in
                    self.showDetail()
                }
            }
#endif
        case .calendar(access: .write):
#if POOTOOLS_PERMISSION_CALENDAR
            PTPermission.calendar(access: .write).request {
                Task { @MainActor in
                    self.showDetail()
                }
            }
#endif
        case .reminders:
#if POOTOOLS_PERMISSION_REMINDERS
            PTPermission.reminders.request {
                Task { @MainActor in
                    self.showDetail()
                }
            }
#endif
        case .notification:
#if POOTOOLS_PERMISSION_NOTIFICATION
            PTPermission.notification.request {
                Task { @MainActor in
                    self.showDetail()
                }
            }
#endif
        case .location(access: .whenInUse):
#if POOTOOLS_PERMISSION_LOCATION
            PTPermission.location(access: .whenInUse).request {
                Task { @MainActor in
                    self.showDetail()
                }
            }
#endif
        case .location(access: .always):
#if POOTOOLS_PERMISSION_LOCATION
            PTPermission.location(access: .always).request {
                Task { @MainActor in
                    self.showDetail()
                }
            }
#endif
        case .health:
#if POOTOOLS_PERMISSION_HEALTH
            if let quantityType = HKQuantityType.quantityType(forIdentifier: HKQuantityTypeIdentifier.stepCount) {
                PTPermissionHealth.request(forReading: [quantityType], writing: Set<HKSampleType>()) {
                    Task { @MainActor in
                        self.showDetail()
                    }
                }
            }
#endif
        case .speech:
#if POOTOOLS_PERMISSION_SPEECH
            PTPermission.speech.request {
                Task { @MainActor in
                    self.showDetail()
                }
            }
#endif
        case .faceID:
#if POOTOOLS_PERMISSION_FACEIDPERMISSION
            PTPermission.faceID.request {
                Task { @MainActor in
                    self.showDetail()
                }
            }
#endif
        case .motion:
#if POOTOOLS_PERMISSION_MOTION
            PTPermission.motion.request {
                Task { @MainActor in
                    self.showDetail()
                }
            }
#endif
        case .contacts:
#if POOTOOLS_PERMISSION_CONTACTS
            PTPermission.contacts.request {
                Task { @MainActor in
                    self.showDetail()
                }
            }
#endif
        case .microphone:
#if POOTOOLS_PERMISSION_MIC
            PTPermission.microphone.request {
                Task { @MainActor in
                    self.showDetail()
                }
            }
#endif
        case .mediaLibrary:
#if POOTOOLS_PERMISSION_MEDIA
            PTPermission.mediaLibrary.request {
                Task { @MainActor in
                    self.showDetail()
                }
            }
#endif
        case .bluetooth:
#if POOTOOLS_PERMISSION_BLUETOOTH
            PTPermission.bluetooth.request {
                Task { @MainActor in
                    self.showDetail()
                }
            }
#endif
        case .siri:
#if POOTOOLS_PERMISSION_SIRI
            PTPermission.siri.request {
                Task { @MainActor in
                    self.showDetail()
                }
            }
#endif
#if POOTOOLS_SPLIT_PERMISSION_CORE || canImport(PToolsPermissionCore)
        case .custom:
            break
#endif
        }
    }
    
    public func permissionShow(vc:UIViewController) {
        modalPresentationStyle = .formSheet
        vc.showDetailViewController(self, sender: nil)
    }
}
