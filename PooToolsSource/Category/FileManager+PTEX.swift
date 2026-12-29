//
//  FileManager+PTEX.swift
//  PooTools_Example
//
//  Created by Macmini on 2022/6/15.
//  Copyright © 2022 crazypoo. All rights reserved.
//

import UIKit
import Foundation
import AVKit

extension FileManager: PTProtocolCompatible {}

// File mutations are staged beside the destination and committed only after
// the source copy has succeeded.  Keeping this service Foundation-only makes
// it safe to run off the main actor and avoids the old remove-then-copy gap.
private enum PTFileTransactionService {
    enum Code {
        case sourceMissing
        case destinationExists
        case samePath
        case invalidTopology
        case recoveryRequired(String)
        case partialCommit(source: String, destination: String)
        case failed
    }

    static func copy(sourcePath: String, destinationPath: String, overwrite: Bool) -> Code? {
        let manager = FileManager()
        let source = URL(fileURLWithPath: sourcePath).standardizedFileURL
        let destination = URL(fileURLWithPath: destinationPath).standardizedFileURL
        guard manager.fileExists(atPath: source.path) else { return .sourceMissing }
        guard source != destination else { return .samePath }
        guard !isInvalidTopology(source: source, destination: destination, manager: manager) else {
            return .invalidTopology
        }
        if manager.fileExists(atPath: destination.path), !overwrite {
            return .destinationExists
        }

        do {
            try manager.createDirectory(at: destination.deletingLastPathComponent(),
                                        withIntermediateDirectories: true)
            let staging = destination.deletingLastPathComponent()
                .appendingPathComponent(".pt-file-transaction-\(UUID().uuidString)")
            defer { try? manager.removeItem(at: staging) }

            try manager.copyItem(at: source, to: staging)
            guard manager.contentsEqual(atPath: source.path, andPath: staging.path) else {
                return .failed
            }
            try commit(staging: staging, destination: destination, manager: manager, overwrite: overwrite)
            return nil
        } catch {
            return .failed
        }
    }

    static func move(sourcePath: String, destinationPath: String, overwrite: Bool) -> Code? {
        let manager = FileManager()
        let source = URL(fileURLWithPath: sourcePath).standardizedFileURL
        let destination = URL(fileURLWithPath: destinationPath).standardizedFileURL
        guard manager.fileExists(atPath: source.path) else { return .sourceMissing }
        guard source != destination else { return .samePath }
        if manager.fileExists(atPath: destination.path), !overwrite {
            return .destinationExists
        }

        do {
            try manager.createDirectory(at: destination.deletingLastPathComponent(),
                                        withIntermediateDirectories: true)
            let staging = destination.deletingLastPathComponent()
                .appendingPathComponent(".pt-file-transaction-\(UUID().uuidString)")

            // Same-volume moves retain the source until the destination commit
            // succeeds.  If the volume rejects the move, use verified copy +
            // source deletion as the cross-volume path.
            do {
                try manager.moveItem(at: source, to: staging)
            } catch {
                return moveAcrossVolumes(source: source,
                                         destination: destination,
                                         overwrite: overwrite,
                                         manager: manager)
            }

            do {
                try commit(staging: staging, destination: destination, manager: manager, overwrite: overwrite)
                return nil
            } catch {
                do {
                    try manager.moveItem(at: staging, to: source)
                    return .failed
                } catch {
                    // Keep the staged artifact so the caller can recover it.
                    return .recoveryRequired(staging.path)
                }
            }
        } catch {
            return .failed
        }
    }

    private static func moveAcrossVolumes(source: URL,
                                          destination: URL,
                                          overwrite: Bool,
                                          manager: FileManager) -> Code? {
        let staging = destination.deletingLastPathComponent()
            .appendingPathComponent(".pt-file-transaction-\(UUID().uuidString)")
        defer { try? manager.removeItem(at: staging) }
        do {
            try manager.copyItem(at: source, to: staging)
            guard manager.contentsEqual(atPath: source.path, andPath: staging.path) else {
                return .failed
            }
            try commit(staging: staging, destination: destination, manager: manager, overwrite: overwrite)
            do {
                try manager.removeItem(at: source)
            } catch {
                // The destination commit succeeded but source cleanup did
                // not. Report the partial state explicitly.
                return .partialCommit(source: source.path, destination: destination.path)
            }
            return nil
        } catch {
            return .failed
        }
    }

    private static func isInvalidTopology(source: URL,
                                          destination: URL,
                                          manager: FileManager) -> Bool {
        let resolvedSource = source.resolvingSymlinksInPath()
        let resolvedDestination = destination.resolvingSymlinksInPath()
        if resolvedDestination.path.hasPrefix(resolvedSource.path + "/") {
            return true
        }
        guard manager.fileExists(atPath: destination.path) else { return false }
        let sourceAttributes = try? manager.attributesOfItem(atPath: source.path)
        let destinationAttributes = try? manager.attributesOfItem(atPath: destination.path)
        let sourceDevice = (sourceAttributes?[.systemNumber] as? NSNumber)?.uint64Value
        let destinationDevice = (destinationAttributes?[.systemNumber] as? NSNumber)?.uint64Value
        let sourceInode = (sourceAttributes?[.systemFileNumber] as? NSNumber)?.uint64Value
        let destinationInode = (destinationAttributes?[.systemFileNumber] as? NSNumber)?.uint64Value
        return sourceDevice != nil && sourceDevice == destinationDevice
            && sourceInode != nil && sourceInode == destinationInode
    }

