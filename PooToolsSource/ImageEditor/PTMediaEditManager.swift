//
//  PTMediaEditManager.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 2/12/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import UIKit
import Photos

#if SWIFT_PACKAGE
// English: Import the shared filter model used by undo and redo actions.
// Español: Importamos el modelo de filtros compartido usado por las acciones de deshacer y rehacer.
// 中文：显式导入撤销和重做操作使用的共享滤镜模型。
import PooToolsHarbethKit
#endif

public enum PTMediaEditorAction {
    case draw(PTDrawPath)
    case clip(oldStatus: PTClipStatus, newStatus: PTClipStatus)
    case sticker(oldState: PTBaseStickertState?, newState: PTBaseStickertState?)
    case mosaic(PTDrawPath)
    case filter(oldFilter: PTHarBethFilter?, newFilter: PTHarBethFilter?)
    case adjust(oldStatus: PTAdjustStatus, newStatus: PTAdjustStatus)
    case imageSticker(oldState: PTBaseStickertState?, newState: PTBaseStickertState?)
}

public protocol PTMediaEditorManagerDelegate: AnyObject {
    func editorManager(_ manager: PTMediaEditManager, didUpdateActions actions: [PTMediaEditorAction], redoActions: [PTMediaEditorAction])
    
    func editorManager(_ manager: PTMediaEditManager, undoAction action: PTMediaEditorAction)
    
    func editorManager(_ manager: PTMediaEditManager, redoAction action: PTMediaEditorAction)
}

public class PTMediaEditManager:NSObject {
    
    public private(set) var actions: [PTMediaEditorAction] = []
    public private(set) var redoActions: [PTMediaEditorAction] = []

    public weak var delegate: PTMediaEditorManagerDelegate?
    
    public init(actions: [PTMediaEditorAction] = []) {
        self.actions = actions
        // The redo stack contains only actions undone during the current
        // editing session. Treating the initial history as redoable makes the
        // first redo button replay an action that was never undone.
        redoActions = []
    }

    public func storeAction(_ action: PTMediaEditorAction) {
        actions.append(action)
        // A new branch invalidates every previously undone action.
        redoActions.removeAll(keepingCapacity: true)
        
        deliverUpdate()
    }

    public func undoAction() {
        guard let preAction = actions.popLast() else { return }
        redoActions.append(preAction)
        delegate?.editorManager(self, undoAction: preAction)
        deliverUpdate()
    }
    
    public func redoAction() {
        guard let action = redoActions.popLast() else { return }
        actions.append(action)
        
        delegate?.editorManager(self, redoAction: action)
        deliverUpdate()
    }

    private func deliverUpdate() {
        delegate?.editorManager(self, didUpdateActions: actions, redoActions: redoActions)
    }
}
