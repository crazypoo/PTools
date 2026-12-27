//
//  PTiCloudFileManager.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 15/4/2026.
//  Copyright © 2026 crazypoo. All rights reserved.
//

import Foundation

public enum PTiCloudFileError: Error, Equatable, Sendable {
    case unavailable
    case invalidFileName
    case sourceNotFound
    case invalidSnapshot
    case ioFailure(String)
}

/// A host-owned database snapshot. The host can checkpoint/close its database
/// before returning bytes, so iCloud never has to guess whether a raw SQLite
/// copy is consistent.
public typealias PTiCloudDatabaseSnapshot = @Sendable () async throws -> Data
public typealias PTiCloudDatabaseValidator = @Sendable (Data) throws -> Void

/// iCloud file synchronization manager.
@MainActor
public final class PTiCloudFileManager {

    public static let shared = PTiCloudFileManager()
    public let fileManager = FileManager.default

    private init() {}

    /// Checks whether the current device has an iCloud identity token.
    public func isICloudAvailable() -> Bool {
        fileManager.ubiquityIdentityToken != nil
    }

    /// The app's iCloud Documents directory, creating it if necessary.
    public var iCloudDocumentsURL: URL? {
        guard let containerURL = fileManager.url(forUbiquityContainerIdentifier: nil) else {
            PTNSLogConsole("错误：无法获取 iCloud 容器路径。请检查 Xcode Capabilities 配置。")
            return nil
        }
        let documentsURL = containerURL.appendingPathComponent("Documents", isDirectory: true)
        do {
            try fileManager.createDirectory(at: documentsURL,
                                            withIntermediateDirectories: true,
                                            attributes: nil)
            return documentsURL
        } catch {
            PTNSLogConsole("创建 iCloud Documents 目录失败: \(error.localizedDescription)")
            return nil
        }
    }

    /// Saves a regular file using a same-directory staging file and an atomic
    /// replacement. An existing cloud file is never deleted before the new
    /// bytes have been fully written and checked.
    public func saveFileToICloud(data: Data, fileName: String) {
        do {
            guard let cloudURL = iCloudDocumentsURL else { throw PTiCloudFileError.unavailable }
            let destination = try validatedChildURL(fileName, in: cloudURL)
            try commit(data: data, to: destination)
            PTNSLogConsole("成功：文件 \(fileName) 已保存到 iCloud！")
        } catch {
            PTNSLogConsole("保存到 iCloud 失败: \(error.localizedDescription)")
        }
    }

    /// Reads a regular file from iCloud. A not-yet-downloaded ubiquitous item
    /// is requested but is not treated as valid local data.
    public func readFileFromICloud(fileName: String) -> Data? {
        do {
            guard let cloudURL = iCloudDocumentsURL else { throw PTiCloudFileError.unavailable }
            let fileURL = try validatedChildURL(fileName, in: cloudURL)
            guard try prepareForRead(fileURL) else { throw PTiCloudFileError.sourceNotFound }
            let data = try Data(contentsOf: fileURL)
            guard !data.isEmpty else { throw PTiCloudFileError.invalidSnapshot }
            PTNSLogConsole("成功：已从 iCloud 读取文件 \(fileName)")
            return data
        } catch {
            PTNSLogConsole("读取 iCloud 文件失败: \(error.localizedDescription)")
            return nil
        }
    }

    private func validatedChildURL(_ fileName: String, in directory: URL) throws -> URL {
        let name = fileName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty,
              name != ".",
              name != "..",
              !name.contains("/"),
              !name.contains("\\") else {
            throw PTiCloudFileError.invalidFileName
        }
        return directory.appendingPathComponent(name, isDirectory: false)
    }

    private func prepareForRead(_ url: URL) throws -> Bool {
        guard fileManager.fileExists(atPath: url.path) else { return false }
        let values = try? url.resourceValues(forKeys: [.isUbiquitousItemKey,
                                                        .ubiquitousItemDownloadingStatusKey])
        let status = values?.ubiquitousItemDownloadingStatus
        let isDownloaded = status == .current || status == .downloaded
        if values?.isUbiquitousItem == true,
           isDownloaded != true {
            try fileManager.startDownloadingUbiquitousItem(at: url)
            return false
        }
        return true
    }

