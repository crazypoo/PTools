//
//  PTGetGPSData.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 28/2/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import UIKit

// English: Import the umbrella Core target explicitly for standalone SwiftPM builds.
// Español: Importa explícitamente el target Core para las compilaciones SwiftPM independientes.
// 中文：独立 SwiftPM 编译时，显式导入 Core 聚合 target。
#if SWIFT_PACKAGE
import ptools
#endif
import CoreLocation
#if SWIFT_PACKAGE
import PToolsStorage
import PToolsStorageCore
#endif

@MainActor
@objcMembers
public class PTGetGPSData: NSObject {
    public static let share = PTGetGPSData()
    open var errorBlock:PTActionTask?
    open var selectCurrentBlock:PTActionTask?
    open var selectNewBlock:PTActionTask?
    open var showChangeAlert:Bool = false
    
    var locationManager = CLLocationManager()
    var lat:Double = 0
    var lon:Double = 0
    var isShow:NSInteger = 0
    public private(set) var currentSnapshot: PTLocationSnapshot?
    private var isInvalidated = false
    private var sessionGeneration: UInt64 = 0
    private var geocoder: CLGeocoder?
    private var pendingLocationCandidate: PTLocationSnapshot?
    private var pendingLocationGeneration: UInt64?
    private var canonicalStorageLoaded = false
    private let storage = PTStorage(namespace: PTStorageNamespace(module: "PooTools", feature: "location"),
                                     backend: PTUserDefaultsStorage())
    private let storageKey = PTStorageKey<PTLocationSnapshot>("current")
    
    public override init() {
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBest
        locationManager.distanceFilter = 1000
        currentSnapshot = Self.legacySnapshot()
        lat = currentSnapshot?.latitude ?? 0
        lon = currentSnapshot?.longitude ?? 0
        loadCanonicalSnapshot()
    }

    private func loadCanonicalSnapshot() {
        Task { [weak self, storage, storageKey] in
            let stored = try? await storage.value(for: storageKey)
            await MainActor.run {
                guard let self, !self.isInvalidated else { return }
                self.canonicalStorageLoaded = true
                if let stored {
                    self.currentSnapshot = stored
                    self.lat = stored.latitude
                    self.lon = stored.longitude
                } else if let snapshot = self.currentSnapshot {
                    // One-way migration: after this write, the legacy keys are no
                    // longer used as the source of truth.
                    self.persistCanonical(snapshot)
                }
            }
        }
    }

    // English: Start one location session and keep its delegate on MainActor.
    // Español: Inicia una sesión de ubicación y mantiene su delegado en MainActor.
    // 中文：启动一次定位会话，并让代理始终受 MainActor 管理。
    public func start() {
        guard !isInvalidated else { return }
        sessionGeneration &+= 1
        geocoder?.cancel()
        geocoder = nil
        locationManager.delegate = self
        switch locationManager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            locationManager.startUpdatingLocation()
        case .notDetermined:
            locationManager.requestWhenInUseAuthorization()
        default:
            errorBlock?()
        }
    }

    public func stop() {
        sessionGeneration &+= 1
        locationManager.stopUpdatingLocation()
        geocoder?.cancel()
        geocoder = nil
        pendingLocationCandidate = nil
        pendingLocationGeneration = nil
        isShow = 0
        locationManager.delegate = nil
    }

    public func invalidate() {
        guard !isInvalidated else { return }
        isInvalidated = true
        stop()
        errorBlock = nil
        selectCurrentBlock = nil
        selectNewBlock = nil
    }
    
    public func getUserLocation(block: ((_ lat:String,_ lon:String,_ cityName:String) -> Void)?) {
        let snapshot = currentSnapshot ?? Self.legacySnapshot()
        let latitude = snapshot?.latitude ?? 0
        let longitude = snapshot?.longitude ?? 0
        let city = snapshot?.city ?? "Unnkow city"
        block?(String(latitude), String(longitude), city)

        if let snapshot, !canonicalStorageLoaded { persistCanonical(snapshot) }
    }
    
    func setObjectFunction(city:String) {
        let snapshot = PTLocationSnapshot(latitude: lat, longitude: lon, city: city)
        commit(snapshot)
    }

    private func commit(_ snapshot: PTLocationSnapshot) {
        currentSnapshot = snapshot
        lat = snapshot.latitude
        lon = snapshot.longitude
        persistCanonical(snapshot)
    }

    private func persistCanonical(_ snapshot: PTLocationSnapshot) {
        Task { [storage, storageKey] in
            try? await storage.set(snapshot, for: storageKey)
        }
    }

    private static func legacySnapshot() -> PTLocationSnapshot? {
        guard let latitudeString = UserDefaults.standard.string(forKey: "lat"),
              let longitudeString = UserDefaults.standard.string(forKey: "lon"),
              let latitude = Double(latitudeString),
              let longitude = Double(longitudeString),
              latitude.isFinite, longitude.isFinite,
              (-90...90).contains(latitude), (-180...180).contains(longitude) else {
            return nil
        }
        let city = UserDefaults.standard.string(forKey: "locCity") ?? "Unnkow city"
        return PTLocationSnapshot(latitude: latitude, longitude: longitude, city: city)
    }
}

