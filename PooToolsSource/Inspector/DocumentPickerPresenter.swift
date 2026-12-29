//  PooTools_Example
//
//  Created by 邓杰豪 on 10/13/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit

final class DocumentPickerPresenter: NSObject, UIDocumentPickerDelegate {
    private let onPickDocumentHandler: ([URL]) -> Void
    private var activeSecurityScopedURLs: Set<URL> = []

    init(onPickDocument: @escaping ([URL]) -> Void) {
        onPickDocumentHandler = onPickDocument
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        let scopedURLs = urls.filter { url in
            guard url.startAccessingSecurityScopedResource() else { return false }
            activeSecurityScopedURLs.insert(url)
            return true
        }
        defer {
            scopedURLs.forEach { releaseSecurityScopedURL($0) }
        }
        onPickDocumentHandler(scopedURLs.isEmpty ? urls : scopedURLs)
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        releaseAllSecurityScopedURLs()
        controller.dismiss(animated: true)
    }

    private func releaseSecurityScopedURL(_ url: URL) {
        guard activeSecurityScopedURLs.remove(url) != nil else { return }
        url.stopAccessingSecurityScopedResource()
    }

    private func releaseAllSecurityScopedURLs() {
        let urls = activeSecurityScopedURLs
        activeSecurityScopedURLs.removeAll(keepingCapacity: false)
        urls.forEach { $0.stopAccessingSecurityScopedResource() }
    }

    deinit {
        // `UIDocumentPickerDelegate` is main-actor isolated in Swift 6, but
        // deinit is nonisolated. Release the stored security-scope leases
        // directly instead of calling the actor-isolated helper here.
        activeSecurityScopedURLs.forEach { $0.stopAccessingSecurityScopedResource() }
    }
}