    private static func commit(staging: URL,
                               destination: URL,
                               manager: FileManager,
                               overwrite: Bool) throws {
        if manager.fileExists(atPath: destination.path) {
            guard overwrite else { throw CocoaError(.fileWriteFileExists) }
            let _ = try manager.replaceItemAt(destination,
                                      withItemAt: staging,
                                      backupItemName: nil,
                                      options: .usingNewMetadataOnly)
        } else {
            try manager.moveItem(at: staging, to: destination)
        }
    }
}

private enum PTFileScanError: Error {
    case notFound
    case notReadable
    case tooManyEntries
    case sizeOverflow
}

private enum PTFileScanService {
    static func size(at path: String, maximumEntries: Int) throws -> UInt64 {
        let manager = FileManager()
        let url = URL(fileURLWithPath: path).standardizedFileURL
        var isDirectory = ObjCBool(false)
        guard manager.fileExists(atPath: url.path, isDirectory: &isDirectory) else {
            throw PTFileScanError.notFound
        }

        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey,
                                         .isSymbolicLinkKey, .fileSizeKey]
        if !isDirectory.boolValue {
            let values = try url.resourceValues(forKeys: keys)
            guard let fileSize = values.fileSize, fileSize >= 0 else {
                throw PTFileScanError.notReadable
            }
            return UInt64(fileSize)
        }

        guard let enumerator = manager.enumerator(at: url,
                                                   includingPropertiesForKeys: Array(keys),
                                                   options: [],
                                                   errorHandler: { _, _ in false }) else {
            throw PTFileScanError.notReadable
        }

        var total: UInt64 = 0
        var entryCount = 0
        for case let childURL as URL in enumerator {
            try Task.checkCancellation()
            entryCount += 1
            guard entryCount <= maximumEntries else { throw PTFileScanError.tooManyEntries }
            let values = try childURL.resourceValues(forKeys: keys)
            if values.isSymbolicLink == true || values.isRegularFile != true {
                continue
            }
            guard let fileSize = values.fileSize, fileSize >= 0 else {
                throw PTFileScanError.notReadable
            }
            let next = total.addingReportingOverflow(UInt64(fileSize))
            guard !next.overflow else { throw PTFileScanError.sizeOverflow }
            total = next.partialValue
        }
        return total
    }

    static func paths(at path: String, maximumEntries: Int) throws -> [String] {
        let manager = FileManager()
        let url = URL(fileURLWithPath: path).standardizedFileURL
        var isDirectory = ObjCBool(false)
        guard manager.fileExists(atPath: url.path, isDirectory: &isDirectory),
              isDirectory.boolValue else { throw PTFileScanError.notFound }
        guard let enumerator = manager.enumerator(at: url,
                                                   includingPropertiesForKeys: [.isSymbolicLinkKey],
                                                   options: [],
                                                   errorHandler: { _, _ in false }) else {
            throw PTFileScanError.notReadable
        }

        var result: [String] = []
        var entryCount = 0
        for case let childURL as URL in enumerator {
            try Task.checkCancellation()
            entryCount += 1
            guard entryCount <= maximumEntries else { throw PTFileScanError.tooManyEntries }
            let values = try childURL.resourceValues(forKeys: [.isSymbolicLinkKey])
            guard values.isSymbolicLink != true else { continue }
            result.append(childURL.path.replacingOccurrences(of: url.path + "/", with: ""))
        }
        return result
    }
}

// MARK: 沙盒路径的获取
/*x
 - 1、Home(应用程序包)目录
 - 整个应用程序各文档所在的目录,包含了所有的资源文件和可执行文件
 - 2、Documents
 - 保存应用运行时生成的需要持久化的数据，iTunes同步设备时会备份该目录
 - 需要保存由"应用程序本身"产生的文件或者数据，例如: 游戏进度，涂鸦软件的绘图
 - 目录中的文件会被自动保存在 iCloud
 - 注意: 不要保存从网络上下载的文件，否则会无法上架!
 - 3、Library
 - 3.1、Library/Cache
 - 保存应用运行时生成的需要持久化的数据，iTunes同步设备时不备份该目录。一般存放体积大、不需要备份的非重要数据
 - 保存临时文件,"后续需要使用"，例如: 缓存的图片，离线数据（地图数据）
 - 系统不会清理 cache 目录中的文件
 - 就要求程序开发时, "必须提供 cache 目录的清理解决方案"
 - 3.2、Library/Preference
 - 保存应用的所有偏好设置，IOS的Settings应用会在该目录中查找应用的设置信息。iTunes
 - 用户偏好，使用 NSUserDefault 直接读写！
 - 如果想要数据及时写入硬盘，还需要调用一个同步方法
 - 4、tmp
 - 保存临时文件，"后续不需要使用"
 - tmp 目录中的文件，系统会自动被清空
 - 重新启动手机, tmp 目录会被清空
 - 系统磁盘空间不足时，系统也会自动清理
 - 保存应用运行时所需要的临时数据，使用完毕后再将相应的文件从该目录删除。应用没有运行，系统也可能会清除该目录下的文件，iTunes不会同步备份该目录
 */

