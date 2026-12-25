//
//  URL+PTEX.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 11/9/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import Foundation
import AVFoundation

public extension URL {
    /// English: Uses Foundation's URLComponents for safe query inspection.
    /// Español: Usa URLComponents de Foundation para inspeccionar consultas de forma segura.
    /// 中文：使用 Foundation 的 URLComponents 安全读取查询参数。
    var queryItems: [URLQueryItem] {
        URLComponents(url: self, resolvingAgainstBaseURL: true)?.queryItems ?? []
    }

    /// English: Returns the first query value with the requested name.
    /// Español: Devuelve el primer valor de consulta con el nombre solicitado.
    /// 中文：返回指定名称的第一个查询值。
    func queryValue(for name: String) -> String? {
        queryItems.first(where: { $0.name == name })?.value
    }

    /// English: Appends query items without force-unwrapping URLComponents.
    /// Español: Añade elementos de consulta sin desempaquetar URLComponents de forma forzada.
    /// 中文：追加查询项时不强制解包 URLComponents。
    func appendingQueryItems(_ items: [URLQueryItem]) -> URL? {
        guard !items.isEmpty else { return self }
        guard var components = URLComponents(url: self, resolvingAgainstBaseURL: true) else { return nil }
        components.queryItems = (components.queryItems ?? []) + items
        return components.url
    }

    /// English: Appends string query parameters using URLQueryItem encoding.
    /// Español: Añade parámetros de texto usando la codificación de URLQueryItem.
    /// 中文：使用 URLQueryItem 编码追加字符串查询参数。
    func appendingQueryParameters(_ parameters: [String: String]) -> URL? {
        appendingQueryItems(parameters.map { URLQueryItem(name: $0.key, value: $0.value) })
    }

    var urlQueryParameters: [String: String]? {
        ptQueryParameters(allowSchemeFallback: true)
    }
    
    var urlParameters: [String: String]? {
        ptQueryParameters(allowSchemeFallback: false)
    }   
    
    func getFileSizeOnline(completion: @escaping @Sendable (UInt64) -> Void) {
        var request = URLRequest(url: self)
        request.httpMethod = "HEAD"
        request.timeoutInterval = 15  // 设置请求超时
        
        let task = URLSession.shared.dataTask(with: request) { (data, response, error) in
            // 错误处理
            if let error = error {
                PTNSLogConsole("Error: \(error.localizedDescription)", levelType: .error, loggerType: .url)
                completion(0)
                return
            }

            guard let response = response as? HTTPURLResponse, response.statusCode == 200 else {
                PTNSLogConsole("Failed: Invalid response or status code.", levelType: .error, loggerType: .url)
                completion(0)
                return
            }

            // 安全解包 Content-Length
            if let contentLengthString = response.allHeaderFields["Content-Length"] as? String,
               let contentLength = UInt64(contentLengthString) {
                completion(contentLength)
            } else {
                PTNSLogConsole("Failed to retrieve file size.", levelType: .error, loggerType: .url)
                completion(0)
            }
        }

        task.resume()
    }
    
    func audioLinkGetDurationTime() async -> Float {
        let audioAsset = AVURLAsset(url: self)
        
        do {
            // 🌟 核心适配改动：异步安全地加载时长
            let duration = try await audioAsset.load(.duration)
            return Float(CMTimeGetSeconds(duration))
        } catch {
            // 捕获可能出现的文件损坏或解析错误
            PTNSLogConsole("获取链接时长失败: \(error.localizedDescription)")
            return 0.0 // 失败时提供一个默认值（也可以根据业务需求改为返回可选型 Float?）
        }
    }
    
    //MARK: URL获取数据字符串
    func queryToJSON() -> String? {
        guard let fragment = self.fragment, // 取 # 后面的部分
              let fragmentComponents = URLComponents(string: fragment),
              let queryItems = fragmentComponents.queryItems else {
            return nil
        }

        var dict: [String: Any] = [:]
        for item in queryItems {
            guard let value = item.value, !item.name.isEmpty else { continue }
            if let existing = dict[item.name] as? [String] {
                dict[item.name] = existing + [value]
            } else if let existing = dict[item.name] as? String {
                dict[item.name] = [existing, value]
            } else {
                dict[item.name] = value
            }
        }
        guard !dict.isEmpty else { return nil }

        if let data = try? JSONSerialization.data(withJSONObject: dict, options: [.prettyPrinted]),
           let jsonString = String(data: data, encoding: .utf8) {
            return jsonString
        }
        return nil
    }
}

private extension URL {
    // English: Keep standard query parsing and custom scheme fallback in one implementation.
    // Español: Mantiene el análisis de consultas estándar y el respaldo de esquemas personalizados en una implementación.
    // 中文：将标准查询解析和自定义 scheme 兜底集中到一份实现中。
    func ptQueryParameters(allowSchemeFallback: Bool) -> [String: String]? {
        if let components = URLComponents(url: self, resolvingAgainstBaseURL: true),
           let queryItems = components.queryItems {
            let parameters = queryItems.reduce(into: [String: String]()) { result, item in
                if let value = item.value {
                    result[item.name] = value
                }
            }
            if !parameters.isEmpty || !allowSchemeFallback {
                return parameters.isEmpty ? nil : parameters
            }
        }

        guard allowSchemeFallback,
              let separator = absoluteString.range(of: "://") else {
            return nil
        }

        var parameters: [String: String] = [:]
        let queryPart = absoluteString[separator.upperBound...]
        for pair in queryPart.split(separator: "&") {
            guard let equalsIndex = pair.firstIndex(of: "=") else { continue }
            let key = String(pair[..<equalsIndex])
            let value = String(pair[pair.index(after: equalsIndex)...])
            guard !key.isEmpty else { continue }
            parameters[key] = value
        }
        return parameters.isEmpty ? nil : parameters
    }
}
