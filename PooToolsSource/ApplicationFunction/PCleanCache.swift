//
//  PCleanCache.swift
//  Diou
//
//  Created by ken lam on 2021/10/8.
//  Copyright © 2021 DO. All rights reserved.
//

import UIKit
#if canImport(SDWebImage)
import SDWebImage
#endif
import Kingfisher

@objcMembers
public class PCleanCache: NSObject {
    
    // MARK: - 获取缓存容量
    /// 获取缓存容量 (并发计算，不阻塞主线程)
    /// - Returns: 容量字符串 (如 "12.5 MB")
    @MainActor
    public class func getCacheSize() async -> String {
        // Only count cache owners that this API can safely coordinate. The
        // application Caches root may contain active downloads, credentials,
        // or another SDK's working files and is not a disposable bucket.
        async let mediaSizeTask = calculateMediaCacheSize()
        
        // 2. 异步并发获取 SDWebImage 缓存
        #if canImport(SDWebImage)
        async let sdSizeTask = Task.detached(priority: .background) {
            return Int64(SDImageCache.shared.totalDiskSize())
        }.value
        #else
        async let sdSizeTask: Int64 = 0
        #endif
        
        // 3. 异步并发获取 Kingfisher 缓存
        async let kfSizeTask = Task.detached(priority: .background) {
            do {
                return try await Int64(ImageCache.default.diskStorageSize)
            } catch {
                PTNSLogConsole("Kingfisher Size Error: \(error)", levelType: .error, loggerType: .cleanCache)
                return Int64(0)
            }
        }.value
        
        // 同时等待三个结果返回并求和
        let (mediaSize, sdSize, kfSize) = await (mediaSizeTask, sdSizeTask, kfSizeTask)
        let totalSizeBytes = mediaSize + sdSize + kfSize
        
        return formatSize(totalSizeBytes)
    }
    
    // MARK: - 清理缓存
    /// 清理所有缓存 (并发清理)
    /// - Returns: 是否有清理动作发生
    @MainActor
    public class func clearCaches() async -> Bool {
        // Each owner clears only its own storage. In particular, PTMediaCache
        // performs its lease checks inside its actor instead of allowing this
        // convenience API to recursively delete the Caches root.
        async let mediaFlagTask = clearMediaCache()
        
        // 2. 并发清理 SDWebImage
        #if canImport(SDWebImage)
        async let sdFlagTask: Bool = await withCheckedContinuation { continuation in
            let before = Int64(SDImageCache.shared.totalDiskSize())
            SDImageCache.shared.clearDisk {
                let after = Int64(SDImageCache.shared.totalDiskSize())
                continuation.resume(returning: after < before)
            }
        }
        #else
        async let sdFlagTask: Bool = false
        #endif
        
        // 3. 并发清理 Kingfisher
        async let kfFlagTask: Bool = {
            let before = (try? await Int64(ImageCache.default.diskStorageSize)) ?? 0
            await ImageCache.default.clearDiskCache()
            let after = (try? await Int64(ImageCache.default.diskStorageSize)) ?? before
            return after < before
        }()
        
        // 等待所有清理任务完成
        let (mediaFlag, sdFlag, kfFlag) = await (mediaFlagTask, sdFlagTask, kfFlagTask)
        
        // 只要有一个清理成功，就返回 true
        return mediaFlag || sdFlag || kfFlag
    }
    
    // MARK: - 私有方法
    
    /// 高效计算本地缓存大小 (移至后台线程，适配 Swift 6)
    private class func calculateMediaCacheSize() async -> Int64 {
        // 使用 detached 将重度 I/O 任务剥离出当前 Actor (MainActor)
        return await Task.detached(priority: .background) {
            var totalSize: Int64 = 0

            guard let cachesURL = FileManager.default.urls(for: .cachesDirectory,
                                                            in: .userDomainMask).first else {
                return 0
            }
            let cacheURL = cachesURL.appendingPathComponent("PTMediaCache", isDirectory: true)
            
            let resourceKeys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey]
            
            guard let enumerator = FileManager.default.enumerator(
                at: cacheURL,
                includingPropertiesForKeys: resourceKeys,
                options: [.skipsHiddenFiles]
            ) else {
                return 0
            }
            
            // 🌟 修复点：使用 while let 和 nextObject() 替代 for case let
            // 这是 Swift 6 下遍历 DirectoryEnumerator 最安全、最标准的方式
            while let fileURL = enumerator.nextObject() as? URL {
                // 跳过 .DS_Store 等文件
                if fileURL.lastPathComponent.contains(".DS") { continue }
                
                do {
                    let resourceValues = try fileURL.resourceValues(forKeys: Set(resourceKeys))
                    // 确保是普通文件且有大小
                    if resourceValues.isRegularFile == true, let fileSize = resourceValues.fileSize {
                        totalSize += Int64(fileSize)
                    }
                } catch {
                    // 单个文件读取失败不中断整体流程
                    continue
                }
            }
            
            return totalSize
        }.value
    }

    /// 清理 PTools 自己的媒体缓存；租约和在途资源由 PTMediaCache actor 决定。
    private class func clearMediaCache() async -> Bool {
        await PTMediaCache.shared.clearUnleasedEntries() > 0
    }
    
    /// 使用系统原生格式化器，性能最好且符合国际化标准
    private class func formatSize(_ size: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useBytes, .useKB, .useMB, .useGB]
        formatter.countStyle = .file // .file 会使用 1000 进制 (Apple 标准), 如果你想用 1024 进制，使用 .memory
        return formatter.string(fromByteCount: size)
    }
}