public enum BasePath {
    case Directory
    case Documents
    case Library
    case Caches
    case Preferences
    case Tmp
}

public extension PTPOP where Base: FileManager {
    //MARK: 获取Home的完整路径名
    ///获取Home的完整路径名
    /// - Returns: Home的完整路径名
    static func homeDirectory() -> String {
        //获取程序的Home目录
        let homeDirectory = NSHomeDirectory()
        return homeDirectory
    }
    
    //MARK: 根据类型获取文件夹路径
    ///根据类型获取文件夹路径
    static func getFileDirectory(type: BasePath) -> URL {
        switch type {
        case .Directory:
            return URL(fileURLWithPath: homeDirectory())
        case .Documents:
            return URL(fileURLWithPath: DocumentsDirectory())
        case .Library:
            return URL(fileURLWithPath: LibraryDirectory())
        case .Tmp:
            return URL(fileURLWithPath: TmpDirectory())
        case .Caches:
            return URL(fileURLWithPath: CachesDirectory())
        case .Preferences:
            return URL(fileURLWithPath: PreferencesDirectory())
        }
    }
    
    //MARK: 获取 Documents 的完整路径名
    /// Returns the canonical Documents directory without hand-built sandbox paths.
    static func DocumentsDirectory() -> String {
        // 推荐使用系统 API 获取，如果获取失败再降级使用硬拼接
        guard let url = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return NSHomeDirectory() + "/Documents"
        }
        return url.path
    }

    //MARK: 获取Library的完整路径名
    /**
     这个目录下有两个子目录：Caches 和 Preferences
     Library/Preferences目录，包含应用程序的偏好设置文件。不应该直接创建偏好设置文件，而是应该使用NSUserDefaults类来取得和设置应用程序的偏好。
     Library/Caches目录，主要存放缓存文件，iTunes不会备份此目录，此目录下文件不会再应用退出时删除
     */
    ///获取Library的完整路径名
    /// - Returns: Library的完整路径名
    static func LibraryDirectory() -> String {
        guard let url = fileManager.urls(for: .libraryDirectory, in: .userDomainMask).first else {
            return NSHomeDirectory() + "/Library"
        }
        return url.path
    }
    
    //MARK: 获取/Library/Caches的完整路径名
    ///获取/Library/Caches的完整路径名
    /// - Returns: /Library/Caches的完整路径名
    static func CachesDirectory() -> String {
        //获取程序的/Library/Caches目录
        let cachesPath = NSHomeDirectory() + "/Library/Caches"
        return cachesPath
    }
    
    //MARK: 获取Library/Preferences的完整路径名
    ///获取Library/Preferences的完整路径名
    /// - Returns: Library/Preferences的完整路径名
    static func PreferencesDirectory() -> String {
        //Library/Preferences目录－方法2
        let preferencesPath = NSHomeDirectory() + "/Library/Preferences"
        return preferencesPath
    }
    
    //MARK: 获取Tmp的完整路径名
    ///获取Tmp的完整路径名，用于存放临时文件，保存应用程序再次启动过程中不需要的信息，重启后清空
    /// - Returns: Tmp的完整路径名
    static func TmpDirectory() -> String {
        //方法1
        //let tmpDir = NSTemporaryDirectory()
        //方法2
        let tmpDir = NSHomeDirectory() + "/tmp"
        return tmpDir
    }
    
    //MARK: 获取Log的完整路径名
    ///获取Log的完整路径名，用于存放临时文件，保存应用程序再次启动过程中不需要的信息，重启后清空
    /// - Returns: Log的完整路径名
    static func LogDirectory() -> String {
        //方法
        let tmpDir = NSHomeDirectory() + "/Log"
        return tmpDir
    }
}

//MARK: 文件以及文件夹的操作 扩展
public extension PTPOP where Base: FileManager {
    //MARK: 文件写入的类型
    ///文件写入的类型
    enum FileWriteType {
        case TextType
        case ImageType
        case ArrayType
        case DictionaryType
    }
    //MARK: 移动或者拷贝的类型
    ///移动或者拷贝的类型
    enum MoveOrCopyType {
        case file
        case directory
    }
    /// 文件管理器
    static var fileManager: FileManager {
        FileManager.default
    }

    //MARK: 创建文件夹(蓝色的，文件夹和文件是不一样的)
    ///创建文件夹(蓝色的，文件夹和文件是不一样的)
    /// - Parameter folderName: 文件夹的名字
    /// - Returns: 返回创建的 创建文件夹路径
    @MainActor
    @discardableResult
    static func createFolder(folderPath: String) -> (isSuccess: Bool, error: String) {
        if judgeFileOrFolderExists(filePath: folderPath) {
            return (true, "")
        }
        // 不存在的路径才会创建
        do {
            // withIntermediateDirectories为ture表示路径中间如果有不存在的文件夹都会创建
            try fileManager.createDirectory(atPath: folderPath, withIntermediateDirectories: true, attributes: nil)
            return (true, "")
        } catch _ {
            return (false, "PT FileManager create fail".localized())
        }
    }
        
