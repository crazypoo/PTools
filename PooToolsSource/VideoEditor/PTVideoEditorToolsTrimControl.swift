//
//  PTVideoEditorToolsTrimControl.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 11/12/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import UIKit
#if SWIFT_PACKAGE
import ptools
#endif
import SnapKit
import AVFoundation

private struct PTSafeMediaBox<T>: @unchecked Sendable {
    let mediaItem: T
}

class PTVideoEditorToolsTrimControl: PTVideoEditorBaseFloatingViewController {

    var trimPosotionsHandler:(((Double, Double))->Void)?
    private var timelineTask: Task<Void, Never>?
    private var timelineGeneration: UInt64 = 0
    // MARK: Private Properties
    private lazy var trimmingControlView: PTVideoEditorToolsTrimmingControl = {
        let view = PTVideoEditorToolsTrimmingControl(trimPositions: self.trimPositions)
        return view
    }()
    let asset: AVAsset
    fileprivate let trimPositions: (Double, Double)

    init(trimPositions: (Double, Double), asset: AVAsset,typeModel:PTVideoEditorToolsModel) {
        self.trimPositions = trimPositions
        self.asset = asset
        super.init(viewControl: typeModel)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()

        view.addSubviews([trimmingControlView])
        trimmingControlView.snp.makeConstraints { make in
            make.height.equalTo(60)
            make.left.right.equalToSuperview().inset(28)
            make.centerY.equalToSuperview()
        }
        
        timelineGeneration &+= 1
        let generation = timelineGeneration
        timelineTask?.cancel()
        timelineTask = Task { @MainActor [weak self] in
            defer {
                if self?.timelineGeneration == generation {
                    self?.timelineTask = nil
                }
            }
            do {
                try await Task.sleep(for: .milliseconds(100))
                guard let self, !Task.isCancelled, self.timelineGeneration == generation else { return }
                self.view.layoutIfNeeded()

                let tracks = try await self.asset.loadTracks(withMediaType: .video)
                guard let validTrack = tracks.first else { return }
                let naturalSize = try await validTrack.load(.naturalSize)
                let preferredTransform = try await validTrack.load(.preferredTransform)
                let assetSize = naturalSize.applying(preferredTransform)
                let ratio = abs(assetSize.width) / max(abs(assetSize.height), 1)
                guard ratio.isFinite, ratio > 0 else { return }

                let bounds = self.trimmingControlView.bounds
                let count = PTVideoTimelineRequestBudget.frameCount(for: bounds,
                                                                     aspectRatio: ratio)
                let scale = max(self.viewIfLoaded?.window?.windowScene?.screen.scale
                                ?? self.traitCollection.displayScale,
                                1)
                let maximumSize = PTVideoTimelineRequestBudget.maximumSize(for: bounds.size,
                                                                            scale: scale)
                let newAsset = PTSafeMediaBox(mediaItem: self.asset)
                let cgImages = try await PTVideoTimelineService.generateVideoTimeline(
                    for: newAsset.mediaItem,
                    numberOfFrames: count,
                    maximumSize: maximumSize
                )
                try Task.checkCancellation()
                guard self.timelineGeneration == generation else { return }
                self.updateVideoTimeline(with: cgImages, assetAspectRatio: ratio)
            } catch is CancellationError {
                return
            } catch {
                guard let self, self.timelineGeneration == generation else { return }
                PTAlertTipsViewController.tipsAlertShow(title: "PT Alert Opps".localized(),
                                                        subtitle: error.localizedDescription,
                                                        icon: .Error)
            }
        }

        doneButton.addActionHandlers { sender in
            self.trimPosotionsHandler?(self.trimmingControlView.trimPositions)
            self.returnFrontVC()
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        timelineGeneration &+= 1
        timelineTask?.cancel()
        timelineTask = nil
    }
}

fileprivate extension PTVideoEditorToolsTrimControl {
    
    func updateVideoTimeline(with images: [CGImage], assetAspectRatio: CGFloat) {
        guard !trimmingControlView.isConfigured else { return }
        guard !images.isEmpty else { return }

        trimmingControlView.configure(with: images, assetAspectRatio: assetAspectRatio)
    }    
}
