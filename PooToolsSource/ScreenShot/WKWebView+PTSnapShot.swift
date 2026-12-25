//
//  WKWebView+PTSnapShot.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 14/11/2025.
//  Copyright © 2025 crazypoo. All rights reserved.
//

import UIKit
import WebKit

@MainActor
extension WKWebView {
    
    // MARK: - SnapshotKitProtocol 实现
    
    internal func pt_wkVisibleSnapshot(configuration: SnapshotConfiguration) -> UIImage? {
        PTSnapshotRenderer.image(view: self,
                                 rect: bounds,
                                 configuration: configuration,
                                 usesHierarchy: true)
    }

    internal func pt_wkFullSnapshot(configuration: SnapshotConfiguration) -> UIImage? {
        let contentSize = CGSize(width: max(scrollView.contentSize.width, bounds.width),
                                 height: max(scrollView.contentSize.height, bounds.height))
        let scale = PTSnapshotRenderer.scale(for: self, configuration: configuration)
        guard PTSnapshotRenderer.renderSize(contentSize,
                                            scale: scale,
                                            configuration: configuration) != nil else {
            return nil
        }
        let renderer = PTWebViewPrintPageRenderer(formatter: viewPrintFormatter(),
                                                   contentSize: contentSize)
        return renderer.printContentToImage(with: configuration)
    }

    internal func pt_wkAsyncSnapshot(configuration: SnapshotConfiguration) async -> UIImage? {
        let token = PTSnapshotOperationRegistry.begin(for: self)
        let originalOffset = scrollView.contentOffset
        defer {
            if PTSnapshotOperationRegistry.isCurrent(token, for: self) {
                scrollView.setContentOffset(originalOffset, animated: false)
            }
            PTSnapshotOperationRegistry.finish(token, for: self)
        }

        let viewportHeight = scrollView.bounds.height
        let contentSize = CGSize(width: max(scrollView.contentSize.width, bounds.width),
                                 height: max(scrollView.contentSize.height, bounds.height))
        let scale = PTSnapshotRenderer.scale(for: self, configuration: configuration)
        guard viewportHeight.isFinite, viewportHeight > 0,
              PTSnapshotRenderer.renderSize(contentSize,
                                            scale: scale,
                                            configuration: configuration) != nil else {
            return nil
        }
        let rawPageCount = ceil(contentSize.height / viewportHeight)
        guard rawPageCount.isFinite, rawPageCount >= 1, rawPageCount <= 4_096 else {
            return nil
        }
        let pageCount = Int(rawPageCount)
        for page in 0..<pageCount {
            guard !Task.isCancelled,
                  PTSnapshotOperationRegistry.isCurrent(token, for: self) else { return nil }
            scrollView.setContentOffset(CGPoint(x: originalOffset.x,
                                                y: CGFloat(page) * viewportHeight),
                                        animated: false)
            do {
                try await Task.sleep(nanoseconds: 100_000_000)
            } catch {
                return nil
            }
        }

        guard !Task.isCancelled,
              PTSnapshotOperationRegistry.isCurrent(token, for: self) else { return nil }
        return pt_wkFullSnapshot(configuration: configuration)
    }

    // MARK: - Compatibility entry points / Entradas de compatibilidad / 兼容入口

    public func wkTakeSnapshotOfVisibleContent(with configuration: SnapshotConfiguration) -> UIImage? {
        pt_wkVisibleSnapshot(configuration: configuration)
    }

    public func wkTakeSnapshotOfFullContent(with configuration: SnapshotConfiguration) -> UIImage? {
        pt_wkFullSnapshot(configuration: configuration)
    }

    public func wkAsyncTakeSnapshotOfFullContent(with configuration: SnapshotConfiguration,
                                                  completion: @escaping @Sendable (UIImage?) -> Void) {
        Task { @MainActor [weak self] in
            guard let self else {
                completion(nil)
                return
            }
            let image = await self.pt_wkAsyncSnapshot(configuration: configuration)
            guard !Task.isCancelled else { return }
            completion(image)
        }
    }
}