    //MARK: 检测文件在文件夹中是否存在
    //检测文件在文件夹中是否存在
    /// - Parameters:
    ///    - filePath: 文件夹的路径
    ///    - fileName: 文件的名字
    @discardableResult
    static func isFileExist(filePath:String,
                            fileName:String) -> Bool {
        let filePaths = URL(fileURLWithPath: filePath).appendingPathComponent(fileName).path
        let result = fileManager.fileExists(atPath: filePaths)
        return result
    }
    
    @discardableResult
    static func renameFile(oldPath:String,newName:String) -> (isSuccess:Bool,filePath:String) {
        let oldURL = URL(fileURLWithPath: oldPath)
        let fileExtension = oldURL.pathExtension
        let newURL = oldURL.deletingLastPathComponent()
            .appendingPathComponent(newName)
            .appendingPathExtension(fileExtension)
        let newPath = newURL.path
        do {
            try fileManager.moveItem(at: oldURL, to: newURL)
            return (true,newPath)
        } catch {
            return (false,"")
        }
    }
    
    //MARK: 删除文件夹
    /// 删除文件夹
    /// - Parameters:
    ///  - folderPath: 文件的路径
    @MainActor
    @discardableResult
    static func removefolder(folderPath: String) -> (isSuccess: Bool, error: String) {
        let filePath = "\(folderPath)"
        guard judgeFileOrFolderExists(filePath: filePath) else {
            // 不存在就不做什么操作了
            return (true, "")
        }
        // 文件存在进行删除
        do {
            try fileManager.removeItem(atPath: filePath)
            return (true, "")
        } catch _ {
            return (false, "PT FileManager delete fail".localized())
        }
    }

    //MARK: 创建文件
    ///创建文件
    /// - Parameters:
    ///  - filePath: 文件路径
    /// - Returns: 返回创建的结果 和 路径
    @discardableResult
    static func createFile(filePath: String) -> (isSuccess: Bool, error: String) {
        guard judgeFileOrFolderExists(filePath: filePath) else {
            // 不存在的文件路径才会创建
            // withIntermediateDirectories 为 ture 表示路径中间如果有不存在的文件夹都会创建
            let createSuccess = fileManager.createFile(atPath: filePath, contents: nil, attributes: nil)
            return (createSuccess, "")
        }
        return (true, "")
    }
    
    //MARK: 删除文件
    ///删除文件
    /// - Parameters:
    ///  - filePath: 文件路径
    @MainActor
    @discardableResult
    static func removefile(filePath: String) -> (isSuccess: Bool, error: String) {
        guard judgeFileOrFolderExists(filePath: filePath) else {
            // 不存在的文件路径就不需要要移除
            return (true, "")
        }
        // 移除文件
        do {
            try fileManager.removeItem(atPath: filePath)
            return (true, "")
        } catch _ {
            return (false, "PT FileManager delete fail".localized())
        }
    }
    
    //MARK: 读取文件内容
    ///读取文件内容
    /// - Parameters:
    ///  - filePath: 文件路径
    /// - Returns: 文件内容
    @discardableResult
    static func readfile(filePath: String) -> String? {
        guard judgeFileOrFolderExists(filePath: filePath),
              let data = fileManager.contents(atPath: filePath) else {
            // 使用可选绑定，避免 data 为 nil 时崩溃
            return nil
        }
        return String(data: data, encoding: String.Encoding.utf8)
    }
    
    //MARK: 把文字，图片，数组，字典写入文件
    ///把文字，图片，数组，字典写入文件
    /// - Parameters:
    ///   - writeType: 写入类型
    ///   - content: 写入内容
    ///   - writePath: 写入路径
    /// - Returns: 写入的结果
    @MainActor
    @discardableResult
    static func writeToFile(writeType: FileWriteType,
                            content: Any,
                            writePath: String) -> (isSuccess: Bool, error: String) {
        guard judgeFileOrFolderExists(filePath: directoryAtPath(path: writePath)) else {
            // 不存在的文件路径
            return (false, "PT FileManager no document path".localized())
        }
        // 1、文字，2、图片，3、数组，4、字典写入文件
        switch writeType {
        case .TextType:
            let info = "\(content)"
            do {
                // 文件可以追加
                // let stringToWrite = "\n" + string
                // 找到末尾位置并添加
                // fileHandle.seekToEndOfFile()
                try info.write(toFile: writePath, atomically: true, encoding: String.Encoding.utf8)
                return (true, "")
            } catch _ {
                return (false, "PT FileManager write fail".localized())
            }
        case .ImageType:
            if let data = content as? Data {
                do {
                    try data.write(to: URL(fileURLWithPath: writePath))
                    return (true, "")
                } catch _ {
                    return (false, "PT FileManager write fail".localized())
                }
            } else {
                return (false, "PT FileManager write fail".localized())
            }
        case .ArrayType:
            if let array = content as? NSArray {
                let result = array.write(toFile: writePath, atomically: true)
                if result {
                    return (true, "")
                } else {
                    return (false, "PT FileManager write fail".localized())
                }
            } else {
                return (false, "PT FileManager write fail".localized())
            }
        case .DictionaryType:
            if let result = (content as? NSDictionary)?.write(toFile: writePath, atomically: true) {
                if result {
                    return (true, "")
                } else {
                    return (false, "PT FileManager write fail".localized())
                }
            } else {
                return (false, "PT FileManager write fail".localized())
            }
        }
    }
    
