//
//  PTDebugShareManager.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 2024/5/28.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit
import os.lock
#if SWIFT_PACKAGE
import PToolsDebugCore
import ptools
import PooToolsShare
#endif

enum PTDebugShareManager {
    private static let folderName = "PTools/DebugShare"
    private static let maximumShareBytes = PTDebugDiagnosticPackageWriter.defaultMaximumBytes
    private static let ownedFiles = OSAllocatedUnfairLock(initialState: Set<URL>())

    static func redactedText(_ text: String) -> String {
        var value = text
        let patterns = [
            (#"(?im)((?:authorization|cookie|set-cookie)\s*:\s*)[^\r\n]+"#, "$1[REDACTED]"),
            (#"(?i)\bBearer\s+[^\s,;&]+"#, "Bearer [REDACTED]"),
            (#"(?i)\b((?:token|api[_-]?key|password|passwd|secret|session|email|phone|mobile)\s*[:=]\s*)[^\s,;&]+"#, "$1[REDACTED]")
        ]
        for (pattern, replacement) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let range = NSRange(value.startIndex..<value.endIndex, in: value)
            value = regex.stringByReplacingMatches(in: value, range: range, withTemplate: replacement)
        }
        return value
    }

    @MainActor static func generateFileAndShare(
        text: String,
        fileName: String,
        capability: PTDebugCapability = .console
    ) {
        guard PTDebugManager.shared.isAllowed(.share, capability: capability) else { return }
        let root = privateRoot()
        // Redact at the final file boundary as well as at call sites. A new
        // diagnostic screen must not be able to accidentally share raw
        // headers, cookies or credentials because it forgot the UI helper.
        let safeText = String(redactedText(text).prefix(2_000_000))
        let safeName = (fileName.isEmpty ? "diagnostic" : fileName)
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "..", with: "_")
        let tempURL = root.appendingPathComponent("\(safeName)-\(UUID().uuidString).txt")

        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            try safeText.write(to: tempURL, atomically: true, encoding: .utf8)
            registerOwnedFile(tempURL)
            share(tempURL)
        } catch {
            PTNSLogConsole("Error: \(error.localizedDescription)")
        }
    }