    private func commit(data: Data, to destination: URL) throws {
        guard !data.isEmpty else { throw PTiCloudFileError.invalidSnapshot }
        let staging = destination
            .deletingLastPathComponent()
            .appendingPathComponent(".\(destination.lastPathComponent).pt601-\(UUID().uuidString).tmp")
        defer { try? fileManager.removeItem(at: staging) }

        try data.write(to: staging, options: .atomic)
        let attributes = try fileManager.attributesOfItem(atPath: staging.path)
        guard (attributes[.size] as? NSNumber)?.intValue == data.count else {
            throw PTiCloudFileError.invalidSnapshot
        }

        if fileManager.fileExists(atPath: destination.path) {
            _ = try fileManager.replaceItemAt(destination,
                                              withItemAt: staging,
                                              backupItemName: nil,
                                              options: .usingNewMetadataOnly)
        } else {
            try fileManager.moveItem(at: staging, to: destination)
        }
    }
}

extension PTiCloudFileManager {

    public var localDocumentsURL: URL {
        fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
    }

    /// Legacy raw-copy entry point. New callers should use the snapshot
    /// overload below so the database owner controls checkpoint consistency.
    public func backupDatabaseToICloud(dbName: String) {
        do {
            let localDBURL = try validatedChildURL(dbName, in: localDocumentsURL)
            guard fileManager.fileExists(atPath: localDBURL.path) else {
                throw PTiCloudFileError.sourceNotFound
            }
            let data = try Data(contentsOf: localDBURL)
            try backupDatabaseDataToICloud(data, dbName: dbName)
            PTNSLogConsole("✅ 成功：数据库已安全备份到 iCloud！")
        } catch {
            PTNSLogConsole("❌ 备份到 iCloud 失败: \(error.localizedDescription)")
        }
    }

    /// Backs up a host-provided consistent snapshot. The callback is the
    /// canonical contract for SQLite/FMDB callers: checkpoint/serialize in the
    /// database owner, then hand immutable bytes to this file manager.
    public func backupDatabaseToICloud(dbName: String,
                                      snapshot: @escaping PTiCloudDatabaseSnapshot) async throws {
        guard iCloudDocumentsURL != nil else { throw PTiCloudFileError.unavailable }
        let data = try await snapshot()
        try backupDatabaseDataToICloud(data, dbName: dbName)
    }

    private func backupDatabaseDataToICloud(_ data: Data, dbName: String) throws {
        guard let cloudURL = iCloudDocumentsURL else { throw PTiCloudFileError.unavailable }
        let cloudDBURL = try validatedChildURL(dbName, in: cloudURL)
        try commit(data: data, to: cloudDBURL)
    }

    /// Legacy restore entry point. It stages and validates the complete cloud
    /// file before replacing local data, preserving the old local database on
    /// every read, validation, or replacement failure.
    public func restoreDatabaseFromICloud(dbName: String) -> Bool {
        do {
            try restoreDatabaseDataFromICloud(dbName: dbName, validate: nil)
            PTNSLogConsole("✅ 成功：数据库已从 iCloud 恢复到本地！")
            return true
        } catch {
            PTNSLogConsole("❌ 恢复失败: \(error.localizedDescription)")
            return false
        }
    }

    /// Restores a database and lets its owner validate the staged snapshot
    /// before the local file is replaced.
    public func restoreDatabaseFromICloud(dbName: String,
                                          validate: PTiCloudDatabaseValidator?) async throws {
        try restoreDatabaseDataFromICloud(dbName: dbName, validate: validate)
    }

    private func restoreDatabaseDataFromICloud(dbName: String,
                                               validate: PTiCloudDatabaseValidator?) throws {
        guard let cloudURL = iCloudDocumentsURL else { throw PTiCloudFileError.unavailable }
        let localDBURL = try validatedChildURL(dbName, in: localDocumentsURL)
        let cloudDBURL = try validatedChildURL(dbName, in: cloudURL)
        guard try prepareForRead(cloudDBURL) else { throw PTiCloudFileError.sourceNotFound }

        let data = try Data(contentsOf: cloudDBURL)
        guard !data.isEmpty else { throw PTiCloudFileError.invalidSnapshot }
        try validate?(data)
        try commit(data: data, to: localDBURL)
    }
}