    //MARK: 从文件 读取 文字，图片，数组，字典
    ///从文件 读取 文字，图片，数组，字典
    /// - Parameters:
    ///   - readType: 读取的类型
    ///   - readPath: 读取文件路径
    /// - Returns: 返回读取的内容
    @MainActor
    @discardableResult
    static func readFromFile(readType: FileWriteType,
                             readPath: String) -> (isSuccess: Bool, content: Any?, error: String) {
        guard judgeFileOrFolderExists(filePath: readPath),  let readHandler =  FileHandle(forReadingAtPath: readPath) else {
            // 不存在的文件路径
            return (false, nil, "PT FileManager no document path".localized())
        }
        let data = readHandler.readDataToEndOfFile()
        // 1、文字，2、图片，3、数组，4、字典
        switch readType {
        case .TextType:
            let readString = String(data: data, encoding: String.Encoding.utf8)
            return (true, readString, "")
        case .ImageType:
            let image = UIImage(data: data)
            return (true, image, "")
        case .ArrayType:
            guard let readString = String(data: data, encoding: String.Encoding.utf8) else {
                return (false, nil, "PT FileManager read fail".localized())
            }
            return (true, readString.jsonStringToArray(), "")
        case .DictionaryType:
            guard let readString = String(data: data, encoding: String.Encoding.utf8) else {
                return (false, nil, "PT FileManager read fail".localized())
            }
            return (true, readString.jsonStringToDic, "")
        }
    }
    
    //MARK: 拷贝(文件夹/文件)的内容 到另外一个(文件夹/文件)
    /// Uses a staged URL transaction.  Existing destinations are replaced only
    /// after the new copy has been verified.
    /// - Parameters:
    ///   - fromeFile: 拷贝的(文件夹/文件)路径
    ///   - toFile: 拷贝后的(文件夹/文件)路径
    ///   - type:
    ///   - fromeFilePath:
    ///   - toFilePath:
    ///   - isOverwrite: 当要拷贝到的(文件夹/文件)路径存在，会拷贝失败，这里传入是否覆盖
    /// - Returns: 拷贝的结果
    @discardableResult
    static func copyFile(type: MoveOrCopyType,
                         fromeFilePath: String,
                         toFilePath: String,
                         isOverwrite: Bool = true) async -> (isSuccess: Bool, error: String) {
        _ = type
        let code = await Task.detached(priority: .utility) {
            PTFileTransactionService.copy(sourcePath: fromeFilePath,
                                          destinationPath: toFilePath,
                                          overwrite: isOverwrite)
        }.value
        return fileTransactionResult(code, operation: "copy")
    }
    
    //MARK: 移动(文件夹/文件)的内容 到另外一个(文件夹/文件)，新的(文件夹/文件)如果存在就先删除再 移动
    ///移动(文件夹/文件)的内容 到另外一个(文件夹/文件)，新的(文件夹/文件)如果存在就先删除再 移动
    /// - Parameters:
    ///   - fromeFile: 被移动的文件路径
    ///   - toFile: 移动后的文件路径
    @discardableResult
    static func moveFile(type: MoveOrCopyType,
                         fromeFilePath: String,
                         toFilePath: String,
                         isOverwrite: Bool = true) async -> (isSuccess: Bool, error: String) {
        _ = type
        let code = await Task.detached(priority: .utility) {
            PTFileTransactionService.move(sourcePath: fromeFilePath,
                                          destinationPath: toFilePath,
                                          overwrite: isOverwrite)
        }.value
        return fileTransactionResult(code, operation: "move")
    }

    private static func fileTransactionResult(_ code: PTFileTransactionService.Code?,
                                              operation: String) -> (isSuccess: Bool, error: String) {
        let isCopy = operation == "copy"
        let successKey = isCopy ? "PT FileManager copy success" : "PT FileManager move success"
        let noPathKey = isCopy ? "PT FileManager copy no path" : "PT FileManager move no path"
        let failureKey = isCopy ? "PT FileManager copy fail" : "PT FileManager move fail"
        guard let code else {
            return (true, successKey.localized())
        }
        switch code {
        case .sourceMissing:
            return (false, noPathKey.localized())
        case .destinationExists:
            return (false, "PT FileManager transaction destination exists".localized())
        case .samePath:
            return (false, "PT FileManager transaction same path".localized())
        case .invalidTopology:
            return (false, "PT FileManager transaction invalid topology".localized())
        case .recoveryRequired(let stagingPath):
            return (false, "PT FileManager transaction needs recovery".localizedFormat(sanitizedFilePath(stagingPath)))
        case .partialCommit(let source, let destination):
            return (false, "PT FileManager transaction partially committed".localizedFormat(sanitizedFilePath(source), sanitizedFilePath(destination)))
        case .failed:
            return (false, failureKey.localized())
        }
    }

    /// Keep user-visible paths stable and avoid exposing the absolute home
    /// directory in a localized diagnostic message.
    private static func sanitizedFilePath(_ path: String) -> String {
        let normalized = URL(fileURLWithPath: path).standardizedFileURL.path
        let home = URL(fileURLWithPath: NSHomeDirectory()).standardizedFileURL.path
        if normalized == home {
            return "~"
        }
        if normalized.hasPrefix(home + "/") {
            return "~" + normalized.dropFirst(home.count)
        }
        return normalized
    }
    
