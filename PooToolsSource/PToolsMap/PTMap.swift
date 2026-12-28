// English: Main-actor MapKit adapter for search, geocoding, routes, snapshots, and Apple Maps.
// Español: Adaptador MapKit en MainActor para búsqueda, geocodificación, rutas, snapshots y Apple Maps.
// 中文：基于 MainActor 的 MapKit 适配器，支持搜索、地理编码、路线、快照和 Apple 地图跳转。

import Foundation
import Contacts
import MapKit
#if canImport(UIKit)
import UIKit
#endif
#if SWIFT_PACKAGE
import PToolsMapCore
#endif

#if canImport(UIKit)
private final class PTMapSnapshotGate: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<UIImage, Error>?
    private var didFinish = false

    func install(_ continuation: CheckedContinuation<UIImage, Error>) {
        let shouldCancel = lock.withLock {
            if didFinish { return true }
            self.continuation = continuation
            return false
        }
        if shouldCancel { continuation.resume(throwing: CancellationError()) }
    }

    func finish(_ result: Result<UIImage, Error>) {
        let continuation = lock.withLock { () -> CheckedContinuation<UIImage, Error>? in
            guard !didFinish else { return nil }
            didFinish = true
            let value = self.continuation
            self.continuation = nil
            return value
        }
        continuation?.resume(with: result)
    }
}

@MainActor
private final class PTMapSnapshotController {
    private let snapshotter: MKMapSnapshotter
    private let gate: PTMapSnapshotGate

    init(options: MKMapSnapshotter.Options, gate: PTMapSnapshotGate) {
        self.snapshotter = MKMapSnapshotter(options: options)
        self.gate = gate
    }

    func start() {
        let gate = gate
        snapshotter.start { snapshot, error in
            if let error { gate.finish(.failure(error)) }
            else if let snapshot { gate.finish(.success(snapshot.image)) }
            else { gate.finish(.failure(PTMapError.unavailable)) }
        }
    }

    func cancel() {
        snapshotter.cancel()
        gate.finish(.failure(CancellationError()))
    }
}

#endif

@MainActor
private final class PTMapSearchCancellationController {
    private let search: MKLocalSearch

    init(search: MKLocalSearch) {
        self.search = search
    }

    func cancel() {
        search.cancel()
    }
}

@MainActor
private final class PTMapDirectionsCancellationController {
    private let directions: MKDirections

    init(directions: MKDirections) {
        self.directions = directions
    }

    func cancel() {
        directions.cancel()
    }
}

@MainActor
public final class PTMapService {
    private let geocoder = CLGeocoder()
    private var requestGeneration: UInt64 = 0
    private var activeSearch: MKLocalSearch?
    private var activeDirections: MKDirections?
#if canImport(UIKit)
    private var activeSnapshotController: PTMapSnapshotController?
#endif
    public init() {}

