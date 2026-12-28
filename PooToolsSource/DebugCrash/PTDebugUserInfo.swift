//
//  PTDebugUserInfo.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 2024/5/27.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit
#if SWIFT_PACKAGE
import ptools
#endif
#if SWIFT_PACKAGE
import PToolsDevice
#endif

enum PTDebugUserInfo {

    struct Info {
        let title: String
        let detail: String
    }

    @MainActor static var infos: [Info] {
        [
            getAppVersionInfo(),
            getAppBuildInfo(),
            getBundleName(),
            getBundleId(),
            getScreenResolution(),
            getDeviceModelInfo(),
            getIOSVersionInfo(),
            getMeasureAppStartUpTime(),
            getReachability()
        ].compactMap { $0 }
    }

    @MainActor static func getAppVersionInfo() -> Info? {
        guard let version = kAppVersion else {
            return nil
        }

        return Info(title: "App version", detail: "\(version)")
    }

    @MainActor static func getAppBuildInfo() -> Info? {
        guard let build = kAppBuildVersion
        else {
            return nil
        }

        return Info(title: "Build version", detail: "Build: \(build)")
    }

    @MainActor static func getBundleName() -> Info? {
        guard let bundleName = kAppName else {
            return nil
        }

        return Info(title: "Bundle name", detail: "\(bundleName)")
    }

    @MainActor static func getBundleId() -> Info? {
        guard let bundleID = kAppBundleId else {
            return nil
        }

        return Info(title: "Bundle id", detail: "\(bundleID)")
    }

    @MainActor static func getScreenResolution() -> Info {
        // This is diagnostic metadata: use the active scene when available and
        // make the cold-start fallback explicit.
        let screen = PTSceneContext.activeWindow()?.screen ?? UIScreen.main
        let bounds = screen.bounds
        let scale = screen.scale

        let screenWidth = bounds.size.width * scale
        let screenHeight = bounds.size.height * scale

        return .init(title: "Screen resolution", detail: "\(screenWidth) x \(screenHeight) points")
    }

    static func getDeviceModelInfo() -> Info {
        let deviceModel = PTDevice.current.specification?.marketingName ?? PTDevice.current.identifier
        return Info(title: "Device model", detail: deviceModel)
    }

    @MainActor static func getIOSVersionInfo() -> Info {
        let iOSVersion = UIDevice.current.systemVersion
        return Info(title: "ios version", detail: iOSVersion)
    }

    @MainActor static func getMeasureAppStartUpTime() -> Info? {
        guard let launchStartTime = PTLaunchTimeTracker.launchStartTime else { return nil }

        return Info(title: "Inicialization time",detail: String(format: "%.4lf%", launchStartTime) + " (s)")
    }

    @MainActor static func getReachability() -> Info {        
        return Info(title: "reachability status",detail: LocalConsole.shared.networkStatus)
    }
}