    //MARK: 判断 (文件夹/文件) 是否存在
    ///判断文件或文件夹是否存在
    static func judgeFileOrFolderExists(filePath: String) -> Bool {
        let exist = fileManager.fileExists(atPath: filePath)
        // 查看文件夹是否存在，如果存在就直接读取，不存在就直接反空
        guard exist else {
            return false
        }
        return true
    }
    
    //MARK: 获取 (文件夹/文件) 的前一个路径
    ///获取 (文件夹/文件) 的前一个路径
    /// - Parameters:
    ///   - path: (文件夹/文件) 的路径
    /// - Returns: (文件夹/文件) 的前一个路径
    static func directoryAtPath(path: String) -> String {
        (path as NSString).deletingLastPathComponent
    }
    
    //MARK: 判断目录是否可读
    static func isReadableFile(path: String) -> Bool {
        fileManager.isReadableFile(atPath: path)
    }
    
    //MARK: 判断目录是否可写
    static func isWritableFile(path: String) -> Bool {
        fileManager.isWritableFile(atPath: path)
    }
    
    //MARK: 判断目录是否可执行
    static func isExecutableFile(path: String) -> Bool {
        fileManager.isExecutableFile(atPath: path)
    }
    
    //MARK: 判断目录是否可删除
    static func isDeletableFile(path: String) -> Bool {
        fileManager.isDeletableFile(atPath: path)
    }

    //MARK: 根据文件路径获取文件扩展类型
    ///根据文件路径获取文件扩展类型
    /// - Parameters:
    ///  - path: 文件路径
    /// - Returns: 文件扩展类型
    static func fileSuffixAtPath(path: String) -> String {
        URL(fileURLWithPath: path).pathExtension
    }
    
    //MARK: 根据文件路径获取文件名称，是否需要后缀
    ///根据文件路径获取文件名称，是否需要后缀
    /// - Parameters:
    ///   - path: 文件路径
    ///   - suffix: 是否需要后缀，默认需要
    /// - Returns: 文件名称
    static func fileName(path: String,
                         suffix: Bool = true) -> String {
        let fileName = URL(fileURLWithPath: path).lastPathComponent
        guard suffix else {
            // 删除后缀
            return URL(fileURLWithPath: fileName).deletingPathExtension().lastPathComponent
        }
        return fileName
    }
    
    //MARK: 对指定路径执行浅搜索，返回指定目录路径下的文件、子目录及符号链接的列表(只寻找一层)
    ///对指定路径执行浅搜索，返回指定目录路径下的文件、子目录及符号链接的列表(只寻找一层)
    /// - Parameter folderPath: 建搜索的lujing
    /// - Returns: 指定目录路径下的文件、子目录及符号链接的列表
    static func shallowSearchAllFiles(folderPath: String) -> Array<String>? {
        guard let contentsOfDirectoryArray = try? fileManager.contentsOfDirectory(atPath: folderPath) else {
            return nil
        }
        return contentsOfDirectoryArray
    }
    
    //MARK: 深度遍历，会递归遍历子文件夹（包括符号链接，所以要求性能的话用enumeratorAtPath）
    ///深度遍历，会递归遍历子文件夹（包括符号链接，所以要求性能的话用enumeratorAtPath）
    static func getAllFileNames(folderPath: String) -> Array<String>? {
        // 查看文件夹是否存在，如果存在就直接读取，不存在就直接反空
        guard judgeFileOrFolderExists(filePath: folderPath), let subPaths = fileManager.subpaths(atPath: folderPath) else {
            return nil
        }
        return subPaths
    }
    
    // MARK: 深度遍历，会递归遍历子文件夹（但不会递归符号链接）
    ///深度遍历，会递归遍历子文件夹（但不会递归符号链接）
    static func deepSearchAllFiles(folderPath: String) -> Array<Any>? {
        // 查看文件夹是否存在，如果存在就直接读取，不存在就直接反空
        guard judgeFileOrFolderExists(filePath: folderPath), let contentsOfPathArray = fileManager.enumerator(atPath: folderPath) else {
            return nil
        }
        return contentsOfPathArray.allObjects
    }

    /// Bounded, cancellable deep scan. Symbolic links are never followed.
    static func deepSearchAllFilesAsync(folderPath: String,
                                        maximumEntries: Int = 100_000) async throws -> [String] {
        let limit = max(1, min(maximumEntries, 1_000_000))
        let worker = Task.detached(priority: .utility) {
            try PTFileScanService.paths(at: folderPath, maximumEntries: limit)
        }
        return try await withTaskCancellationHandler(operation: {
            try await worker.value
        }, onCancel: {
            worker.cancel()
        })
    }
    
    //MARK: 计算单个 (文件夹/文件) 的大小，单位为字节(bytes) （没有进行转换的）
    ///计算单个 (文件夹/文件) 的大小，单位为字节 （没有进行转换的）
    /// - Parameters:
    ///  - filePath: (文件夹/文件) 路径
    /// - Returns: 单个文件或文件夹的大小
    static func fileOrDirectorySingleSizeAsync(filePath: String,
                                               maximumEntries: Int = 100_000) async throws -> UInt64 {
        let limit = max(1, min(maximumEntries, 1_000_000))
        let worker = Task.detached(priority: .utility) {
            try PTFileScanService.size(at: filePath, maximumEntries: limit)
        }
        return try await withTaskCancellationHandler(operation: {
            try await worker.value
        }, onCancel: {
            worker.cancel()
        })
    }

