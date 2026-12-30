//
//  URLSessionConfiguration+PTSwizzle.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 2024/5/27.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import Foundation
#if SWIFT_PACKAGE
import ptools
#endif
extension URLSessionConfiguration {

    @MainActor @objc
    static func swizzleMethods() {
        // Compatibility entry point kept for older callers. V2 no longer
        // globally swizzles URLSessionConfiguration or registers URLProtocol.
        // Use PTNetworkCaptureSessionAdapter.configuration(from:) for an
        // explicit, session-scoped opt-in instead.
        PTDebugHookRegistryStore.shared.register(owner: "debug.network",
                                                  kind: "session adapter",
                                                  activation: "host opt-in",
                                                  hookID: "urlsessionconfiguration.swizzle")
    }
}
