// English: Local file portal built on top of the native PTools HTTP server.
// Español: Portal local de archivos construido sobre el servidor HTTP nativo de PTools.
// 中文：基于 PTools 原生 HTTP Server 的本地文件门户。

import Foundation
#if SWIFT_PACKAGE
import PToolsHTTPServer
#endif

public struct PTHTTPFilePortalConfiguration: Sendable {
    public let rootDirectory: URL
    public var allowsUpload: Bool
    public var allowsDownload: Bool
    public var allowsDelete: Bool
    public var allowsCreateDirectory: Bool
    public var allowsRename: Bool
    public var allowedFileExtensions: Set<String>
    public var maximumUploadBytes: Int64
    public var sessionToken: String?
    public var sessionTokenExpiresAt: Date?
    public var allowsOverwrite: Bool
    public let maximumListItems: Int
    public let maximumListBytes: Int

    public init(rootDirectory: URL, allowsUpload: Bool = false, allowsDownload: Bool = true,
                allowsDelete: Bool = false, allowsCreateDirectory: Bool = false, allowsRename: Bool = false,
                allowedFileExtensions: Set<String> = [], maximumUploadBytes: Int64 = 256 * 1024 * 1024,
                sessionToken: String? = nil, sessionTokenExpiresAt: Date? = nil,
                allowsOverwrite: Bool = false,
                maximumListItems: Int = 1_000,
                maximumListBytes: Int = 4 * 1024 * 1024) {
        self.rootDirectory = rootDirectory.standardizedFileURL
        self.allowsUpload = allowsUpload
        self.allowsDownload = allowsDownload
        self.allowsDelete = allowsDelete
        self.allowsCreateDirectory = allowsCreateDirectory
        self.allowsRename = allowsRename
        self.allowedFileExtensions = Set(allowedFileExtensions.map { $0.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".")) })
        self.maximumUploadBytes = max(1, maximumUploadBytes)
        self.sessionToken = sessionToken
        self.sessionTokenExpiresAt = sessionTokenExpiresAt
        self.allowsOverwrite = allowsOverwrite
        self.maximumListItems = min(max(1, maximumListItems), 100_000)
        self.maximumListBytes = min(max(16 * 1024, maximumListBytes), 32 * 1024 * 1024)
    }

    // English: Preserve the 5.x initializer shape without restoring its unsafe upload default.
    // Español: Conserva la forma del inicializador 5.x sin restaurar su valor de carga inseguro.
    // 中文：保留 5.x 初始化器形状，但不恢复旧版本不安全的上传默认值。
    public init(rootDirectory: URL, allowsUpload: Bool, allowsDownload: Bool,
                allowsDelete: Bool, allowsCreateDirectory: Bool, allowsRename: Bool,
                allowedFileExtensions: Set<String>, maximumUploadBytes: Int64,
                sessionToken: String?) {
        self.init(rootDirectory: rootDirectory,
                  allowsUpload: allowsUpload,
                  allowsDownload: allowsDownload,
                  allowsDelete: allowsDelete,
                  allowsCreateDirectory: allowsCreateDirectory,
                  allowsRename: allowsRename,
                  allowedFileExtensions: allowedFileExtensions,
                  maximumUploadBytes: maximumUploadBytes,
                  sessionToken: sessionToken,
                  sessionTokenExpiresAt: nil,
                  allowsOverwrite: false)
    }

    /// Generates a URL-safe token suitable for a short-lived local portal session.
    public static func generateSessionToken(byteCount: Int = 32) -> String {
        var generator = SystemRandomNumberGenerator()
        let count = min(max(PTHTTPFilePortalTokenPolicy.minimumByteCount, byteCount),
                        PTHTTPFilePortalTokenPolicy.maximumByteCount)
        let bytes = (0..<count).map { _ in
            UInt8.random(in: UInt8.min...UInt8.max, using: &generator)
        }
        return Data(bytes)
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .trimmingCharacters(in: CharacterSet(charactersIn: "="))
    }
}