    //MARK: 计算 (文件夹/文件) 的大小（转换过的）
    ///计算 (文件夹/文件) 的大小
    /// - Parameters:
    ///   - path: (文件夹/文件) 的路径
    /// - Returns: (文件夹/文件) 的大小
    static func fileOrDirectorySizeAsync(path: String,
                                         maximumEntries: Int = 100_000) async throws -> String {
        let fileSize = try await fileOrDirectorySingleSizeAsync(filePath: path,
                                                                 maximumEntries: maximumEntries)
        return covertUInt64ToString(with: fileSize)
    }

    //MARK: 获取(文件夹/文件)属性集合
    ///获取(文件夹/文件)属性集合
    /// - Parameters:
    ///   - path: (文件夹/文件)路径
    /// - Returns: (文件夹/文件)属性集合
    @discardableResult
    static func fileAttributes(path: String) -> [FileAttributeKey : Any]? {
        do {
            let attributes = try fileManager.attributesOfItem(atPath: path)
            return attributes
        } catch _ {
            return nil
        }
        // key的列表如：
        /*
        public static let type:
        public static let size:
        public static let modificationDate:
        public static let referenceCount:
        public static let deviceIdentifier:
        public static let ownerAccountName:
        public static let groupOwnerAccountName:
        public static let posixPermissions:
        public static let systemNumber:
        public static let systemFileNumber:
        public static let extensionHidden:
        public static let hfsCreatorCode:
        public static let hfsTypeCode:
        public static let immutable:
        public static let appendOnly:
        public static let creationDate:
        public static let ownerAccountID:
        public static let groupOwnerAccountID:
        public static let busy:
        public static let protectionKey:
        public static let systemSize:
        public static let systemFreeSize:
        public static let systemNodes:
        public static let systemFreeNodes:
        */
    }
    
    //MARK: 文件/文件夹比较 是否一样
    ///文件/文件夹比较 是否一样
    static func isEqual(filePath1: String,
                        filePath2: String) -> Bool {
        // 先判断是否存在路径
        guard judgeFileOrFolderExists(filePath: filePath1), judgeFileOrFolderExists(filePath: filePath2) else {
            return false
        }
        // 下面比较用户文档中前面两个文件是否内容相同（该方法也可以用来比较目录）
        return fileManager.contentsEqual(atPath: filePath1, andPath: filePath2)
    }
}

// MARK: fileprivate
public extension PTPOP where Base: FileManager {
    
    //MARK: 计算文件大小：UInt64 -> String
    ///计算文件大小：UInt64 -> String
    /// - Parameter size: 文件的大小
    /// - Returns: 转换后的文件大小
    static func covertUInt64ToString(with size: UInt64) -> String {
        var convertedValue: Double = Double(size)
        var multiplyFactor = 0
        let tokens = ["bytes", "KB", "MB", "GB", "TB", "PB",  "EB",  "ZB", "YB"]
        while convertedValue > 1024 {
            convertedValue /= 1024
            multiplyFactor += 1
        }
        return String(format: "%4.2f %@", convertedValue, tokens[multiplyFactor])
    }
}

//MARK: 有关视频缩略图获取的扩展
//视频URL的类型
enum PTVideoUrlType {
    // 本地
    case local
    // 服务器
    case server
}

public extension PTPOP where Base: FileManager {
    
    //MARK: 通过本地(沙盒)视频文件路径获取截图
    ///通过本地(沙盒)视频文件路径获取截图
    /// - Parameters:
    ///   - videoPath: 视频在沙盒的路径
    ///   - preferredTrackTransform: 缩略图的方向
    /// - Returns: 视频的缩略图
    @MainActor
    static func getLocalVideoImage(videoPath: String,
                                   preferredTrackTransform: Bool = true) async -> UIImage? {
        //  获取截图
        return await getVideoImage(videoUrlSouceType: .local,
                                   path: videoPath,
                                   seconds: 1,
                                   preferredTimescale: 10,
                                   maximumSize: nil,
                                   preferredTrackTransform: preferredTrackTransform)
    }
    
    //MARK: 通过本地(沙盒)视频文件路径数组获取截图数组
    ///通过本地(沙盒)视频文件路径数组获取截图数组
    /// - Parameters:
    ///   - videoPaths: 视频在沙盒的路径数组
    ///   - preferredTrackTransform: 缩略图的方向
    /// - Returns: 视频的缩略图数组
    @MainActor
    static func getLocalVideoImages(videoPaths: [String],
                                    preferredTrackTransform: Bool = true) async -> [UIImage?] {
        //  获取截图
        var allImageArray: [UIImage?] = []
        for path in videoPaths {
            guard !Task.isCancelled else { break }
            let videoImage = await getVideoImage(videoUrlSouceType: .local,
                                                 path: path,
                                                 seconds: 1,
                                                 preferredTimescale: 10,
                                                 maximumSize: nil,
                                                 preferredTrackTransform: preferredTrackTransform)
            allImageArray.append(videoImage)
        }
        return allImageArray
    }
    