    /// Shares only an artifact issued by PTDebugDiagnosticPackageWriter. The
    /// originating Dashboard supplies the presenter, so a scene switch cannot
    /// route a package to an unrelated global current controller.
    @MainActor static func shareDiagnosticPackage(_ artifact: PTDebugDiagnosticPackageArtifact,
                                                  presenter: UIViewController,
                                                  capability: PTDebugCapability = .console) {
        guard PTDebugManager.shared.isAllowed(.share, capability: capability),
              !artifact.data.isEmpty,
              artifact.data.count <= maximumShareBytes,
              isVisiblePresenter(presenter) else { return }
        let root = privateRoot()
        let destination = root.appendingPathComponent("\(artifact.fileName)-\(UUID().uuidString)")
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            try artifact.data.write(to: destination, options: [.atomic, .withoutOverwriting])
            registerOwnedFile(destination)
            shareOwnedFile(destination, presenter: presenter)
        } catch {
            removeOwnedFile(destination)
            PTNSLogConsole("Unable to persist diagnostic package: \(error.localizedDescription)")
        }
    }

    /// Crash details are exported as a PDF produced by PTPDFManager rather
    /// than as a DebugDiagnosticPackage document. Keep that format-specific
    /// path separate from the typed diagnostic artifact path.
    @MainActor static func shareCrashPDF(data: Data,
                                         fileName: String,
                                         presenter: UIViewController) {
        guard PTDebugManager.shared.isAllowed(.share, capability: .crash),
              !data.isEmpty,
              data.count <= maximumShareBytes,
              isVisiblePresenter(presenter) else { return }
        let root = privateRoot()
        let safeName = (fileName.isEmpty ? "Crash.pdf" : fileName)
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "..", with: "_")
        let destination = root.appendingPathComponent("\(safeName)-\(UUID().uuidString)")
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            try data.write(to: destination, options: [.atomic, .withoutOverwriting])
            registerOwnedFile(destination)
            shareOwnedFile(destination, presenter: presenter)
        } catch {
            removeOwnedFile(destination)
            PTNSLogConsole("Unable to persist crash PDF: \(error.localizedDescription)")
        }
    }

    @MainActor static func share(_ tempURL: URL) {
        let ownedURL: URL
        if isOwnedFile(tempURL) {
            ownedURL = tempURL.standardizedFileURL
        } else if let copied = makeOwnedCopy(of: tempURL) {
            ownedURL = copied
        } else {
            return
        }

        guard let presenter = PTUtils.getCurrentVC() else {
            removeOwnedFile(ownedURL)
            return
        }
        shareOwnedFile(ownedURL, presenter: presenter)
    }

    @MainActor private static func shareOwnedFile(_ ownedURL: URL,
                                                 presenter: UIViewController) {
        guard isVisiblePresenter(presenter) else {
            removeOwnedFile(ownedURL)
            return
        }
        let activityViewController = PTActivityViewController(activityItems: [ownedURL])
        activityViewController.previewNumberOfLines = 10
        activityViewController.completionWithItemsHandler = { _, _, _, _ in
            removeOwnedFile(ownedURL)
        }

        if let sideMenu = presenter as? PTSideMenuControl,
           let content = sideMenu.contentViewController {
            let host = content.presentedViewController ?? content
            activityViewController.presentActionSheet(host, from: host.view)
        } else {
            let host = presenter.presentedViewController ?? presenter
            activityViewController.presentActionSheet(host, from: host.view)
        }
    }

    @MainActor private static func isVisiblePresenter(_ presenter: UIViewController) -> Bool {
        presenter.viewIfLoaded?.window != nil &&
            !presenter.isBeingDismissed &&
            !presenter.isMovingFromParent
    }

    private static func privateRoot() -> URL {
        let caches = (try? FileManager.default.url(for: .cachesDirectory,
                                                    in: .userDomainMask,
                                                    appropriateFor: nil,
                                                    create: true))
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        return caches.appendingPathComponent(folderName, isDirectory: true)
    }

    private static func registerOwnedFile(_ url: URL) {
        let standardized = url.standardizedFileURL
        guard isSafeOwnedPath(standardized) else { return }
        _ = ownedFiles.withLock { $0.insert(standardized) }
    }

    private static func isOwnedFile(_ url: URL) -> Bool {
        let standardized = url.standardizedFileURL
        return ownedFiles.withLock { $0.contains(standardized) }
            && FileManager.default.fileExists(atPath: standardized.path)
    }

    private static func removeOwnedFile(_ url: URL) {
        let standardized = url.standardizedFileURL
        guard ownedFiles.withLock({ $0.remove(standardized) != nil }) else { return }
        try? FileManager.default.removeItem(at: standardized)
    }

    private static func makeOwnedCopy(of url: URL) -> URL? {
        let source = url.standardizedFileURL
        guard FileManager.default.fileExists(atPath: source.path),
              let attributes = try? FileManager.default.attributesOfItem(atPath: source.path),
              attributes[.type] as? FileAttributeType != .typeSymbolicLink,
              let size = attributes[.size] as? NSNumber,
              size.intValue <= maximumShareBytes,
              let data = try? Data(contentsOf: source) else { return nil }
        let root = privateRoot()
        let safeName = source.lastPathComponent
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "..", with: "_")
        let destination = root.appendingPathComponent("\(safeName)-\(UUID().uuidString)")
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            try data.write(to: destination, options: [.atomic, .withoutOverwriting])
            registerOwnedFile(destination)
            return destination
        } catch {
            return nil
        }
    }

    private static func isSafeOwnedPath(_ url: URL) -> Bool {
        let root = privateRoot().standardizedFileURL.path
        return url.path.hasPrefix(root + "/")
    }
}
