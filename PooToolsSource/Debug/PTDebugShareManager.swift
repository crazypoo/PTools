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
import ptools
import PooToolsShare
#endif

struct PTDebugAuthorizedDiagnosticPackage: Sendable {
    fileprivate let data: Data
    fileprivate let fileName: String

    fileprivate init(data: Data, fileName: String) {
        self.data = data
        self.fileName = fileName
    }
}

enum PTDebugShareManager {
    private static let folderName = "PTools/DebugShare"
    private static let maximumShareBytes = 8 * 1024 * 1024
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

    /// Shares an application-owned diagnostic artifact. Unlike the ordinary
    /// user-file path below, this API accepts bytes produced by a typed
    /// diagnostic exporter and never copies an arbitrary URL into the share
    /// root. The ownership record lets the completion handler remove it.
    @MainActor static func authorizedDiagnosticPackage(
        data: Data,
        fileName: String,
        capability: PTDebugCapability = .console
    ) -> PTDebugAuthorizedDiagnosticPackage? {
        guard PTDebugManager.shared.isAllowed(.share, capability: capability),
              !data.isEmpty,
              data.count <= maximumShareBytes else { return nil }
        let safeName = (fileName.isEmpty ? "diagnostic" : fileName)
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "..", with: "_")
        return PTDebugAuthorizedDiagnosticPackage(data: data, fileName: safeName)
    }

    @MainActor static func shareDiagnosticPackage(_ package: PTDebugAuthorizedDiagnosticPackage) {
        let data = package.data
        let fileName = package.fileName
        let root = privateRoot()
        let safeName = (fileName.isEmpty ? "diagnostic" : fileName)
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "..", with: "_")
        let destination = root.appendingPathComponent("\(safeName)-\(UUID().uuidString)")
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            try data.write(to: destination, options: [.atomic, .withoutOverwriting])
            registerOwnedFile(destination)
            share(destination)
        } catch {
            PTNSLogConsole("Unable to persist diagnostic package: \(error.localizedDescription)")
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

        let activityViewController = PTActivityViewController(activityItems: [ownedURL])
        activityViewController.previewNumberOfLines = 10
        activityViewController.completionWithItemsHandler = { _, _, _, _ in
            removeOwnedFile(ownedURL)
        }

        guard let presenter = PTUtils.getCurrentVC() else {
            removeOwnedFile(ownedURL)
            return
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
