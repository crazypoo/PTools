//
//  PTEyeTrackingSessionManager.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 21/4/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import ARKit

// English: Import the umbrella Core target explicitly for standalone SwiftPM builds.
// Español: Importa explícitamente el target Core para las compilaciones SwiftPM independientes.
// 中文：独立 SwiftPM 编译时，显式导入 Core 聚合 target。
#if SWIFT_PACKAGE
import ptools
#endif

//MARK: PTEyeTrackingSessionManagerDelegate
protocol PTEyeTrackingSessionManagerDelegate {
    func update(withFaceAnchor: ARFaceAnchor)
}


//MARK: PTEyeTrackingSessionManager
internal class PTEyeTrackingSessionManager: NSObject {
    
    private struct Constants {
        static let ERR_MESSAGE_NOT_SUPPORTED : String = "该手机不支持该操作"
    }
    
    private var session: ARSession = ARSession()
    internal var delegate: PTEyeTrackingSessionManagerDelegate?
    private(set) var generation: UInt64 = 0
    private var acceptsCallbacks = false
    
    internal func run() {
        generation &+= 1
        session.delegate = self
        guard ARFaceTrackingConfiguration.isSupported else {
            PTNSLogConsole(Constants.ERR_MESSAGE_NOT_SUPPORTED, levelType: .error,loggerType: .debug)
            return
        }
        
        let configuration = ARFaceTrackingConfiguration()
        configuration.isLightEstimationEnabled = false
        configuration.worldAlignment = .camera
        
        acceptsCallbacks = true
        session.run(configuration, options: [.resetTracking, .removeExistingAnchors])
    }
    
    internal func pause() {
        generation &+= 1
        acceptsCallbacks = false
        session.pause()
    }

    internal var isRunning: Bool { session.currentFrame != nil }
}


//MARK: ARSessionDelegate
extension PTEyeTrackingSessionManager: ARSessionDelegate {

    internal func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) {
        guard acceptsCallbacks else { return }
        guard let faceAnchor = anchors.first as? ARFaceAnchor else { return }
        delegate?.update(withFaceAnchor: faceAnchor)
    }
    
    internal func session(_ session: ARSession, didFailWithError error: Error) {
        PTNSLogConsole(error.localizedDescription, levelType: .error,loggerType: .debug)
    }
}
