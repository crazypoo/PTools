<!--
Current report metadata.
AUTO-GENERATED FILE.
Repository: crazypoo/PTools
Branch: master
Source revision: de8b0879687cee5db346a64d1dd734302fd3bf60
Source version: 6.0.1
Source inputs digest: 6a1b33ce0eb256c2725a34c725be56fa0c06da8419bbc7a9dd925c7095eb8ba5
Generator version: 1
Generator: Scripts/report_cache_inventory.rb
Generated at: 2026-12-25T07:23:43Z
-->

# PTools 当前缓存盘点

本报告标出缓存实现位置，后续优化必须同时记录所有者、线程边界、容量和清理策略。

| 位置 | 类型 | 代码行 |
| --- | --- | --- |
| PooToolsSource/Base/PTAudioCache.swift:25 | disk or custom cache | /// lifetime, not a wall-clock TTL, protects the published cache file. |
| PooToolsSource/Base/PTAudioCache.swift:99 | disk or custom cache | /// are never deleted by this cache; their owner remains responsible for them. |
| PooToolsSource/Base/PTAudioCache.swift:239 | disk or custom cache | // English: Derived durations use an explicit bounded cache policy. |
| PooToolsSource/Base/PTAudioCache.swift:245 | NSCache | private let durationCache: NSCache<NSString, NSNumber> = { |
| PooToolsSource/Base/PTAudioCache.swift:246 | NSCache | let cache = NSCache<NSString, NSNumber>() |
| PooToolsSource/Base/PTAudioCache.swift:247 | disk or custom cache | cache.countLimit = 256 |
| PooToolsSource/Base/PTAudioCache.swift:248 | disk or custom cache | cache.totalCostLimit = 256 * MemoryLayout<Float>.size |
| PooToolsSource/Base/PTAudioCache.swift:249 | disk or custom cache | return cache |
| PooToolsSource/Base/PTBaseDecorationFunction.swift:16 | disk or custom cache | // English: Cache the shadow geometry to avoid rebuilding the path on every layout pass. |
| PooToolsSource/Base/PTBaseViewController+Navigation.swift:79 | disk or custom cache | // English: Cache only the value signature and weak view identity used by the title adapters. |
| PooToolsSource/Base/PTBaseViewController+Navigation.swift:292 | disk or custom cache | // English: Cache only an expanded large-title compact row that satisfies the current content requirement. |
| PooToolsSource/Base/PTCollectionView.swift:132 | disk or custom cache | // English: Invalidate every geometry cache when a runtime layout contract changes. |
| PooToolsSource/Base/PTCollectionView.swift:868 | disk or custom cache | if let cache = heightCache.get(forKey: key) { |
| PooToolsSource/Base/PTCollectionView.swift:869 | disk or custom cache | return cache.doubleValue |
| PooToolsSource/Base/PTCollectionView.swift:1667 | disk or custom cache | if let cache = layoutCache.get(forKey: key) { |
| PooToolsSource/Base/PTCollectionView.swift:1668 | disk or custom cache | return cache |
| PooToolsSource/Base/PTCollectionView.swift:1778 | disk or custom cache | if let cache = waterfallCache[key] { |
| PooToolsSource/Base/PTCollectionView.swift:1779 | disk or custom cache | return (cache.items, cache.contentHeight) |
| PooToolsSource/Base/PTCollectionView.swift:2514 | disk or custom cache | // English: Invalidate only the geometry cache for the requested rows. |
| PooToolsSource/Base/PTCollectionViewLayoutSupport.swift:5 | disk or custom cache | //  English: Keep pure layout cache keys outside the collection-view facade. |
| PooToolsSource/Base/PTCollectionViewTypes.swift:10 | disk or custom cache | // English: Keep the reusable cache type separate from PTCollectionView's facade and layout code. |
| PooToolsSource/Base/PTCollectionViewTypes.swift:15 | NSCache | private let cache = NSCache<WrappedKey, Value>() |
| PooToolsSource/Base/PTCollectionViewTypes.swift:18 | disk or custom cache | cache.countLimit = max(0, countLimit) |
| PooToolsSource/Base/PTCollectionViewTypes.swift:22 | disk or custom cache | cache.setObject(value, forKey: WrappedKey(key)) |
| PooToolsSource/Base/PTCollectionViewTypes.swift:26 | disk or custom cache | cache.object(forKey: WrappedKey(key)) |
| PooToolsSource/Base/PTCollectionViewTypes.swift:30 | disk or custom cache | cache.removeObject(forKey: WrappedKey(key)) |
| PooToolsSource/Base/PTCollectionViewTypes.swift:34 | disk or custom cache | cache.removeAllObjects() |
| PooToolsSource/Base/PTCollectionViewTypes.swift:414 | disk or custom cache | // English: Own list layout caches outside PTCollectionView so cache policy can evolve independently. |
| PooToolsSource/Base/PTNavigationBarManager.swift:553 | disk or custom cache | // English: Do not cache a zero frame while UIKit is between layout states. |
| PooToolsSource/Base/PTNavigationBarManager.swift:889 | disk or custom cache | // English: Use only a geometry-validated compact row, then test measured fallbacks before caching. |
| PooToolsSource/Base/PTNavigationContentRowResolver.swift:99 | disk or custom cache | // English: Reject a thin or out-of-host row before it can become a cache entry. |
| PooToolsSource/Base/PTVideoCoverCache.swift:176 | disk or custom cache | /// Video file cache manager. |
| PooToolsSource/Base/PTVideoCoverCache.swift:278 | disk or custom cache | /// Video cover cache and thumbnail request coordinator. |
| PooToolsSource/Base/PTVideoCoverCache.swift:380 | disk or custom cache | // English: Keep thumbnail limits aligned with the shared cache contract. |
| PooToolsSource/Base/PTVideoCoverCache.swift:387 | NSCache | @MainActor private static let memoryCache: NSCache<NSString, UIImage> = { |
| PooToolsSource/Base/PTVideoCoverCache.swift:388 | NSCache | let cache = NSCache<NSString, UIImage>() |
| PooToolsSource/Base/PTVideoCoverCache.swift:389 | disk or custom cache | cache.countLimit = cachePolicy.countLimit |
| PooToolsSource/Base/PTVideoCoverCache.swift:390 | disk or custom cache | cache.totalCostLimit = cachePolicy.costLimit |
| PooToolsSource/Base/PTVideoCoverCache.swift:391 | disk or custom cache | return cache |
| PooToolsSource/Base/PTVideoCoverCache.swift:500 | disk or custom cache | /// Preserves the URL-only key used by the video file cache. |
| PooToolsSource/Base/PTVideoCoverCache.swift:509 | disk or custom cache | /// Writes a JPEG cache entry atomically on a utility task. |
| PooToolsSource/Base/PTVideoCoverCache.swift:531 | disk or custom cache | // English: Encode generated thumbnails away from UI work before writing the disk cache. |
| PooToolsSource/Base/PTVideoCoverCache.swift:546 | disk or custom cache | // Keep invalid dimensions out of integer conversion and make the cache key deterministic. |
| PooToolsSource/Base/PTVideoCoverCache.swift:560 | disk or custom cache | // English: Version the key because this cache now stores pixel-bounded covers. |
| PooToolsSource/Button/PTActionLayoutButton.swift:103 | disk or custom cache | // English: Cache the last layout size to avoid rebuilding identical constraints. |
| PooToolsSource/C7Collector/C7Collector.swift:77 | disk or custom cache | // English: Harbeth owns the shared texture cache and supplies it at conversion time. |
| PooToolsSource/C7Collector/C7Collector.swift:90 | disk or custom cache | // English: Let each Harbeth distribution provide its own shared texture cache. |
| PooToolsSource/Category/FileManager+PTEX.swift:24 | disk or custom cache | - 3.1、Library/Cache |
| PooToolsSource/Category/FileManager+PTEX.swift:27 | disk or custom cache | - 系统不会清理 cache 目录中的文件 |
| PooToolsSource/Category/FileManager+PTEX.swift:28 | disk or custom cache | - 就要求程序开发时, "必须提供 cache 目录的清理解决方案" |
| PooToolsSource/Category/NSImageView+PTEX.swift:74 | NSCache | cache = NSCache() |
| PooToolsSource/Category/NSImageView+PTEX.swift:243 | disk or custom cache | /// Update cache for the current imageView. |
| PooToolsSource/Category/NSImageView+PTEX.swift:251 | disk or custom cache | cache?.removeAllObjects() |
| PooToolsSource/Category/NSImageView+PTEX.swift:278 | disk or custom cache | if haveCache, let image = cache?.object(forKey: displayOrderIndex as AnyObject) as? NSImage { |
| PooToolsSource/Category/NSImageView+PTEX.swift:338 | disk or custom cache | cache?.removeAllObjects() |
| PooToolsSource/Category/NSImageView+PTEX.swift:370 | NSCache | /// Prepare the cache by adding every images of the gif to an NSCache object. |
| PooToolsSource/Category/NSImageView+PTEX.swift:372 | disk or custom cache | guard let cache = self.cache else { return } |
| PooToolsSource/Category/NSImageView+PTEX.swift:374 | disk or custom cache | cache.removeAllObjects() |
| PooToolsSource/Category/NSImageView+PTEX.swift:383 | disk or custom cache | cache.setObject(NSImage(cgImage: cgImage, size: .zero), forKey: i as AnyObject) |
| PooToolsSource/Category/NSImageView+PTEX.swift:489 | NSCache | private var cache: NSCache<AnyObject, AnyObject>? { |
| PooToolsSource/Category/NSImageView+PTEX.swift:490 | NSCache | get { return (objc_getAssociatedObject(self, AssociatedKeys.NSImageViewGIFCacheKey!) as? NSCache) } |
| PooToolsSource/Category/UIApplication+PTEX.swift:27 | disk or custom cache | PTNSLogConsole("Failed to delete launch screen cache: \(result.error)",levelType: .error,loggerType: .uiApplication) |
| PooToolsSource/Category/UIImageView+PTEX.swift:206 | NSCache | let frameCache = NSCache<AnyObject, AnyObject>() |
| PooToolsSource/Category/UIImageView+PTEX.swift:209 | disk or custom cache | cache = frameCache |
| PooToolsSource/Category/UIImageView+PTEX.swift:388 | disk or custom cache | /// Update cache for the current imageView. |
| PooToolsSource/Category/UIImageView+PTEX.swift:396 | disk or custom cache | cache?.removeAllObjects() |
| PooToolsSource/Category/UIImageView+PTEX.swift:423 | disk or custom cache | if haveCache, let image = cache?.object(forKey: displayOrderIndex as AnyObject) as? UIImage { |
| PooToolsSource/Category/UIImageView+PTEX.swift:488 | disk or custom cache | cache?.removeAllObjects() |
| PooToolsSource/Category/UIImageView+PTEX.swift:520 | NSCache | /// Prepare the cache by adding every images of the gif to an NSCache object. |
| PooToolsSource/Category/UIImageView+PTEX.swift:522 | disk or custom cache | guard let cache = self.cache else { return } |
| PooToolsSource/Category/UIImageView+PTEX.swift:523 | disk or custom cache | cache.removeAllObjects() |
| PooToolsSource/Category/UIImageView+PTEX.swift:533 | disk or custom cache | cache.setObject(image, forKey: i as AnyObject, cost: cost) |
| PooToolsSource/Category/UIImageView+PTEX.swift:550 | disk or custom cache | static var cache: UInt8 = 0 |
| PooToolsSource/Category/UIImageView+PTEX.swift:638 | NSCache | private var cache: NSCache<AnyObject, AnyObject>? { |
| PooToolsSource/Category/UIImageView+PTEX.swift:639 | NSCache | get { objc_getAssociatedObject(self, &AssociatedKeys.cache) as? NSCache } |
| PooToolsSource/Category/UIImageView+PTEX.swift:640 | disk or custom cache | set { objc_setAssociatedObject(self, &AssociatedKeys.cache, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) } |
| PooToolsSource/Core/BorderManager.swift:25 | disk or custom cache | // English: Cache the previous layer configuration for restoration. |
| PooToolsSource/Core/PTCacheStore.swift:1 | disk or custom cache | // English: This bounded actor is the shared cache contract for resource and computation caches. |
| PooToolsSource/Core/PTGCDManager.swift:51 | NSCache | // 用于保存定时器的 Task 引用，替代原有的 NSCache 和 DispatchSourceTimer |
| PooToolsSource/Core/PTGifManager.swift:220 | disk or custom cache | /// Check if this manager has cache for an imageView |
| PooToolsSource/Core/PTGifManager.swift:221 | disk or custom cache | /// - Parameter imageView: The image view we're searching cache for |
| PooToolsSource/Core/PTGifManager.swift:222 | disk or custom cache | /// - Returns : a boolean for wether we have cache for the imageView |
| PooToolsSource/Core/PTLoadImageFunction.swift:648 | disk or custom cache | // Prefer Kingfisher's embedded original bytes before asking the cache serializer for data. |
| PooToolsSource/Core/PTMediaCache.swift:11 | disk or custom cache | // English: Cache variants are part of the key so originals, thumbnails, GIF frames, and Live Photo resources never collide. |
| PooToolsSource/Core/PTMediaCache.swift:24 | disk or custom cache | // English: A stable cache key is derived from media identity and rendering intent, not Swift's randomized hashValue. |
| PooToolsSource/Core/PTMediaCache.swift:140 | disk or custom cache | // English: Callers holding a decoded/playing media file can pin its cache |
| PooToolsSource/Debug/CwlDemangle.swift:3484 | disk or custom cache | _ = printOptional(name.children.at(0), prefix: "lazy protocol witness table cache variable for type ") |
| PooToolsSource/Debug/CwlDemangle.swift:3551 | disk or custom cache | case .typeMetadataInstantiationCache: printFirstChild(name, prefix: "type metadata instantiation cache for ") |
| PooToolsSource/Debug/CwlDemangle.swift:3552 | disk or custom cache | case .typeMetadataInstantiationFunction: printFirstChild(name, prefix: "type metadata instantiation cache for ") |
| PooToolsSource/Debug/CwlDemangle.swift:3554 | disk or custom cache | case .typeMetadataLazyCache: printFirstChild(name, prefix: "lazy cache variable for type metadata for ") |
| PooToolsSource/DebugCategory/HTTPURLResponse+PTEX.swift:16 | disk or custom cache | if let cc = (allHeaderFields["Cache-Control"] as? String)?.lowercased(), |
| PooToolsSource/DebugCategory/URLCache+PTDebugEX.swift:2 | URLCache | //  URLCache+PTDebugEX.swift |
| PooToolsSource/DebugCategory/URLCache+PTDebugEX.swift:14 | URLCache | extension URLCache { |
| PooToolsSource/DebugCategory/URLCache+PTDebugEX.swift:16 | URLCache | static let customHttp: URLCache = { |
| PooToolsSource/DebugCategory/URLCache+PTDebugEX.swift:26 | URLCache | return URLCache( |
| PooToolsSource/DebugCategory/URLCache+PTDebugEX.swift:45 | URLCache | URLCache.cachedExtensions.contains(ext), |
| PooToolsSource/DebugCategory/URLCache+PTDebugEX.swift:60 | URLCache | URLCache.cacheIOQueue.async { |
| PooToolsSource/DebugCategory/URLCache+PTDebugEX.swift:68 | URLCache | return URLCache.cacheIOQueue.sync { |
| PooToolsSource/DebugCategory/URLCache+PTDebugEX.swift:69 | disk or custom cache | guard let cache = self.cachedResponse(for: request), |
| PooToolsSource/DebugCategory/URLCache+PTDebugEX.swift:70 | disk or custom cache | let info = cache.userInfo, |
| PooToolsSource/DebugCategory/URLCache+PTDebugEX.swift:77 | disk or custom cache | return cache |
| PooToolsSource/DebugLibs/PTLoadedImageTypes.swift:32 | disk or custom cache | return "Shared Cache / System Image" |
| PooToolsSource/DebugLibs/PTLoadedLibrariesViewModel.swift:120 | disk or custom cache | report += "- Shared Cache Candidates: \(diagnostics.sharedCacheCandidateCount)\n" |
| PooToolsSource/DebugNetwork/PTNetworkExporters.swift:92 | disk or custom cache | "cache": [:], |
| PooToolsSource/ImageEditor/PTEditImageToolEngine.swift:1450 | disk or custom cache | // English: Filter previews use an explicit bounded cache policy. |
| PooToolsSource/ImageEditor/PTEditImageToolEngine.swift:1456 | NSCache | private lazy var filterCache: NSCache<NSString, UIImage> = { |
| PooToolsSource/ImageEditor/PTEditImageToolEngine.swift:1457 | NSCache | let cache = NSCache<NSString, UIImage>() |
| PooToolsSource/ImageEditor/PTEditImageToolEngine.swift:1458 | disk or custom cache | cache.countLimit = filterCachePolicy.countLimit |
| PooToolsSource/ImageEditor/PTEditImageToolEngine.swift:1459 | disk or custom cache | cache.totalCostLimit = filterCachePolicy.costLimit |
| PooToolsSource/ImageEditor/PTEditImageToolEngine.swift:1460 | disk or custom cache | return cache |
| PooToolsSource/KingfisherSVG/Kingfisher+SVG.swift:24 | disk or custom cache | // It will be used when storing and retrieving the image to/from cache. |
| PooToolsSource/MessageKit/PTChatMapCell.swift:18 | NSCache | private static let snapshotCache: NSCache<NSString, UIImage> = { |
| PooToolsSource/MessageKit/PTChatMapCell.swift:19 | NSCache | let cache = NSCache<NSString, UIImage>() |
| PooToolsSource/MessageKit/PTChatMapCell.swift:20 | disk or custom cache | cache.countLimit = 48 |
| PooToolsSource/MessageKit/PTChatMapCell.swift:21 | disk or custom cache | cache.totalCostLimit = 16 * 1024 * 1024 |
| PooToolsSource/MessageKit/PTChatMapCell.swift:22 | disk or custom cache | return cache |
| PooToolsSource/NetWork/Network.swift:60 | disk or custom cache | case cache(String) |
| PooToolsSource/NetWork/Network.swift:88 | disk or custom cache | case .cache(let message): return "PT Network cache failed: \(message)" |
| PooToolsSource/NetWork/Network.swift:115 | disk or custom cache | case .cache: return 9999999912 |
| PooToolsSource/NetWork/Network.swift:300 | URLCache | urlConfiguration.urlCache = URLCache(memoryCapacity: configurationSnapshot.memoryCapacity, |
| PooToolsSource/NetWork/Network.swift:474 | disk or custom cache | // Configure cache/dedup identity at the execution boundary, not in API headers. |
| PooToolsSource/NetWork/Network.swift:510 | disk or custom cache | throw PTNetworkError.cache("cacheOnly 没有可用缓存 / cacheOnly has no usable entry / cacheOnly no tiene una entrada utilizable") |
| PooToolsSource/NetWork/Network.swift:608 | disk or custom cache | // Identity metadata affects local cache/dedup keys only. Never send it to a server. |
| PooToolsSource/NetWork/NetworkSupport.swift:1 | disk or custom cache | // English: Keep retry, cache, reachability, and upload support outside the Network facade. |
| PooToolsSource/NetWork/NetworkSupport.swift:240 | disk or custom cache | // English: A cache entry carries validators and freshness without exposing URLSession objects. |
| PooToolsSource/NetWork/NetworkSupport.swift:260 | NSCache | private let memoryCache = NSCache<NSString, NSData>() |
| PooToolsSource/NetWork/NetworkSupport.swift:269 | disk or custom cache | // English: Bound the in-memory cache so a large response cannot grow without limit. |
| PooToolsSource/NetWork/NetworkSupport.swift:289 | disk or custom cache | "pt-cache-miss", |
| PooToolsSource/NetWork/NetworkSupport.swift:295 | disk or custom cache | // English: Cache-control and revalidation headers must not change the resource identity. |
| PooToolsSource/NetWork/NetworkSupport.swift:388 | disk or custom cache | // English: Accept a caller-owned configuration so cache maintenance does not read Network.share. |
| PooToolsSource/NetWork/NetworkSupport.swift:435 | disk or custom cache | // English: Keep JSON and file operations off the cache actor while the actor owns only cache state. |
| PooToolsSource/NetWork/NetworkSupport.swift:444 | disk or custom cache | // English: Decode cache metadata on a utility executor before updating actor-owned memory state. |
| PooToolsSource/NetWork/NetworkSupport.swift:453 | disk or custom cache | // English: Read cache files without occupying the actor executor with synchronous file I/O. |
| PooToolsSource/NetWork/NetworkSupport.swift:462 | disk or custom cache | // English: Persist cache data on a background executor and keep the actor responsive. |
| PooToolsSource/NetWork/NetworkSupport.swift:497 | disk or custom cache | get { value(forHTTPHeaderField: "PT-Cache-Miss") == "true" } |
| PooToolsSource/NetWork/NetworkSupport.swift:498 | disk or custom cache | set { setValue(newValue ? "true" : "false", forHTTPHeaderField: "PT-Cache-Miss") } |
| PooToolsSource/NetWork/NetworkSupport.swift:519 | disk or custom cache | // English: Expose the default cache adapter so the public Network initializer can use it safely. |
| PooToolsSource/NetWork/NetworkSupport.swift:545 | disk or custom cache | if request.cachePolicyType == .networkElseCache, let cache = await NetworkCache.shared.read(request: request) { |
| PooToolsSource/NetWork/NetworkSupport.swift:546 | disk or custom cache | NotificationCenter.default.post(name: NSNotification.Name("PTNetworkCacheFallback"), object: cache) |
| PooToolsSource/NetWork/NetworkSupport.swift:552 | disk or custom cache | if response?.value(forHTTPHeaderField: "Cache-Control")?.lowercased().contains("no-store") == true { return } |
| PooToolsSource/NetWork/NetworkSupport.swift:578 | disk or custom cache | guard let cacheControl = response?.value(forHTTPHeaderField: "Cache-Control") else { return fallback } |
| PooToolsSource/NetWork/NetworkTypes.swift:229 | disk or custom cache | // English: Public, deterministic request identity for custom transports, cache adapters, |
| PooToolsSource/NetWork/NetworkTypes.swift:264 | disk or custom cache | /// A one-way identity suitable for logs, cache diagnostics, and metrics. |
| PooToolsSource/NetWork/NetworkTypes.swift:361 | disk or custom cache | /// Header names excluded from cache and in-flight request identity, not from the wire. |
| PooToolsSource/PDF/UIImage+PTpdfEX.swift:161 | disk or custom cache | // MARK: - Cache Public |
| PooToolsSource/PDF/UIImage+PTpdfEX.swift:167 | disk or custom cache | // English: PDF rendering cache limits follow the repository cache contract. |
| PooToolsSource/PDF/UIImage+PTpdfEX.swift:219 | disk or custom cache | // MARK: - Cache Private |
| PooToolsSource/PDF/UIImage+PTpdfEX.swift:222 | disk or custom cache | // MARK: - Memory Cache |
| PooToolsSource/PDF/UIImage+PTpdfEX.swift:223 | NSCache | @MainActor private static let imageCache: NSCache<NSString, UIImage> = { |
| PooToolsSource/PDF/UIImage+PTpdfEX.swift:224 | NSCache | let cache = NSCache<NSString, UIImage>() |
| PooToolsSource/PDF/UIImage+PTpdfEX.swift:225 | disk or custom cache | cache.countLimit = pdfCachePolicy.countLimit |
| PooToolsSource/PDF/UIImage+PTpdfEX.swift:226 | disk or custom cache | cache.totalCostLimit = pdfCachePolicy.costLimit |
| PooToolsSource/PDF/UIImage+PTpdfEX.swift:227 | disk or custom cache | return cache |
| PooToolsSource/PDF/UIImage+PTpdfEX.swift:240 | disk or custom cache | // MARK: - Disk Cache |
| PooToolsSource/PToolsConfiguration/PTRemoteConfigurationProviders.swift:198 | disk or custom cache | public let cache: any PTConfigurationProvider |
| PooToolsSource/PToolsConfiguration/PTRemoteConfigurationProviders.swift:199 | disk or custom cache | public init(remote: any PTConfigurationProvider, cache: any PTConfigurationProvider) { |
| PooToolsSource/PToolsConfiguration/PTRemoteConfigurationProviders.swift:200 | disk or custom cache | self.remote = remote; self.cache = cache |
| PooToolsSource/PToolsConfiguration/PTRemoteConfigurationProviders.swift:204 | disk or custom cache | catch { return try await cache.values(for: context) } |
| PooToolsSource/PToolsCore/PTCoreContracts.swift:5 | disk or custom cache | // English: Foundation-only contracts shared by logging, cache, and error adapters. |
| PooToolsSource/PToolsCore/PTCoreContracts.swift:40 | disk or custom cache | // English: Use a small typed cache contract instead of exposing a third-party cache type. |
| PooToolsSource/PToolsCore/PTCoreContracts.swift:53 | disk or custom cache | // English: The default memory cache is actor-isolated, bounded by ownership, and dependency-free. |
| PooToolsSource/PToolsCore/PTCoreValueTypes.swift:49 | disk or custom cache | // English: Shared cache values stay in the Foundation-only Core product so every target uses one contract. |
| PooToolsSource/PToolsCore/PTResourceBudget.swift:67 | disk or custom cache | // English: A temporary-file lease is the only permission a cache maintainer |
| PooToolsSource/PToolsDatabase/PTDatabase.swift:566 | disk or custom cache | return "file:ptools-\(UUID().uuidString)?mode=memory&cache=shared" |
| PooToolsSource/PToolsDebugMetricsUI/PTDebugMetricsTrackRenderer.swift:13 | disk or custom cache | // not once per visible track. Do not cache across trait changes. |
| PooToolsSource/PToolsHTTPFilePortal/PTHTTPFilePortal.swift:143 | disk or custom cache | "Cache-Control": "no-store, max-age=0", |
| PooToolsSource/PToolsHTTPFilePortal/PTHTTPFilePortal.swift:144 | disk or custom cache | "Pragma": "no-cache", |
| PooToolsSource/PToolsHTTPFilePortal/PTHTTPFilePortal.swift:420 | disk or custom cache | ? #"document.getElementById('uploadButton').addEventListener('click', upload); async function upload(){const input=document.getElementById('file');const file=input && input.files ? input.files[0] : null;if(!file)return;const response=await fetch('/api/upload?name='+encodeURIComponent(file.name),{method:'POST',body:file,cache:'no-store'});if(!response.ok)throw new Error('Upload failed');await refresh();input.value=''}"# |
| PooToolsSource/PToolsHTTPFilePortal/PTHTTPFilePortal.swift:439 | disk or custom cache | async function refresh(){const response=await fetch('/api/files',{cache:'no-store'});if(!response.ok)throw new Error('Unable to list files');renderFiles(await response.json())} |
| PooToolsSource/PToolsHTTPServer/PTHTTPTypes.swift:303 | disk or custom cache | .setting("no-cache", for: "Cache-Control") |
| PooToolsSource/PToolsLogging/Destinations/PTOSLogDestination.swift:39 | disk or custom cache | // English: Cache OSLog Logger instances so high-frequency logging does not recreate them. |
| PooToolsSource/PToolsLogging/Destinations/PTOSLogDestination.swift:44 | disk or custom cache | return loggerCache.withLock { cache in |
| PooToolsSource/PToolsLogging/Destinations/PTOSLogDestination.swift:45 | disk or custom cache | if let logger = cache[key] { |
| PooToolsSource/PToolsLogging/Destinations/PTOSLogDestination.swift:49 | disk or custom cache | cache[key] = logger |
| PooToolsSource/PToolsMediaCore/PTMediaCoreContracts.swift:182 | disk or custom cache | // English: Cache access is asynchronous and value-based, preventing feature modules from sharing mutable caches. |
| PooToolsSource/PToolsNetworkCore/PTNetworkTransport.swift:143 | disk or custom cache | /// A small URLSession transport. Authentication refresh, retry, caching and UI presentation |
| PooToolsSource/PToolsNetworkCore/PTNetworkTransport.swift:190 | disk or custom cache | /// cache-valid response; headless callers may opt out explicitly. |
| PooToolsSource/PToolsUIFoundation/PTRichTextBuilder.swift:21 | disk or custom cache | // English: This compatibility boundary is only for immutable matcher reuse; every cache access is serialized by the lock. |
| PooToolsSource/PToolsUIFoundation/PTRichTextCache.swift:3 | disk or custom cache | // Foundation matcher cache remains lock protected for value operations. |
| PooToolsSource/PToolsUIFoundation/PTRichTextCache.swift:17 | NSCache | private let regexCache = NSCache<NSString, NSRegularExpression>() |
| PooToolsSource/PToolsUIFoundation/PTRichTextCache.swift:18 | NSCache | private let detectorCache = NSCache<NSNumber, NSDataDetector>() |
| PooToolsSource/PToolsUIFoundation/PTRichTextCache.swift:186 | disk or custom cache | // English: UIKit may post notifications outside the actor; hop back before touching either cache. |
| PooToolsSource/PToolsUIFoundation/PTRichTextCache.swift:370 | disk or custom cache | // Stable enough for cache identity within and across process launches; it is |
| PooToolsSource/PToolsUIFoundation/PTRichTextMatcher.swift:1 | disk or custom cache | // English: Rich-text match rules and conflict policies remain value-only and independent from caching. |
| PooToolsSource/PToolsUIFoundation/PTRichTextMedia.swift:751 | NSCache | private let imageCache = NSCache<NSString, UIImage>() |
| PooToolsSource/PToolsUIFoundation/PTRichTextMedia.swift:752 | NSCache | private let posterCache = NSCache<NSString, UIImage>() |
| PooToolsSource/PToolsUIFoundation/PTRichTextMedia.swift:929 | disk or custom cache | // English: The poster renderer uses the bounded rich-text cache contract. |
| PooToolsSource/PToolsUIFoundation/PTRichTextMedia.swift:935 | NSCache | private static let cache: NSCache<NSString, UIImage> = { |
| PooToolsSource/PToolsUIFoundation/PTRichTextMedia.swift:936 | NSCache | let cache = NSCache<NSString, UIImage>() |
| PooToolsSource/PToolsUIFoundation/PTRichTextMedia.swift:937 | disk or custom cache | cache.countLimit = cachePolicy.countLimit |
| PooToolsSource/PToolsUIFoundation/PTRichTextMedia.swift:938 | disk or custom cache | cache.totalCostLimit = cachePolicy.costLimit |
| PooToolsSource/PToolsUIFoundation/PTRichTextMedia.swift:939 | disk or custom cache | return cache |
| PooToolsSource/PToolsUIFoundation/PTRichTextMedia.swift:952 | disk or custom cache | cache.removeAllObjects() |
| PooToolsSource/PToolsUIFoundation/PTRichTextMedia.swift:961 | disk or custom cache | if let cached = cache.object(forKey: key as NSString) { |
| PooToolsSource/PToolsUIFoundation/PTRichTextMedia.swift:1021 | disk or custom cache | cache.setObject(rendered, forKey: key as NSString) |
| PooToolsSource/PhotoPicker/PTMediaLibListModel.swift:449 | disk or custom cache | // English: Cache the result of the asynchronous public PhotoKit size request for final selection validation. |
| PooToolsSource/PhotoPicker/PTMediaLibView.swift:1212 | disk or custom cache | message: "Save to cache failed", |
| PooToolsSource/PhotoPicker/PTMediaLibView.swift:1215 | disk or custom cache | PTAlertTipsViewController.tipsAlertShow(title: "Error", subtitle: "Save to cache failed", icon: .Error) |
| PooToolsSource/PhotoPicker/PTMediaLibView.swift:1223 | disk or custom cache | // English: Remove the exported cache file after PhotoKit has finished reading it. |
| PooToolsSource/PhotoPicker/PTMediaLibView.swift:1263 | disk or custom cache | // MARK: - Cache Helper |
| PooToolsSource/PhotoPicker/PTMediaLibView.swift:1277 | disk or custom cache | PTNSLogConsole("Video cache export failed: \(String(describing: error))") |
| PooToolsSource/Picker/PTTreePickerLayoutMetrics.swift:7 | disk or custom cache | // English: Hashable, finite metric identity for TreePicker layout caching. |
| PooToolsSource/Router/PTRouterServiceManager.swift:159 | disk or custom cache | // MARK: - Service Clean Cache |
| PooToolsSource/SegmentControl/PTPageContainer.swift:1 | disk or custom cache | // English: Owns loaded page views, lifecycle callbacks and stable-ID cache policy. |
| PooToolsSource/SegmentControl/PTPageContainer.swift:19 | disk or custom cache | /// English: A lazy, stable-ID horizontal page container that owns page lifecycle and cache policy. |
| PooToolsSource/SegmentControl/PTPageContainer.swift:219 | disk or custom cache | /// English: Returns whether a page is currently held by the container cache. |
| PooToolsSource/SegmentControl/PTSegmentedTypes.swift:495 | disk or custom cache | /// English: Cache policy for lazy pages. |
| PooToolsSource/SideMenuControl/PTSideMenuControl.swift:758 | disk or custom cache | open func cache(viewControllerGenerator: @escaping () -> UIViewController?, with identifier: String) { |
| PooToolsSource/SideMenuControl/PTSideMenuControl.swift:762 | disk or custom cache | open func cache(viewController: UIViewController, with identifier: String) { |
