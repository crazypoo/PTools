//
//  PTNetworkHelper.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 2024/5/27.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit
#if SWIFT_PACKAGE
import ptools
#endif
import SnapKit

let PTNetworkFloatingTap = 9998

// MARK: - 全局网络监控控制助手
@MainActor
final class PTNetworkHelper {
    static let shared = PTNetworkHelper()

    var mainColor: UIColor
    var protobufTransferMap: [String: [String]]?
    var isNetworkEnable: Bool

    var floatingView: PFloatingButton?
    private weak var preferredHostWindow: UIWindow?
    lazy var speedLabel: UILabel = {
        let label = UILabel()
        label.backgroundColor = .black
        label.textColor = .white
        label.numberOfLines = 0
        label.font = .appfont(size: 10)
        label.textAlignment = .center
        return label
    }()
    var measurementsTimer: Timer?
    private var speedUpdateTask: Task<Void, Never>?
    private var speedUpdateTaskID: UUID?
    private var speedUpdateGeneration: UInt64 = 0
    private let lifecycleBag = PTLifecycleBag()

    private init() {
        self.mainColor = UIColor(hexString: "#42d459") ?? UIColor.green
        self.isNetworkEnable = false
    }

    // English: Receive the already-created console window without resolving LocalConsole.shared during its initialization.
    // Español: Recibe la ventana de consola ya creada sin resolver LocalConsole.shared durante su inicialización.
    // 中文：接收已经创建好的控制台窗口，避免在 LocalConsole 初始化期间再次解析 LocalConsole.shared。
    func setPreferredHostWindow(_ window: UIWindow?) {
        preferredHostWindow = window
    }

    @MainActor func enable() {
        guard !isNetworkEnable else { return }
        speedUpdateGeneration &+= 1
        isNetworkEnable = true
        PTCustomHTTPProtocol.start()
        floatingButtonCreate()
        // 开启每秒刷新悬浮窗网速显示的定时器
        measurementsTimer = Timer.scheduledTimer(timeInterval: 1, target: self, selector: #selector(updateSpeedLabels), userInfo: nil, repeats: true)
        if let measurementsTimer {
            lifecycleBag.store(measurementsTimer)
        }
    }

    func disable() {
        guard isNetworkEnable else { return }
        speedUpdateGeneration &+= 1
        isNetworkEnable = false
        PTCustomHTTPProtocol.stop()
        lifecycleBag.invalidate()
        if let floatingView = floatingView {
            floatingView.removeFromSuperview()
            self.floatingView = nil
        }
        measurementsTimer?.invalidate()
        measurementsTimer = nil
        speedUpdateTask?.cancel()
        speedUpdateTask = nil
        speedUpdateTaskID = nil
        preferredHostWindow = nil
    }
    
    @MainActor private func floatingButtonCreate() {
        if floatingView == nil {
            guard let hostView = preferredHostWindow ?? PTSceneContext.activeWindow() else { return }
            let y = max(0, hostView.safeAreaInsets.top) + 30
            floatingView = PFloatingButton(inView: hostView, frame: CGRect(x: PTAppBaseConfig.share.defaultViewSpace, y: y, width: 100, height: 40))
            floatingView?.tag = PTNetworkFloatingTap
            floatingView?.autoDocking = false
            floatingView?.addSubview(speedLabel)
            speedLabel.snp.makeConstraints { make in
                make.edges.equalToSuperview()
            }
        }
    }
    
    @MainActor @objc private func updateSpeedLabels() {
        guard speedUpdateTask == nil else { return }
        let generation = speedUpdateGeneration
        let taskID = UUID()
        speedUpdateTaskID = taskID
        speedUpdateTask = Task { @MainActor [weak self] in
            defer {
                if let self, self.speedUpdateTaskID == taskID {
                    self.speedUpdateTask = nil
                    self.speedUpdateTaskID = nil
                }
            }
            let downloadSpeed = await PTNetworkThroughputMeter.shared.averageDownloadSpeed() / 1024.0
            let uploadSpeed = await PTNetworkThroughputMeter.shared.averageUploadSpeed() / 1024.0

            guard let self,
                  self.isNetworkEnable,
                  self.speedUpdateGeneration == generation,
                  self.speedUpdateTaskID == taskID else { return }
            self.speedLabel.text = String(format: "↑ %.2f KB/s\n↓ %.2f KB/s", uploadSpeed, downloadSpeed)
        }
    }
}