    public func geocode(address: String) async throws -> [PTMapPlace] {
        guard !address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw PTMapError.failed("Empty address")
        }
        let generation = beginMapRequest()
        let placemarks = try await withTaskCancellationHandler(operation: {
            try await geocoder.geocodeAddressString(address)
        }, onCancel: {
            Task { @MainActor [weak self] in self?.geocoder.cancelGeocode() }
        }, isolation: MainActor.shared)
        guard generation == requestGeneration else { throw CancellationError() }
        return placemarks.compactMap { (placemark: CLPlacemark) -> PTMapPlace? in
            guard let location = placemark.location else { return nil }
            return PTMapPlace(name: placemark.name ?? address,
                              address: placemark.postalAddress?.street,
                              coordinate: PTMapCoordinate(latitude: location.coordinate.latitude,
                                                          longitude: location.coordinate.longitude))
        }
    }

    public func reverseGeocode(coordinate: PTMapCoordinate) async throws -> [PTMapPlace] {
        guard coordinate.isValid else { throw PTMapError.failed("Invalid coordinate") }
        let generation = beginMapRequest()
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let placemarks = try await withTaskCancellationHandler(operation: {
            try await geocoder.reverseGeocodeLocation(location)
        }, onCancel: {
            Task { @MainActor [weak self] in self?.geocoder.cancelGeocode() }
        }, isolation: MainActor.shared)
        guard generation == requestGeneration else { throw CancellationError() }
        return placemarks.map { placemark in
            PTMapPlace(name: placemark.name ?? placemark.locality ?? "",
                       address: placemark.postalAddress?.street,
                       coordinate: coordinate)
        }
    }

    public func search(query: String, region: PTMapRegion? = nil) async throws -> [PTMapPlace] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        if let region {
            guard region.isValid else { throw PTMapError.failed("Invalid map region") }
            request.region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: region.center.latitude,
                                                                                longitude: region.center.longitude),
                                                 span: MKCoordinateSpan(latitudeDelta: region.latitudeDelta,
                                                                        longitudeDelta: region.longitudeDelta))
        }
        let generation = beginMapRequest()
        let search = MKLocalSearch(request: request)
        let searchCancellation = PTMapSearchCancellationController(search: search)
        activeSearch = search
        let response = try await withTaskCancellationHandler(operation: {
            try await search.start()
        }, onCancel: {
            Task { @MainActor in searchCancellation.cancel() }
        }, isolation: MainActor.shared)
        guard generation == requestGeneration else { throw CancellationError() }
        if activeSearch === search { activeSearch = nil }
        return response.mapItems.compactMap { (item: MKMapItem) -> PTMapPlace? in
            guard let coordinate = item.placemark.location?.coordinate else { return nil }
            return PTMapPlace(name: item.name ?? query,
                              address: item.placemark.postalAddress?.street,
                              coordinate: PTMapCoordinate(latitude: coordinate.latitude, longitude: coordinate.longitude))
        }
    }

    public func searchResult(query: String, region: PTMapRegion? = nil) async throws -> PTMapSearchResult {
        PTMapSearchResult(query: query, places: try await search(query: query, region: region))
    }

    public func route(from start: PTMapCoordinate,
                      to end: PTMapCoordinate,
                      transport: PTMapTransport) async throws -> PTMapRoute {
        try await route(from: start, to: end, transport: Self.directionsTransport(for: transport))
    }

    public func route(from start: PTMapCoordinate, to end: PTMapCoordinate, transport: MKDirectionsTransportType = .automobile) async throws -> PTMapRoute {
        guard start.isValid, end.isValid else { throw PTMapError.failed("Invalid coordinate") }
        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: start.latitude, longitude: start.longitude)))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: end.latitude, longitude: end.longitude)))
        request.transportType = transport
        let generation = beginMapRequest()
        let directions = MKDirections(request: request)
        let directionsCancellation = PTMapDirectionsCancellationController(directions: directions)
        activeDirections = directions
        let response = try await withTaskCancellationHandler(operation: {
            try await directions.calculate()
        }, onCancel: {
            Task { @MainActor in directionsCancellation.cancel() }
        }, isolation: MainActor.shared)
        guard generation == requestGeneration else { throw CancellationError() }
        if activeDirections === directions { activeDirections = nil }
        guard let route = response.routes.first else { throw PTMapError.notFound }
        let points = route.polyline.points()
        let coordinates = (0..<route.polyline.pointCount).map { index -> PTMapCoordinate in
            let coordinate = points[index].coordinate
            return PTMapCoordinate(latitude: coordinate.latitude, longitude: coordinate.longitude)
        }
        return PTMapRoute(distance: route.distance,
                          expectedTravelTime: route.expectedTravelTime,
                          coordinates: coordinates)
    }

    public func routeDetails(from start: PTMapCoordinate,
                             to end: PTMapCoordinate,
                             transport: MKDirectionsTransportType = .automobile) async throws -> PTMapRouteDetails {
        guard start.isValid, end.isValid else { throw PTMapError.failed("Invalid coordinate") }
        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: start.latitude,
                                                                                              longitude: start.longitude)))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: end.latitude,
                                                                                                   longitude: end.longitude)))
        request.transportType = transport
        request.requestsAlternateRoutes = true
        let generation = beginMapRequest()
        let directions = MKDirections(request: request)
        let directionsCancellation = PTMapDirectionsCancellationController(directions: directions)
        activeDirections = directions
        let response = try await withTaskCancellationHandler(operation: {
            try await directions.calculate()
        }, onCancel: {
            Task { @MainActor in directionsCancellation.cancel() }
        }, isolation: MainActor.shared)
        guard generation == requestGeneration else { throw CancellationError() }
        if activeDirections === directions { activeDirections = nil }
        guard let route = response.routes.first else { throw PTMapError.notFound }
        let coordinates = route.polyline.points()
        let routeCoordinates = (0..<route.polyline.pointCount).map { coordinates[$0].coordinate }
            .map { PTMapCoordinate(latitude: $0.latitude, longitude: $0.longitude) }
        let routeDistance = route.distance.isFinite ? max(0, route.distance) : 0
        let routeTravelTime = route.expectedTravelTime.isFinite ? max(0, route.expectedTravelTime) : 0
        let steps = route.steps.map { step in
            let points = step.polyline.points()
            let stepCoordinates = (0..<step.polyline.pointCount).map { points[$0].coordinate }
                .map { PTMapCoordinate(latitude: $0.latitude, longitude: $0.longitude) }
            let stepDistance = step.distance.isFinite ? max(0, step.distance) : 0
            return PTMapRouteStep(instruction: step.instructions,
                                  distance: stepDistance,
                                  expectedTravelTime: routeDistance > 0
                                    ? routeTravelTime * stepDistance / routeDistance
                                    : 0,
                                  coordinates: stepCoordinates)
        }
        let value = PTMapRoute(distance: route.distance,
                               expectedTravelTime: route.expectedTravelTime,
                               coordinates: routeCoordinates)
        let alternatives = response.routes.dropFirst().map { alternate in
            let points = alternate.polyline.points()
            let alternateCoordinates = (0..<alternate.polyline.pointCount).map { points[$0].coordinate }
                .map { PTMapCoordinate(latitude: $0.latitude, longitude: $0.longitude) }
            return PTMapRoute(distance: alternate.distance,
                              expectedTravelTime: alternate.expectedTravelTime,
                              coordinates: alternateCoordinates)
        }
        return PTMapRouteDetails(route: value,
                                 eta: PTMapETA(distance: route.distance,
                                               expectedTravelTime: route.expectedTravelTime),
                                 steps: steps,
                                 alternatives: alternatives)
    }

    public func routeDetails(from start: PTMapCoordinate,
                             to end: PTMapCoordinate,
                             transport: PTMapTransport) async throws -> PTMapRouteDetails {
        try await routeDetails(from: start,
                               to: end,
                               transport: Self.directionsTransport(for: transport))
    }

    #if canImport(UIKit)
    public func snapshot(region: PTMapRegion, size: CGSize) async throws -> UIImage {
        let displayScale = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first(where: { $0.activationState == .foregroundActive })?.screen.scale
            ?? UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .first?.screen.scale
            ?? 1
        let scale = displayScale.isFinite ? min(max(displayScale, 1), 3) : 1
        let pixelWidth = size.width * scale
        let pixelHeight = size.height * scale
        let pixelCount = pixelWidth * pixelHeight
        let estimatedBytes = pixelCount * 4
        guard region.isValid, size.width.isFinite, size.height.isFinite,
              size.width > 0, size.height > 0,
              pixelWidth.isFinite, pixelHeight.isFinite, pixelCount.isFinite,
              estimatedBytes.isFinite,
              pixelWidth <= 8192, pixelHeight <= 8192,
              pixelCount <= 16_777_216,
              estimatedBytes <= 64 * 1024 * 1024 else {
            throw PTMapError.failed("Invalid map snapshot request")
        }
        let options = MKMapSnapshotter.Options()
        options.region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: region.center.latitude,
                                                                            longitude: region.center.longitude),
                                             span: MKCoordinateSpan(latitudeDelta: region.latitudeDelta,
                                                                    longitudeDelta: region.longitudeDelta))
        options.size = size
        options.scale = scale
        let gate = PTMapSnapshotGate()
        let snapshotController = PTMapSnapshotController(options: options, gate: gate)
        let generation = beginMapRequest()
        activeSnapshotController = snapshotController
        return try await withTaskCancellationHandler(operation: {
            try Task.checkCancellation()
            guard generation == requestGeneration else { throw CancellationError() }
            return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<UIImage, Error>) in
                guard !Task.isCancelled, generation == requestGeneration else {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                gate.install(continuation)
                snapshotController.start()
            }
        }, onCancel: {
            Task { @MainActor [weak self] in
                snapshotController.cancel()
                if self?.activeSnapshotController === snapshotController {
                    self?.activeSnapshotController = nil
                }
            }
        }, isolation: MainActor.shared)
    }
    #endif

    private func beginMapRequest() -> UInt64 {
        requestGeneration &+= 1
        geocoder.cancelGeocode()
        activeSearch?.cancel()
        activeSearch = nil
        activeDirections?.cancel()
        activeDirections = nil
#if canImport(UIKit)
        activeSnapshotController?.cancel()
        activeSnapshotController = nil
#endif
        return requestGeneration
    }

    public func openInAppleMaps(_ place: PTMapPlace) {
        guard place.coordinate.isValid else { return }
        let item = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: place.coordinate.latitude,
                                                                                       longitude: place.coordinate.longitude)))
        item.name = place.name
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
    }

    public func externalMapURL(provider: PTMapExternalProvider,
                                destination: PTMapCoordinate,
                                label: String? = nil) -> URL? {
        guard destination.isValid else { return nil }
        let latitude = destination.latitude
        let longitude = destination.longitude
        switch provider {
        case .apple:
            var components = URLComponents(string: "http://maps.apple.com/")
            components?.queryItems = [URLQueryItem(name: "ll", value: "\(latitude),\(longitude)"),
                                      URLQueryItem(name: "q", value: label)]
            return components?.url
        case .google:
            var components = URLComponents(string: "comgooglemaps://")
            components?.queryItems = [URLQueryItem(name: "center", value: "\(latitude),\(longitude)"),
                                      URLQueryItem(name: "q", value: label)]
            return components?.url
        case .googleUniversalLink:
            var components = URLComponents(string: "https://www.google.com/maps/dir/")
            components?.queryItems = [URLQueryItem(name: "api", value: "1"),
                                      URLQueryItem(name: "destination", value: "\(latitude),\(longitude)"),
                                      URLQueryItem(name: "destination_place_id", value: label)]
            return components?.url
        }
    }

    private static func directionsTransport(for transport: PTMapTransport) -> MKDirectionsTransportType {
        switch transport {
        case .automobile: return .automobile
        case .walking: return .walking
        case .transit: return .transit
        case .cycling: return .walking
        }
    }
}