public actor PTHTTPFilePortal {
    public let server: PTHTTPServer
    public let configuration: PTHTTPFilePortalConfiguration

    private var routesInstalled = false
    private let bindScope: PTHTTPBindScope

    public init(configuration: PTHTTPFilePortalConfiguration,
                serverConfiguration: PTHTTPServerConfiguration = PTHTTPServerConfiguration()) {
        self.configuration = configuration
        bindScope = serverConfiguration.bindScope
        var effectiveConfiguration = serverConfiguration
        effectiveConfiguration.maxBodyBytes = max(effectiveConfiguration.maxBodyBytes, configuration.maximumUploadBytes)
        effectiveConfiguration.bodyFileThreshold = min(effectiveConfiguration.bodyFileThreshold, effectiveConfiguration.maxBodyBytes)
        server = PTHTTPServer(configuration: effectiveConfiguration)
    }

    public func start() async throws -> PTHTTPServerEndpoint {
        try validateConfiguration()
        try FileManager.default.createDirectory(at: configuration.rootDirectory, withIntermediateDirectories: true)
        if !routesInstalled {
            await installRoutes()
            routesInstalled = true
        }
        return try await server.start()
    }

    public func stop() async { await server.stop() }
    public func forceStop() async { await server.forceStop() }
    public func metrics() async -> PTHTTPServerMetrics { await server.currentMetrics() }

    private func installRoutes() async {
        await server.get("/") { [weak self] request in
            guard let self else { return .error(.serviceUnavailable) }
            return await self.indexResponse(request)
        }
        await server.get("/api/files") { [weak self] request in
            guard let self else { return .error(.serviceUnavailable) }
            return await self.listResponse(request)
        }
        await server.get("/download/*path") { [weak self] request in
            guard let self else { return .error(.serviceUnavailable) }
            return await self.downloadResponse(request)
        }
        await server.post("/api/upload") { [weak self] request in
            guard let self else { return .error(.serviceUnavailable) }
            return await self.uploadResponse(request)
        }
        await server.post("/api/directories") { [weak self] request in
            guard let self else { return .error(.serviceUnavailable) }
            return await self.createDirectoryResponse(request)
        }
        await server.patch("/api/files/*path") { [weak self] request in
            guard let self else { return .error(.serviceUnavailable) }
            return await self.renameResponse(request)
        }
        await server.delete("/api/files/*path") { [weak self] request in
            guard let self else { return .error(.serviceUnavailable) }
            return await self.deleteResponse(request)
        }
    }

    private func indexResponse(_ request: PTHTTPRequest) -> PTHTTPResponse {
        guard authorized(request, allowQueryBootstrap: true) else { return .error(.unauthorized) }
        var headers = PTHTTPHeaders([
            "Content-Type": "text/html; charset=utf-8",
            "Cache-Control": "no-store, max-age=0",
            "Pragma": "no-cache",
            "Referrer-Policy": "no-referrer",
            "Content-Security-Policy": "default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; connect-src 'self'; base-uri 'none'; frame-ancestors 'none'"
        ])
        if let token = bootstrapCookieToken(from: request) {
            headers = headers.setting("PToolsPortalToken=\(token); Path=/; HttpOnly; SameSite=Strict", for: "Set-Cookie")
        }
        return PTHTTPResponse(status: .ok, headers: headers,
                              body: .text(Self.indexHTML(uploadEnabled: configuration.allowsUpload)))
    }

    private func listResponse(_ request: PTHTTPRequest) async -> PTHTTPResponse {
        guard authorized(request) else { return .error(.unauthorized) }
        let offset = max(0, Int(request.query["offset"] ?? "0") ?? 0)
        let requestedLimit = max(1, Int(request.query["limit"] ?? "\(configuration.maximumListItems)") ?? configuration.maximumListItems)
        let page = listFiles(at: configuration.rootDirectory,
                             offset: offset,
                             limit: min(requestedLimit, configuration.maximumListItems))
        do {
            var response = try PTHTTPResponse.json(page.items)
            response.headers = response.headers
                .setting(String(offset), for: "X-PTools-List-Offset")
                .setting(String(page.items.count), for: "X-PTools-List-Count")
                .setting(page.hasMore ? "true" : "false", for: "X-PTools-List-Has-More")
            return response
        }
        catch { return .error(.internalServerError) }
    }

    private func downloadResponse(_ request: PTHTTPRequest) async -> PTHTTPResponse {
        guard authorized(request) else { return .error(.unauthorized) }
        guard configuration.allowsDownload else { return .error(.forbidden) }
        guard let path = normalizedRelativePath(request.parameters["path"] ?? ""), !path.isEmpty, safeURL(for: path) != nil else {
            return .error(.forbidden)
        }
        let handler = PTHTTPStaticFileHandler(root: configuration.rootDirectory, indexFile: nil, symlinkPolicy: .deny)
        return (try? await handler.handle(request: request)) ?? .error(.notFound)
    }

    private func uploadResponse(_ request: PTHTTPRequest) -> PTHTTPResponse {
        guard authorized(request) else { return .error(.unauthorized) }
        guard configuration.allowsUpload else { return .error(.forbidden) }
        guard let byteCount = try? request.body.checkedByteCount() else {
            return .error(.internalServerError)
        }
        guard byteCount <= configuration.maximumUploadBytes else { return .error(.requestEntityTooLarge) }
        let requestedName = request.query["name"] ?? "upload-\(UUID().uuidString)"
        guard let name = sanitizedFileName(requestedName), let destination = safeURL(for: name), !isRoot(destination) else {
            return .error(.badRequest)
        }
        guard isAllowedExtension(name) else { return .error(.forbidden) }
        do {
            try commitUpload(request.body, to: destination, relativePath: name)
            return .text("uploaded", status: .created)
        } catch UploadError.conflict {
            return .error(.conflict)
        } catch MutationError.unsafePath {
            return .error(.forbidden)
        } catch {
            return .error(.internalServerError)
        }
    }

    private func deleteResponse(_ request: PTHTTPRequest) -> PTHTTPResponse {
        guard authorized(request) else { return .error(.unauthorized) }
        guard configuration.allowsDelete else { return .error(.forbidden) }
        guard let path = normalizedRelativePath(request.parameters["path"] ?? ""),
              !path.isEmpty, safeURL(for: path) != nil else {
            return .error(.forbidden)
        }
        do {
            let target = try mutationURL(for: path, mustExist: true)
            try FileManager.default.removeItem(at: target)
            return PTHTTPResponse(status: .noContent)
        } catch MutationError.notFound {
            return .error(.notFound)
        } catch MutationError.unsafePath {
            return .error(.forbidden)
        } catch {
            return .error(.internalServerError)
        }
    }

    private func createDirectoryResponse(_ request: PTHTTPRequest) -> PTHTTPResponse {
        guard authorized(request) else { return .error(.unauthorized) }
        guard configuration.allowsCreateDirectory else { return .error(.forbidden) }
        guard let relativePath = request.query["path"],
              let path = normalizedRelativePath(relativePath), !path.isEmpty,
              let url = safeURL(for: path), !isRoot(url) else { return .error(.badRequest) }
        do {
            let target = try mutationURL(for: path, mustExist: false)
            if FileManager.default.fileExists(atPath: target.path) { return .error(.conflict) }
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: target.deletingLastPathComponent().path,
                                                 isDirectory: &isDirectory), isDirectory.boolValue else {
                return .error(.notFound)
            }
            try FileManager.default.createDirectory(at: target, withIntermediateDirectories: false)
            return .text("created", status: .created)
        } catch MutationError.unsafePath {
            return .error(.forbidden)
        } catch MutationError.notFound {
            return .error(.notFound)
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            return .error(.notFound)
        } catch {
            return .error(.internalServerError)
        }
    }

    private func renameResponse(_ request: PTHTTPRequest) -> PTHTTPResponse {
        guard authorized(request) else { return .error(.unauthorized) }
        guard configuration.allowsRename else { return .error(.forbidden) }
        guard let rawSourcePath = request.parameters["path"],
              let sourcePath = normalizedRelativePath(rawSourcePath),
              let newName = request.query["name"],
              let sanitizedName = sanitizedFileName(newName),
              let destinationPath = siblingPath(for: sourcePath, name: sanitizedName),
              safeURL(for: sourcePath) != nil,
              safeURL(for: destinationPath) != nil else { return .error(.badRequest) }
        do {
            let source = try mutationURL(for: sourcePath, mustExist: true)
            let destination = try mutationURL(for: destinationPath, mustExist: false)
            if FileManager.default.fileExists(atPath: destination.path) { return .error(.conflict) }
            try FileManager.default.moveItem(at: source, to: destination)
            return PTHTTPResponse(status: .noContent)
        } catch MutationError.notFound {
            return .error(.notFound)
        } catch MutationError.unsafePath {
            return .error(.forbidden)
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            return .error(.notFound)
        } catch {
            return .error(.internalServerError)
        }
    }

    private func authorized(_ request: PTHTTPRequest, allowQueryBootstrap: Bool = false) -> Bool {
        guard let sessionToken = configuration.sessionToken else { return bindScope == .loopback }
        let candidates = [
            bearerToken(from: request.headers.firstValue(for: "Authorization")),
            cookieToken(from: request.headers.firstValue(for: "Cookie")),
            allowQueryBootstrap ? request.query["token"] : nil
        ].compactMap { $0 }
        // Validate untrusted candidates before allocating comparison buffers.
        // This keeps query/header input bounded and rejects malformed tokens
        // before comparing them with the configured secret.
        return candidates.contains { candidate in
            guard isValidSessionToken(candidate) else { return false }
            return constantTimeEqual(candidate, sessionToken)
        }
    }

    private func safeURL(for relativePath: String) -> URL? {
        guard let path = normalizedRelativePath(relativePath) else { return nil }
        let root = configuration.rootDirectory.resolvingSymlinksInPath().standardizedFileURL
        var target = root
        for component in path.split(separator: "/", omittingEmptySubsequences: true) {
            target.appendPathComponent(String(component), isDirectory: false)
            if FileManager.default.fileExists(atPath: target.path),
               (try? FileManager.default.destinationOfSymbolicLink(atPath: target.path)) != nil {
                return nil
            }
        }
        let resolved = target.resolvingSymlinksInPath().standardizedFileURL
        guard resolved.path == root.path || resolved.path.hasPrefix(root.path + "/") else { return nil }
        return target.standardizedFileURL
    }

    private func normalizedRelativePath(_ value: String) -> String? {
        let path = value.removingPercentEncoding ?? value
        guard !path.contains("\0"), !path.hasPrefix("/"), !path.contains("\\") else { return nil }
        guard !path.isEmpty else { return "" }
        let components = path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard components.allSatisfy({ component in
            !component.isEmpty && component != "." && component != ".." &&
            !component.unicodeScalars.contains(where: { $0.value < 0x20 })
        }) else { return nil }
        return components.joined(separator: "/")
    }

    private func sanitizedFileName(_ value: String) -> String? {
        guard let path = normalizedRelativePath(value), !path.isEmpty, !path.contains("/") else { return nil }
        return path
    }

    private func isAllowedExtension(_ name: String) -> Bool {
        configuration.allowedFileExtensions.isEmpty || configuration.allowedFileExtensions.contains(URL(fileURLWithPath: name).pathExtension.lowercased())
    }

    private struct FileListPage {
        let items: [PTHTTPFilePortalItem]
        let hasMore: Bool
    }

    private func listFiles(at directory: URL, offset: Int, limit: Int) -> FileListPage {
        let fileManager = FileManager.default
        let rootPath = directory.standardizedFileURL.path
        let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey]
        guard let enumerator = fileManager.enumerator(at: directory,
                                                       includingPropertiesForKeys: keys,
                                                       options: [.skipsHiddenFiles, .skipsPackageDescendants]) else {
            return FileListPage(items: [], hasMore: false)
        }
        var candidates: [PTHTTPFilePortalItem] = []
        var byteBudget = 0
        var hasMore = false
        while let url = enumerator.nextObject() as? URL {
            guard url.deletingLastPathComponent().standardizedFileURL.path == rootPath else {
                enumerator.skipDescendants()
                continue
            }
            enumerator.skipDescendants()
            guard safeURL(for: url.lastPathComponent) != nil else { continue }
            let values = try? url.resourceValues(forKeys: Set(keys))
            let isDirectory = values?.isDirectory == true
            guard isDirectory || values?.fileSize != nil else { continue }
            let size = max(0, Int64(values?.fileSize ?? 0))
            let estimatedBytes = url.lastPathComponent.utf8.count + 64
            let candidateLimit: Int
            if offset >= configuration.maximumListItems {
                candidateLimit = configuration.maximumListItems
            } else {
                candidateLimit = min(configuration.maximumListItems, offset + limit)
            }
            if candidates.count >= candidateLimit || byteBudget + estimatedBytes > configuration.maximumListBytes {
                hasMore = true
                break
            }
            byteBudget += estimatedBytes
            candidates.append(PTHTTPFilePortalItem(name: url.lastPathComponent,
                                                   path: url.lastPathComponent,
                                                   isDirectory: isDirectory,
                                                   byteCount: size))
        }
        candidates.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        let items = Array(candidates.dropFirst(min(offset, candidates.count)).prefix(limit))
        if items.isEmpty || offset >= candidates.count { hasMore = false }
        return FileListPage(items: items, hasMore: hasMore)
    }

    private enum UploadError: Error { case conflict }
    private enum MutationError: Error { case conflict, notFound, unsafePath }

    private func commitUpload(_ body: PTHTTPRequestBody, to destination: URL, relativePath: String) throws {
        let fileManager = FileManager.default
        guard let validatedDestination = try? mutationURL(for: relativePath, mustExist: false),
              validatedDestination.standardizedFileURL == destination.standardizedFileURL else {
            throw MutationError.unsafePath
        }
        let destination = validatedDestination
        if fileManager.fileExists(atPath: destination.path), !configuration.allowsOverwrite {
            throw UploadError.conflict
        }
        var isDirectory: ObjCBool = false
        if fileManager.fileExists(atPath: destination.path, isDirectory: &isDirectory), isDirectory.boolValue {
            throw UploadError.conflict
        }

        let temporary = destination.deletingLastPathComponent()
            .appendingPathComponent(".pt-upload-\(UUID().uuidString).tmp")
        defer { try? fileManager.removeItem(at: temporary) }
        switch body {
        case .empty:
            try Data().write(to: temporary, options: .atomic)
        case .data(let data):
            try data.write(to: temporary, options: .atomic)
        case .file(let url):
            let values = try? url.resourceValues(forKeys: [.isDirectoryKey])
            guard fileManager.fileExists(atPath: url.path), values?.isDirectory != true else {
                throw CocoaError(.fileNoSuchFile)
            }
            try fileManager.copyItem(at: url, to: temporary)
        }
        if fileManager.fileExists(atPath: destination.path) {
            _ = try fileManager.replaceItemAt(destination, withItemAt: temporary, backupItemName: nil, options: .usingNewMetadataOnly)
        } else {
            try fileManager.moveItem(at: temporary, to: destination)
        }
    }

    private func mutationURL(for relativePath: String, mustExist: Bool) throws -> URL {
        guard let normalized = normalizedRelativePath(relativePath),
              !normalized.isEmpty,
              let target = safeURL(for: normalized),
              !isRoot(target) else {
            throw MutationError.unsafePath
        }
        let parentPath = normalized.split(separator: "/", omittingEmptySubsequences: true).dropLast().joined(separator: "/")
        let rootPath = configuration.rootDirectory.resolvingSymlinksInPath().standardizedFileURL.path
        guard let parent = safeURL(for: String(parentPath)),
              parent.resolvingSymlinksInPath().standardizedFileURL.path == rootPath ||
              parent.resolvingSymlinksInPath().standardizedFileURL.path.hasPrefix(rootPath + "/") else {
            throw MutationError.unsafePath
        }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: parent.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw MutationError.notFound
        }
        if mustExist && !FileManager.default.fileExists(atPath: target.path) {
            throw MutationError.notFound
        }
        // Re-resolve immediately before the mutation.  The portal actor
        // serializes its own mutations; a changed symlink or parent is rejected
        // instead of operating on a path that has escaped the configured root.
        guard let revalidated = safeURL(for: normalized),
              revalidated.standardizedFileURL == target.standardizedFileURL else {
            throw MutationError.unsafePath
        }
        return revalidated
    }

    private func siblingPath(for path: String, name: String) -> String? {
        let parent = Array(path.split(separator: "/", omittingEmptySubsequences: true).dropLast())
        let candidate = (parent + [Substring(name)]).joined(separator: "/")
        return normalizedRelativePath(candidate)
    }

    private func isRoot(_ url: URL) -> Bool {
        url.standardizedFileURL.path == configuration.rootDirectory.resolvingSymlinksInPath().standardizedFileURL.path
    }

    private func bearerToken(from value: String?) -> String? {
        guard let value else { return nil }
        let parts = value.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        guard parts.count == 2, parts[0].caseInsensitiveCompare("Bearer") == .orderedSame else { return nil }
        return String(parts[1])
    }

    private func cookieToken(from value: String?) -> String? {
        guard let value else { return nil }
        for item in value.split(separator: ";", omittingEmptySubsequences: true) {
            let pair = item.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard pair.count == 2, pair[0].trimmingCharacters(in: .whitespaces) == "PToolsPortalToken" else { continue }
            return String(pair[1]).trimmingCharacters(in: .whitespaces)
        }
        return nil
    }

    private func isValidSessionToken(_ token: String) -> Bool {
        PTHTTPFilePortalTokenPolicy.isValid(token,
                                            expiresAt: configuration.sessionTokenExpiresAt,
                                            now: Date())
    }

    // Query bootstrap is only a one-request hand-off for a configured session.
    // A loopback portal without authentication must never turn an arbitrary query
    // value into a persistent browser credential.
    private func bootstrapCookieToken(from request: PTHTTPRequest) -> String? {
        guard let configuredToken = configuration.sessionToken,
              let queryToken = request.query["token"],
              isValidSessionToken(configuredToken),
              isValidSessionToken(queryToken),
              constantTimeEqual(queryToken, configuredToken) else {
            return nil
        }
        return queryToken
    }

    private func constantTimeEqual(_ lhs: String, _ rhs: String) -> Bool {
        PTHTTPFilePortalTokenPolicy.constantTimeEqual(lhs, rhs)
    }

    private func validateConfiguration() throws {
        if configuration.rootDirectory.path.isEmpty {
            throw PTHTTPServerError.invalidConfiguration("文件门户 rootDirectory 不能为空 / rootDirectory cannot be empty")
        }
        switch bindScope {
        case .loopback:
            if configuration.sessionToken != nil {
                guard let token = configuration.sessionToken, isValidSessionToken(token) else {
                    throw PTHTTPServerError.invalidConfiguration("loopback 门户的 sessionToken 必须是至少 32 字节且短期有效 / loopback sessionToken must be at least 32 bytes and short-lived")
                }
            }
        case .localNetwork:
            guard let token = configuration.sessionToken, isValidSessionToken(token) else {
                throw PTHTTPServerError.invalidConfiguration("LAN 文件门户必须配置至少 32 字节且短期有效的 sessionToken / LAN file portals require a short-lived sessionToken of at least 32 bytes")
            }
        }
    }

    private static func indexHTML(uploadEnabled: Bool) -> String {
        let uploadControls = uploadEnabled
            ? #"<input id="file" type="file"><button id="uploadButton" type="button">Upload</button>"#
            : "<p>Uploads are disabled for this portal.</p>"
        let uploadScript = uploadEnabled
            ? #"document.getElementById('uploadButton').addEventListener('click', upload); async function upload(){const input=document.getElementById('file');const file=input && input.files ? input.files[0] : null;if(!file)return;const response=await fetch('/api/upload?name='+encodeURIComponent(file.name),{method:'POST',body:file,cache:'no-store'});if(!response.ok)throw new Error('Upload failed');await refresh();input.value=''}"#
            : ""
        return """
        <!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1"><title>PTools File Portal</title>
        <style>body{font:16px -apple-system;margin:24px}button{padding:8px 12px}li{margin:10px 0}</style></head><body>
        <h1>PTools File Portal</h1>\(uploadControls)<ul id="list"></ul>
        <script>
        const fileList=document.getElementById('list');
        function renderFiles(items){
          fileList.replaceChildren();
          for(const item of (Array.isArray(items) ? items : [])){
            const row=document.createElement('li');
            const link=document.createElement('a');
            link.href='/download/'+encodeURIComponent(String(item.path ?? ''));
            link.textContent=String(item.name ?? '');
            row.append(link, document.createTextNode(' ('+String(item.byteCount ?? 0)+')'));
            fileList.append(row);
          }
        }
        async function refresh(){const response=await fetch('/api/files',{cache:'no-store'});if(!response.ok)throw new Error('Unable to list files');renderFiles(await response.json())}
        \(uploadScript)
        if(window.history && window.history.replaceState){window.history.replaceState(null,document.title,window.location.pathname)}
        refresh().catch(error=>{fileList.textContent=error.message})
        </script>
        </body></html>
        """
    }
}

