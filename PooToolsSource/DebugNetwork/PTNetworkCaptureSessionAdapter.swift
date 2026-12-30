// English: Session-scoped network capture adapter; it never changes URLProtocol's global registry.
// Español: Adaptador de captura limitado a una sesión; nunca cambia el registro global de URLProtocol.
// 中文：按 Session 注入网络抓包协议，不修改 URLProtocol 的全局注册表。

import Foundation

public enum PTNetworkCaptureSessionAdapter {
    /// Background sessions and launch-event sessions are outside the supported
    /// URLProtocol observation boundary.  Returning the copied configuration
    /// unchanged leaves those host flows on Foundation's native path.
    public static func supports(_ configuration: URLSessionConfiguration) -> Bool {
        configuration.identifier == nil &&
            !configuration.isDiscretionary &&
            !configuration.sessionSendsLaunchEvents
    }

    /// Returns a copied configuration with the Debug protocol injected only for
    /// this session. The host must opt in after the network Debug capability is
    /// acquired; unrelated URLSession instances remain untouched.
    public static func configuration(from base: URLSessionConfiguration = .default) -> URLSessionConfiguration {
        let configuration = (base.copy() as? URLSessionConfiguration) ?? base
        guard supports(configuration), PTCustomHTTPProtocol.isCaptureEnabled else { return configuration }
        var protocolClasses = configuration.protocolClasses ?? []
        if !protocolClasses.contains(where: { $0 == PTCustomHTTPProtocol.self }) {
            protocolClasses.insert(PTCustomHTTPProtocol.self, at: .zero)
            configuration.protocolClasses = protocolClasses
        }
        return configuration
    }

    public static var isEnabled: Bool {
        PTCustomHTTPProtocol.isCaptureEnabled
    }
}