extension PTGetGPSData:@preconcurrency CLLocationManagerDelegate {
    @MainActor public func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        
        UIAlertController.base_alertVC(title:String.LocationAuthorizationFail,msg:  String.authorizationSet(type: PTPermission.Kind.location(access: .always)),okBtns: ["PT Setting".localized()],cancelBtn: "PT Button cancel".localized(),moreBtn: { _, _ in
            PTOpenSystemFunction.openSystemFunction(config:  PTOpenSystemConfig())
        })
        
        errorBlock?()
    }
    
    public func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let currentLocation = locations.last else { return }
        let coordinate = currentLocation.coordinate
        guard coordinate.latitude.isFinite, coordinate.longitude.isFinite,
              (-90...90).contains(coordinate.latitude), (-180...180).contains(coordinate.longitude) else {
            return
        }
        let generation = sessionGeneration
        locationManager.stopUpdatingLocation()
        
        let geoCoder = CLGeocoder()
        geocoder?.cancel()
        geocoder = geoCoder
        geoCoder.reverseGeocodeLocation(currentLocation) { placemarks, error in
            guard let placeMark = placemarks?.first, let placeLocation = placeMark.location else {
                return
            }
            Task { @MainActor in
                guard !self.isInvalidated, self.sessionGeneration == generation else { return }
                self.geocoder = nil
                var cityStr = "PT Location fail".localized()
                if let city = placeMark.locality, !city.isEmpty {
                    cityStr = city
                    let candidate = PTLocationSnapshot(latitude: currentLocation.coordinate.latitude,
                                                       longitude: currentLocation.coordinate.longitude,
                                                       city: cityStr)
                    let distance: CLLocationDistance
                    if let saved = self.currentSnapshot {
                        let savedLocation = CLLocation(latitude: saved.latitude, longitude: saved.longitude)
                        distance = savedLocation.distance(from: currentLocation)
                    } else {
                        distance = .greatestFiniteMagnitude
                    }
                    
                    if self.showChangeAlert {
                        let savedCity = self.currentSnapshot?.city ?? ""
                        if savedCity != cityStr {
                            self.showChangeCityAlert(candidate: candidate,
                                                     oldCity: savedCity,
                                                     generation: generation)
                        } else {
                            self.commit(candidate)
                            Task { @MainActor in
                                self.selectNewBlock?()
                            }
                        }
                    } else {
                        self.commit(candidate)
                        Task { @MainActor in
                            self.selectNewBlock?()
                        }
                    }
                    if distance > 1000, self.showChangeAlert, self.currentSnapshot?.city == cityStr {
                        self.selectNewBlock?()
                    }
                }
            }
        }
    }
    
    @MainActor public func locationManager(_ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus) {
        guard !isInvalidated else { return }
        if status == .authorizedAlways || status == .authorizedWhenInUse {
            locationManager.startUpdatingLocation()
        } else if status != .notDetermined {
            errorBlock?()
        }
    }
    
    private func showChangeCityAlert(candidate: PTLocationSnapshot, oldCity: String, generation: UInt64) {
        if isShow < 2 {
            isShow += 1
            pendingLocationCandidate = candidate
            pendingLocationGeneration = generation
            let cancelStr = "\("PT Location continue select".localized())\(oldCity)"
            let doneStr = "\("PT Location change to".localized())\(candidate.city)"
            
            UIAlertController.base_alertVC(title: "PT Alert Opps".localized(),msg: "PT Location change".localized(),okBtns: [doneStr],cancelBtn: cancelStr,cancelBtnColor: .black,doneBtnColors: [.black]) {
                guard self.sessionGeneration == generation,
                      self.pendingLocationGeneration == generation,
                      self.pendingLocationCandidate == candidate else { return }
                self.pendingLocationCandidate = nil
                self.pendingLocationGeneration = nil
                self.selectCurrentBlock?()
                self.isShow = 0
            } moreBtn: { _, _ in
                guard self.sessionGeneration == generation,
                      self.pendingLocationGeneration == generation,
                      self.pendingLocationCandidate == candidate else { return }
                self.pendingLocationCandidate = nil
                self.pendingLocationGeneration = nil
                self.commit(candidate)
                self.isShow = 0
                self.selectNewBlock?()
            }
        }
    }
}