// English: Keep bearer-token policy bounded and independently testable without
// exposing another public API surface.
// Español: Mantiene acotada la política de tokens y permite probarla de forma
// independiente sin exponer otra superficie pública.
// 中文：限制 bearer token 的预算，并允许独立测试，不新增公开 API。
internal enum PTHTTPFilePortalTokenPolicy {
    static let minimumByteCount = 32
    static let maximumByteCount = 4 * 1024
    static let maximumLifetime: TimeInterval = 24 * 60 * 60

    static func isValid(_ token: String, expiresAt: Date?, now: Date) -> Bool {
        let byteCount = token.utf8.count
        guard byteCount >= minimumByteCount,
              byteCount <= maximumByteCount,
              token.unicodeScalars.allSatisfy({ scalar in
                  (scalar.value >= 0x30 && scalar.value <= 0x39) ||
                  (scalar.value >= 0x41 && scalar.value <= 0x5A) ||
                  (scalar.value >= 0x61 && scalar.value <= 0x7A) ||
                  scalar.value == 0x2D || scalar.value == 0x5F
              }),
              let expiresAt,
              expiresAt > now,
              expiresAt <= now.addingTimeInterval(maximumLifetime) else {
            return false
        }
        return true
    }

    static func constantTimeEqual(_ lhs: String, _ rhs: String) -> Bool {
        let left = Array(lhs.utf8)
        let right = Array(rhs.utf8)
        let count = max(left.count, right.count)
        var difference = UInt64(left.count ^ right.count)
        for index in 0..<count {
            let leftByte = index < left.count ? left[index] : 0
            let rightByte = index < right.count ? right[index] : 0
            difference |= UInt64(leftByte ^ rightByte)
        }
        return difference == 0
    }
}

public struct PTHTTPFilePortalItem: Codable, Sendable, Equatable {
    public let name: String
    public let path: String
    public let isDirectory: Bool
    public let byteCount: Int64

    public init(name: String, path: String, isDirectory: Bool, byteCount: Int64) {
        self.name = name
        self.path = path
        self.isDirectory = isDirectory
        self.byteCount = byteCount
    }
}
