//
//  PTChatMapCell.swift
//  LiXinCEO
//
//  Created by 邓杰豪 on 2024/4/1.
//

import UIKit
#if SWIFT_PACKAGE
import ptools
#endif
import MapKit
import SnapKit

@MainActor
public class PTChatMapCell: PTChatBaseCell {
    public static let ID = "PTChatMapCell"
    private static let snapshotCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 48
        cache.totalCostLimit = 16 * 1024 * 1024
        return cache
    }()
    internal static func clearSnapshotCache() { snapshotCache.removeAllObjects() }

    private var mapGeneration = 0
    private static let broker = PTChatResourceBroker<UIImage>(maximumActive: 2, budget: PTChatResourceBudget.shared)
    private var resourceToken: UUID?

    public var cellModel:PTChatListModel! {
        didSet {
            guard let cellModel else { return }
            updateCellModel(cellModel: cellModel)
        }
    }
        
    private lazy var appleMap:UIImageView = {
        let view = UIImageView()
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        return view
    }()
        
    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupSubviews()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupSubviews()
    }

    deinit {
        let token = resourceToken
        Task { @MainActor in PTChatMapCell.broker.cancel(token) }
    }

    public override func prepareForReuse() {
        super.prepareForReuse()
        mapGeneration += 1
        Self.broker.cancel(resourceToken)
        resourceToken = nil
        appleMap.image = PTAppBaseConfig.share.defaultEmptyImage
        cellModel = nil
    }

    // 提前设置视图和约束
    private func setupSubviews() {
        dataContent.addSubview(appleMap)
        appleMap.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }

    // 更新 cellModel 时的逻辑
    private func updateCellModel(cellModel: PTChatListModel) {
        mapGeneration += 1
        Self.broker.cancel(resourceToken)
        resourceToken = nil
        appleMap.image = PTAppBaseConfig.share.defaultEmptyImage
        setBaseSubviews(cellModel: cellModel)
        updateConstraintsForCellModel(cellModel)
        resetSubviewsFrame(cellModel: cellModel)
        configureMapContent(cellModel: cellModel, generation: mapGeneration)
    }

    @nonobjc public override func didChangeMessageLayout(_ context: PTChatLayoutContext) {
        if let model = outputModel { updateConstraintsForCellModel(model) }
    }

    private func updateConstraintsForCellModel(_ cellModel: PTChatListModel) {
        let size = chatConfiguration.contentSize(for: cellModel, containerWidth: Self.adaptiveContainerWidth(for: contentView))
        dataContent.viewCorner(radius: self.chatConfiguration.mapMessageImageCorner)
        dataContent.snp.remakeConstraints { make in
            if self.isMessageOnRight(cellModel) {
                make.right.equalTo(self.userIcon.snp.left).offset(-PTChatBaseCell.dataContentUserIconInset)
            } else {
                make.left.equalTo(self.userIcon.snp.right).offset(PTChatBaseCell.dataContentUserIconInset)
            }
            make.top.equalTo(self.senderNameLabel.snp.bottom)
            make.size.equalTo(size)
        }
    }
    
    private func configureMapContent(cellModel: PTChatListModel, generation: Int) {
        let location: CLLocationCoordinate2D?
        switch cellModel.msgContent {
        case let dictionary as NSDictionary:
            location = coordinate(from: dictionary)
        case let string as String:
            if let coordinates = string.asCoordinates {
                location = coordinates
            } else if let dictionary = string.jsonStringToDic() {
                location = coordinate(from: dictionary)
            } else {
                location = nil
            }
        default:
            location = nil
        }
        guard let location, CLLocationCoordinate2DIsValid(location) else {
            updateResourceState(.failed)
            appleMap.accessibilityLabel = "Map unavailable"
            return
        }
        setBaseMapView(location2D: location, generation: generation)
    }

    private func coordinate(from dictionary: NSDictionary) -> CLLocationCoordinate2D? {
        func value(for key: String) -> Double? {
            if let number = dictionary[key] as? NSNumber {
                return number.doubleValue
            }
            if let string = dictionary[key] as? String {
                return Double(string)
            }
            return nil
        }

        guard let latitude = value(for: "lat"),
              let longitude = value(for: "lng"),
              latitude.isFinite, longitude.isFinite,
              (-90...90).contains(latitude),
              (-180...180).contains(longitude) else {
            return nil
        }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    private func setBaseMapView(location2D:CLLocationCoordinate2D, generation: Int) {
        let pinImage = self.chatConfiguration.mapCellPinImage
        let pinOffset = CGPoint(x: pinImage.size.width / 2, y: pinImage.size.height)
        
        let snapshotOptions = MKMapSnapshotter.Options()
        let configuredSpan = chatConfiguration.span
        let span = configuredSpan.latitudeDelta.isFinite && configuredSpan.longitudeDelta.isFinite
            && configuredSpan.latitudeDelta > 0 && configuredSpan.longitudeDelta > 0
            ? configuredSpan : MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
        snapshotOptions.region = MKCoordinateRegion(center: location2D, span: span)
        snapshotOptions.showsBuildings = self.chatConfiguration.showBuilding
        snapshotOptions.pointOfInterestFilter = self.chatConfiguration.showsPointsOfInterest ? .includingAll : .excludingAll
        snapshotOptions.size = chatConfiguration.contentSize(for: outputModel, containerWidth: Self.adaptiveContainerWidth(for: contentView))
        snapshotOptions.traitCollection = traitCollection
        let key = "\(location2D.latitude)|\(location2D.longitude)|\(span.latitudeDelta)|\(span.longitudeDelta)|\(snapshotOptions.size)|\(chatConfiguration.showBuilding)|\(chatConfiguration.showsPointsOfInterest)|\(traitCollection.userInterfaceStyle.rawValue)|\(traitCollection.displayScale)|\(ObjectIdentifier(pinImage))" as NSString
        if let cached = Self.snapshotCache.object(forKey: key) {
            appleMap.image = cached
            updateResourceState(.ready)
            appleMap.accessibilityLabel = "Map"
            return
        }
        updateResourceState(.loading)
        appleMap.accessibilityLabel = "Loading map"
        resourceToken = Self.broker.request(key: key as String, start: { finish in
            let snapshotter = MKMapSnapshotter(options: snapshotOptions)
            let task = Task { @MainActor in
                guard let snapshot = try? await snapshotter.start(), !Task.isCancelled else {
                    finish(nil)
                    return
                }
                let point = snapshot.point(for: location2D)
                let image = UIGraphicsImageRenderer(size: snapshotOptions.size).image { _ in
                    snapshot.image.draw(at: .zero)
                    pinImage.draw(at: CGPoint(x: point.x - pinOffset.x, y: point.y - pinOffset.y))
                }
                let cost = image.cgImage.map { $0.bytesPerRow * $0.height } ?? 1
                PTChatMapCell.snapshotCache.setObject(image, forKey: key, cost: cost)
                finish(image)
            }
            return { task.cancel(); snapshotter.cancel() }
        }, completion: { [weak self] image in
            guard let self, self.mapGeneration == generation else { return }
            self.resourceToken = nil
            self.appleMap.image = image ?? PTAppBaseConfig.share.defaultEmptyImage
            self.updateResourceState(image == nil ? .failed : .ready)
            self.appleMap.accessibilityLabel = image == nil ? "Map unavailable" : "Map"
        })
    }

    @discardableResult public override func retryResourceLoad() -> Bool {
        guard resourceState == .failed || resourceState == .cancelled, let model = outputModel else { return false }
        mapGeneration += 1
        Self.broker.cancel(resourceToken)
        resourceToken = nil
        configureMapContent(cellModel: model, generation: mapGeneration)
        return true
    }

    public override func didEndMessageDisplay() {
        guard resourceState == .loading else { return }
        mapGeneration += 1
        Self.broker.cancel(resourceToken)
        resourceToken = nil
        updateResourceState(.cancelled)
    }

    public override func willDisplayMessage() {
        if resourceState == .cancelled, let model = outputModel {
            configureMapContent(cellModel: model, generation: mapGeneration)
        }
    }
}
