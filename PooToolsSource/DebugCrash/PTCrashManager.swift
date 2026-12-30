//
//  PTCrashManager.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 2024/5/27.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit
#if SWIFT_PACKAGE
import ptools
#endif

/// Crash persistence is private to Debug and serialized independently from the
/// host's Documents directory.  The journal path is deliberately narrow and
/// every write is bounded and atomic.
enum PTCrashManager {
    private static let queue = DispatchQueue(label: "com.pootools.debug.crash-store", qos: .utility)
    private static let maximumReports = 20
    private static let maximumBytes = 2 * 1024 * 1024

    @MainActor static func register() {
        PTCrashHandler.shared.prepare()
    }

    static func save(crash: PTCrashModel) {
        queue.sync {
            var reports = readReports(ofType: crash.type)
            reports.append(crash)
            writeReports(reports, ofType: crash.type)
            removeJournalEntries(matching: crash)
        }
    }

    /// This is the only persistence path usable directly from an exception
    /// callback.  It avoids MainActor, UIKit snapshots and a second dispatch
    /// hop that may never run before the process exits.
    static func appendBestEffortJournal(type: PTCrashType,
                                        name: String,
                                        reason: String,
                                        traces: [String],
                                        date: Date = Date()) {
        queue.sync {
            let entry = PTCrashJournalEntry(type: type,
                                            name: name,
                                            reason: reason,
                                            traces: traces,
                                            date: date)
            var entries = readJournalEntries(ofType: type)
            entries.append(entry)
            entries = Array(entries.suffix(maximumReports))
            writeJournalEntries(entries, ofType: type)
        }
    }

    static func recover(ofType type: PTCrashType) -> [PTCrashModel] {
        queue.sync {
            var reports = readReports(ofType: type)
            let journalEntries = readJournalEntries(ofType: type)
            if !journalEntries.isEmpty {
                for entry in journalEntries {
                    let converted = entry.makeCrashModel()
                    if !reports.contains(converted) {
                        reports.append(converted)
                    }
                }
                reports = Array(reports.suffix(maximumReports))
                writeReports(reports, ofType: type)
                removeJournalEntries(ofType: type)
            }
            return reports
        }
    }

    static func delete(crash: PTCrashModel) {
        queue.sync {
            var reports = readReports(ofType: crash.type)
            reports.removeAll { $0 == crash }
            writeReports(reports, ofType: crash.type)
        }
    }

    static func deleteAll(ofType type: PTCrashType) {
        queue.sync {
            try? FileManager.default.removeItem(at: reportURL(for: type))
            try? FileManager.default.removeItem(at: journalURL(for: type))
        }
    }

    private static func readReports(ofType type: PTCrashType) -> [PTCrashModel] {
        let url = reportURL(for: type)
        guard let data = try? Data(contentsOf: url), data.count <= maximumBytes else { return [] }
        return (try? JSONDecoder().decode([PTCrashModel].self, from: data)) ?? []
    }

    private static func writeReports(_ reports: [PTCrashModel], ofType type: PTCrashType) {
        let bounded = Array(reports.suffix(maximumReports))
        guard let data = try? JSONEncoder().encode(bounded), data.count <= maximumBytes else { return }
        writeAtomically(data, to: reportURL(for: type))
    }

    private static func readJournalEntries(ofType type: PTCrashType) -> [PTCrashJournalEntry] {
        let url = journalURL(for: type)
        guard let data = try? Data(contentsOf: url), data.count <= maximumBytes else { return [] }
        return (try? JSONDecoder().decode([PTCrashJournalEntry].self, from: data)) ?? []
    }

    private static func writeJournalEntries(_ entries: [PTCrashJournalEntry], ofType type: PTCrashType) {
        guard let data = try? JSONEncoder().encode(Array(entries.suffix(maximumReports))),
              data.count <= maximumBytes else { return }
        writeAtomically(data, to: journalURL(for: type))
    }

    private static func removeJournalEntries(matching crash: PTCrashModel) {
        let entries = readJournalEntries(ofType: crash.type).filter { $0.name != crash.details.name }
        if entries.isEmpty {
            try? FileManager.default.removeItem(at: journalURL(for: crash.type))
        } else {
            writeJournalEntries(entries, ofType: crash.type)
        }
    }

    private static func removeJournalEntries(ofType type: PTCrashType) {
        try? FileManager.default.removeItem(at: journalURL(for: type))
    }

    private static func writeAtomically(_ data: Data, to url: URL) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        try? data.write(to: url, options: [.atomic])
    }

    private static func privateRoot() -> URL {
        let caches = (try? FileManager.default.url(for: .cachesDirectory,
                                                    in: .userDomainMask,
                                                    appropriateFor: nil,
                                                    create: true))
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        return caches.appendingPathComponent("PTools/DebugCrash", isDirectory: true)
    }

    private static func reportURL(for type: PTCrashType) -> URL {
        privateRoot().appendingPathComponent(type.fileName)
    }

    private static func journalURL(for type: PTCrashType) -> URL {
        privateRoot().appendingPathComponent("\(type.rawValue)_journal.json")
    }
}

private struct PTCrashJournalEntry: Codable, Sendable {
    let type: PTCrashType
    let name: String
    let reason: String
    let traces: [String]
    let date: Date

    func makeCrashModel() -> PTCrashModel {
        let details = PTCrashModel.Details(name: name,
                                           date: date,
                                           appVersion: nil,
                                           appBuild: nil,
                                           iosVersion: "unknown",
                                           deviceModel: "unknown",
                                           reachability: "unknown")
        let context = PTCrashModel.Context(image: nil,
                                           consoleOutput: "",
                                           errorOutput: reason)
        return PTCrashModel(type: type,
                            details: details,
                            context: context,
                            traces: traces.map { PTCrashModel.Trace(title: $0, detail: "") })
    }
}

enum PTCrashType: String, Codable, Sendable {
    case nsexception
    case signal

    var fileName: String { "\(rawValue)_crashes.json" }
}
