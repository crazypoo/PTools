//
//  PTLogConsoleViewController.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 2024/6/3.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit
#if SWIFT_PACKAGE
import ptools
#endif
import SnapKit
#if SWIFT_PACKAGE
import PToolsSymbols
#endif
#if canImport(PToolsUIFoundation)
import PToolsUIFoundation
#endif

@MainActor
class PTLogConsoleViewController: PTBaseViewController {
    private var reloadGeneration = UUID()

    lazy var valueSwitch:PTSwitch = {
        let view = PTSwitch()
        view.isOn = PTDebugPreferences.shared.writesLogToFile
        view.valueChangeCallBack = { value in
            Task { @MainActor in
                PTDebugPreferences.shared.writesLogToFile = value
            }
        }
        view.bounds = CGRect(origin: .zero, size: CGSize.SwitchSize)
        return view
    }()
    
    lazy var infoLabel:UITextView = {
        let view = UITextView()
        view.isEditable = false
        return view
    }()
    
    var filePath:String {
        get {
            let cachePath = FileManager.pt.CachesDirectory()
            let logURL = cachePath + "/log.txt"
            return logURL
        }
    }
    
    lazy var backButton:UIButton = {
        let button = baseButtonCreate(image: UIImage(.arrow.uturnLeftCircle))
        button.addActionHandlers { sender in
            self.dismissAnimated()
        }
        return button
    }()
    
    lazy var refreshButton:UIButton = {
        let refreshButton = baseButtonCreate(image: UIImage(.arrow.clockwise))
        refreshButton.addActionHandlers { sender in
            self.reloadText()
        }
        return refreshButton
    }()
    
    lazy var clearButton:UIButton = {
        let clearButton = baseButtonCreate(image: UIImage(.paintbrush))
        clearButton.addActionHandlers { sender in
            let callBack = FileManager.pt.writeToFile(writeType: .TextType, content: "", writePath: self.filePath)
            if callBack.isSuccess {
                self.reloadText()
            }
        }
        return clearButton
    }()
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        setCustomBackButtonView(backButton)
        setCustomRightButtons(buttons: [valueSwitch,refreshButton,clearButton])
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        view.addSubviews([infoLabel])
        infoLabel.snp.makeConstraints { make in
            make.left.right.equalToSuperview()
            make.bottom.equalToSuperview().inset(CGFloat.kTabbarSaveAreaHeight)
            make.top.equalToSuperview().inset(CGFloat.kNavBarHeight_Total)
        }
        
        reloadText()
    }
    
    func reloadText() {
        let generation = UUID()
        reloadGeneration = generation
        let path = filePath
        Task { @MainActor [weak self] in
            let content = await Task.detached(priority: .utility) {
                Self.readTextInChunks(atPath: path)
            }.value

            guard let self,
                  self.reloadGeneration == generation,
                  let content else { return }

            let infoAtt: PTRichText = """
                        \(wrap: .embedding("""
                        \(content,.font(.appfont(size: 14)),.paragraph(.alignment(.left),.lineSpacing(2.5)),.foreground(UIColor { traits in traits.userInterfaceStyle == .dark ? .white : .black }))
                        """))
                        """
            self.infoLabel.attributedText = infoAtt.value
            self.infoLabel.layoutIfNeeded()
            let bottomOffset = max(-self.infoLabel.adjustedContentInset.top,
                                    self.infoLabel.contentSize.height - self.infoLabel.bounds.height + self.infoLabel.adjustedContentInset.bottom)
            self.infoLabel.setContentOffset(CGPoint(x: 0, y: bottomOffset), animated: false)
        }
    }

    private nonisolated static func readTextInChunks(atPath path: String) -> String? {
        guard let handle = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? handle.close() }
        let chunkSize = 64 * 1024
        let maximumBytes = 16 * 1024 * 1024
        var data = Data()
        while data.count < maximumBytes {
            guard let chunk = try? handle.read(upToCount: min(chunkSize, maximumBytes - data.count)),
                  !chunk.isEmpty else { break }
            data.append(chunk)
        }
        return String(decoding: data, as: UTF8.self)
    }
}