    //MARK: 通过网络视频文件路径获取截图
    ///通过网络视频文件路径获取截图
    /// - Parameters:
    ///   - videoPath: 视频在沙盒的路径
    ///   - videoImage:
    ///   - preferredTrackTransform: 缩略图的方向
    /// - Returns: 视频的缩略图
    static func getServerVideoImage(videoPath: String,
                                    videoImage: @escaping @MainActor @Sendable (UIImage?) -> Void,
                                    preferredTrackTransform: Bool = true) {
        // English: Use the async thumbnail service so network video generation does not block a task thread.
        // Español: Usa el servicio asíncrono para no bloquear un hilo de tareas al generar miniaturas de vídeo de red.
        // 中文：使用异步缩略图服务，避免生成网络视频缩略图时阻塞任务线程。
        guard let url = URL(string: videoPath) else {
            Task { @MainActor in
                videoImage(nil)
            }
            return
        }

        Task { @MainActor in
            let image = await PTVideoThumbnailService.imageAsync(for: url,
                                                                  at: 1,
                                                                  preferredTimescale: 10,
                                                                  maximumSize: nil,
                                                                  appliesPreferredTrackTransform: preferredTrackTransform)
            videoImage(image)
        }
    }
    
    // MARK: 异步获取网络视频截图 (async/await 扩展)
    static func getServerVideoImageAsync(videoPath: String, preferredTrackTransform: Bool = true) async -> UIImage? {
        guard let url = URL(string: videoPath) else { return nil }
        return await PTVideoThumbnailService.imageAsync(for: url,
                                                        at: 1,
                                                        preferredTimescale: 10,
                                                        maximumSize: nil,
                                                        appliesPreferredTrackTransform: preferredTrackTransform)
    }

    //MARK: 通过网络视频文件路径数组获取截图数组
    ///通过网络视频文件路径数组获取截图数组
    /// - Parameters:
    ///   - videoPaths: 视频在沙盒的路径数组
    ///   - videoImages:
    ///   - preferredTrackTransform: 缩略图的方向
    /// - Returns: 视频的缩略图数组
    static func getServerVideoImages(videoPaths: [String],
                                     videoImages: @escaping @MainActor @Sendable ([UIImage]) -> Void,
                                     preferredTrackTransform: Bool = true) {
        // English: Keep the input order while awaiting each canonical thumbnail request.
        // Español: Conserva el orden de entrada mientras espera cada solicitud canónica de miniatura.
        // 中文：按输入顺序等待统一缩略图请求，保证结果顺序稳定。
        Task { @MainActor in
            var allImageArray: [UIImage] = []
            for path in videoPaths {
                guard let url = URL(string: path),
                      let videoImage = await PTVideoThumbnailService.imageAsync(for: url,
                                                                                at: 1,
                                                                                preferredTimescale: 10,
                                                                                maximumSize: nil,
                                                                                appliesPreferredTrackTransform: preferredTrackTransform) else {
                    continue
                }
                if !Task.isCancelled {
                    allImageArray.append(videoImage)
                }
            }
            guard !Task.isCancelled else { return }
            videoImages(allImageArray)
        }
    }
    
    // MARK: 异步获取网络视频截图数组 (async/await 扩展)
    static func getServerVideoImagesAsync(videoPaths: [String], preferredTrackTransform: Bool = true) async -> [UIImage?] {
        return await withCheckedContinuation { continuation in
            getServerVideoImages(videoPaths: videoPaths, videoImages: { images in
                continuation.resume(returning: images)
            }, preferredTrackTransform: preferredTrackTransform)
        }
    }

    //MARK: 获取视频缩略图的共有方法
    ///获取视频缩略图的共有方法
    /// - Parameters:
    ///   - videoUrlSouceType: 视频来源类型
    ///   - path: 本地路径或者网络视频连接
    ///   - seconds: 取第几秒
    ///   - preferredTimescale: 一秒钟几帧
    ///   - maximumSize: 设置图片的最大size(分辨率)
    ///   - preferredTrackTransform: 设定缩略图的方向，如果不设定，可能会在视频旋转90/180/270°时，获取到的缩略图是被旋转过的，而不是正向的
    /// - Returns: 返回获取的图片
    @MainActor
    private static func getVideoImage(videoUrlSouceType: PTVideoUrlType = .local,
                                      path: String,
                                      seconds: Double = 1,
                                      preferredTimescale: CMTimeScale = 10,
                                      maximumSize: CGSize?,
                                      preferredTrackTransform: Bool = true) async -> UIImage? {
        var videoURL: URL?
        
        if videoUrlSouceType == .local {
            videoURL = URL(fileURLWithPath: path)
        } else {
            // 使用可选绑定代替强制解包
            guard let url = URL(string: path) else {
                PTNSLogConsole("无效的视频链接: \(path)", levelType: .error, loggerType: .fileManager)
                return nil
            }
            videoURL = url
        }
        
        guard let videoURL else { return nil }
        guard let image = await PTVideoThumbnailService.imageAsync(for: videoURL,
                                                                   at: seconds,
                                                                   preferredTimescale: preferredTimescale,
                                                                   maximumSize: maximumSize,
                                                                   appliesPreferredTrackTransform: preferredTrackTransform) else {
            PTNSLogConsole("获取缩略图失败", levelType: .error, loggerType: .fileManager)
            return nil
        }
        return image
    }
}
