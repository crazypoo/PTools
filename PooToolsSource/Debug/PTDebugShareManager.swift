//
//  PTDebugShareManager.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 2024/5/28.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit
#if SWIFT_PACKAGE
import ptools
import PooToolsShare
#endif

enum PTDebugShareManager {
    private static let folderName = "PTools/DebugShare"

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

    @MainActor static func generateFileAndShare(text: String, fileName: String) {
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
            share(tempURL)
        } catch {
            PTNSLogConsole("Error: \(error.localizedDescription)")
        }
    }

    @MainActor static func share(_ tempURL: URL) {
        guard tempURL.standardizedFileURL.path.hasPrefix(privateRoot().standardizedFileURL.path + "/"),
              FileManager.default.fileExists(atPath: tempURL.path) else { return }

        let activityViewController = PTActivityViewController(activityItems: [tempURL])
        activityViewController.previewNumberOfLines = 10
        activityViewController.completionWithItemsHandler = { _, _, _, _ in
            try? FileManager.default.removeItem(at: tempURL)
        }

        guard let presenter = PTUtils.getCurrentVC() else {
            try? FileManager.default.removeItem(at: tempURL)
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
}
