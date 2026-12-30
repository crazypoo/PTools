//
//  CLLocationManager+PTDebugEx.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 2024/5/31.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import CoreLocation
#if SWIFT_PACKAGE
import ptools
#endif
import Foundation

extension CLLocationManager {
    @MainActor static func swizzleMethods() {
        DispatchQueue.once(token: "pootools.cllocationmanager.debug.swizzleMethods") {
            Swizzle(CLLocationManager.self, owner: "debug.mock-location") {
                #selector(CLLocationManager.startUpdatingLocation) <-> #selector(swizzledStartLocation)
                #selector(CLLocationManager.requestLocation) <-> #selector(swizzedRequestLocation)
                #selector(CLLocationManager.stopUpdatingLocation) <-> #selector(swizzledStopLocation)
            }
        }
    }

    @MainActor @objc func swizzledStartLocation() {
        guard PTDebugLocationKit.shared.isEnabled,
              let simulatedLocation = PTDebugLocationKit.shared.simulatedLocation else {
            // After method exchange this selector resolves to the original
            // implementation, preserving CLLocationManager when the Debug
            // provider is disabled or has no valid coordinate.
            swizzledStartLocation()
            return
        }
        PTDebugLocationManagerSession.shared.start(self, location: simulatedLocation)
    }

    @MainActor @objc func swizzedRequestLocation() {
        if PTDebugLocationKit.shared.isEnabled,
           let simulatedLocation = PTDebugLocationKit.shared.simulatedLocation {
            delegate?.locationManager?(self, didUpdateLocations: [simulatedLocation])
        } else {
            swizzedRequestLocation()
        }
    }

    @MainActor @objc func swizzledStopLocation() {
        if PTDebugLocationManagerSession.shared.stop(self) {
            return
        }
        swizzledStopLocation()
    }
}

/// Owns only the app-local synthetic update timers.  It never changes system
/// authorization or emits a location outside the opted-in Debug host.
@MainActor
private final class PTDebugLocationManagerSession {
    private final class TimerToken {
        weak var manager: CLLocationManager?
        let identifier: ObjectIdentifier

        init(manager: CLLocationManager, identifier: ObjectIdentifier) {
            self.manager = manager
            self.identifier = identifier
        }
    }

    static let shared = PTDebugLocationManagerSession()
    private var timers: [ObjectIdentifier: Timer] = [:]
    private var tokens: [ObjectIdentifier: TimerToken] = [:]

    func start(_ manager: CLLocationManager, location: CLLocation) {
        stop(manager)
        let identifier = ObjectIdentifier(manager)
        delegate(manager, location: location)
        let token = TimerToken(manager: manager, identifier: identifier)
        let timer = Timer(timeInterval: 1,
                          target: self,
                          selector: #selector(handleTimer(_:)),
                          userInfo: token,
                          repeats: true)
        tokens[identifier] = token
        RunLoop.main.add(timer, forMode: .common)
        timers[identifier] = timer
    }

    @discardableResult
    func stop(_ manager: CLLocationManager) -> Bool {
        let identifier = ObjectIdentifier(manager)
        guard let timer = timers.removeValue(forKey: identifier) else { return false }
        tokens.removeValue(forKey: identifier)
        timer.invalidate()
        return true
    }

    private func delegate(_ manager: CLLocationManager, location: CLLocation) {
        manager.delegate?.locationManager?(manager, didUpdateLocations: [location])
    }

    @objc private func handleTimer(_ timer: Timer) {
        guard let token = timer.userInfo as? TimerToken,
              let manager = token.manager,
              PTDebugLocationKit.shared.isEnabled,
              let current = PTDebugLocationKit.shared.simulatedLocation else {
            removeExpired(timer)
            return
        }
        deliver(manager, location: current)
    }

    private func deliver(_ manager: CLLocationManager, location: CLLocation) {
        manager.delegate?.locationManager?(manager, didUpdateLocations: [location])
    }

    private func removeExpired(_ timer: Timer) {
        guard let token = timer.userInfo as? TimerToken else {
            timer.invalidate()
            return
        }
        timers.removeValue(forKey: token.identifier)
        tokens.removeValue(forKey: token.identifier)
        timer.invalidate()
    }
}