#if canImport(UIKit)
// English: A small UIKit adapter renders typed annotations and routes without owning location permission.
// Español: Un adaptador UIKit pequeño dibuja anotaciones y rutas tipadas sin poseer permisos de ubicación.
// 中文：轻量 UIKit 适配器负责绘制类型化标注和路线，不接管定位权限。
@MainActor
public final class PTMapViewAdapter: NSObject {
    public let mapView: MKMapView

    public init(mapView: MKMapView = MKMapView(frame: .zero)) {
        self.mapView = mapView
        super.init()
    }

    public func render(annotations: [PTMapAnnotation], route: PTMapRoute? = nil) {
        mapView.removeAnnotations(mapView.annotations)
        let values = annotations.filter { $0.coordinate.isValid }.map { annotation -> MKPointAnnotation in
            let value = MKPointAnnotation()
            value.coordinate = CLLocationCoordinate2D(latitude: annotation.coordinate.latitude,
                                                      longitude: annotation.coordinate.longitude)
            value.title = annotation.title
            value.subtitle = annotation.subtitle
            return value
        }
        mapView.addAnnotations(values)
        mapView.removeOverlays(mapView.overlays)
        guard let route, !route.coordinates.isEmpty, route.coordinates.allSatisfy(\.isValid) else { return }
        var coordinates = route.coordinates.map { CLLocationCoordinate2D(latitude: $0.latitude,
                                                                          longitude: $0.longitude) }
        let overlay = MKPolyline(coordinates: &coordinates, count: coordinates.count)
        mapView.addOverlay(overlay)
    }
}
#endif
