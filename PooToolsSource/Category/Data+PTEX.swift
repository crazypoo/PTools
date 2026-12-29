//
//  Data+ImageTypeEX.swift
//  Diou
//
//  Created by ken lam on 2021/10/9.
//  Copyright © 2021 DO. All rights reserved.
//

import UIKit
import CommonCrypto
import CryptoKit

extension Data: PTProtocolCompatible {}

public extension Data {
    func formattedSize() -> String {
        let byteCountFormatter = ByteCountFormatter()
        byteCountFormatter.allowedUnits = [.useKB, .useMB, .useGB]

        return byteCountFormatter.string(fromByteCount: Int64(count))
    }
    
    func formattedString() -> String {
        do {
            let jsonObject = try JSONSerialization.jsonObject(with: self, options: [])
            let jsonData = try JSONSerialization.data(withJSONObject: jsonObject, options: .prettyPrinted)
            if let formattedString = String(data: jsonData, encoding: .utf8) {
                return formattedString
            }
        } catch {
            PTNSLogConsole("Error formatting JSON: \(error)")
        }

        return ""
    }
    
    // English: Validate complete minimal signatures and never classify a file
    // from a single leading byte. The URL overload is intentionally local-only
    // so a synchronous helper cannot perform unbounded network I/O.
    // Español: Valida firmas mínimas completas y nunca clasifica por un solo
    // byte inicial. La sobrecarga URL solo acepta archivos locales para que el
    // helper síncrono no haga I/O de red sin límites.
    // 中文：校验完整的最小文件签名，不能只凭首字节判断；同步 URL 入口只接受
    // 本地文件，避免在主线程进行无界网络读取。
    //MARK: 根據Data來獲取圖片的格式(底層方法)
    ///根據Data來獲取圖片的格式(底層方法)
    func detectImageType() -> PTAboutImageType {
        guard count >= 4 else { return .UNKNOW }
        let bytes = Array(prefix(64))
        func matches(_ signature: [UInt8], at offset: Int = 0) -> Bool {
            guard offset >= 0, offset + signature.count <= bytes.count else { return false }
            return Array(bytes[offset..<(offset + signature.count)]) == signature
        }

        if matches([0xFF, 0xD8, 0xFF]) { return .JPEG }
        if matches([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) { return .PNG }
        if matches(Array("GIF87a".utf8)) || matches(Array("GIF89a".utf8)) { return .GIF }
        if matches([0x49, 0x49, 0x2A, 0x00]) || matches([0x4D, 0x4D, 0x00, 0x2A]) { return .TIFF }
        if matches([0x42, 0x4D]) { return .BMP }
        if matches([0x00, 0x00, 0x01, 0x00]) { return .ICO }
        if matches(Array("icns".utf8)) { return .ICNS }
        if matches([0x00, 0x00, 0x00, 0x0C, 0x6A, 0x50, 0x20, 0x20, 0x0D, 0x0A, 0x87, 0x0A]) {
            return .JPEG2000
        }
        if matches(Array("RIFF".utf8)), matches(Array("WEBP".utf8), at: 8) { return .WEBP }
        if matches(Array("ftyp".utf8), at: 4), bytes.count >= 12 {
            let brand = String(decoding: bytes[8..<12], as: UTF8.self).lowercased()
            if ["heic", "heix", "hevc", "hevx", "mif1", "msf1"].contains(brand) {
                return .HEIC
            }
        }
        return .UNKNOW
    }
    
    //MARK: 根據Data來獲取圖片的格式
    ///根據Data來獲取圖片的格式
    static func detectImageType(with data: Data) -> PTAboutImageType {
        data.detectImageType()
    }
    
    //MARK: 根據圖片URL轉換成Data來獲取圖片的格式
    ///根據圖片URL轉換成Data來獲取圖片的格式
    static func detectImageType(with url: URL) -> PTAboutImageType {
        guard url.isFileURL,
              let handle = try? FileHandle(forReadingFrom: url) else {
            return .UNKNOW
        }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: 64), !data.isEmpty else { return .UNKNOW }
        return data.detectImageType()
    }
    
    //MARK: 根據圖片FileUrl轉換成Data來獲取圖片的格式
    ///根據圖片FileUrl轉換成Data來獲取圖片的格式
    static func detectImageType(with filePath: String) -> PTAboutImageType {
        let pathUrl = URL(fileURLWithPath: filePath)
        return detectImageType(with: pathUrl)
    }
    
    //MARK: 根據圖片名字先獲取圖片然後轉換成Data來獲取圖片的格式
    ///根據圖片名字先獲取圖片然後轉換成Data來獲取圖片的格式
    static func detectImageType(with imageName: String,
                                bundle: Bundle = Bundle.main) -> PTAboutImageType {
        
        guard let path = bundle.path(forResource: imageName, ofType: "") else { return .UNKNOW }
        return detectImageType(with: URL(fileURLWithPath: path))
    }
}

public extension Data {
    /// 将 JSON Data 转成「key 有序」的稳定 Data（用于 cacheKey / hash）
    func sortedJSONData() -> Data? {
        guard let obj = try? JSONSerialization.jsonObject(with: self, options: []),
              JSONSerialization.isValidJSONObject(obj) else {
            return self // 不是 JSON，直接返回原始 data
        }
        
        let sortedObj = Self.sortJSONObject(obj)
        
        return try? JSONSerialization.data(
            withJSONObject: sortedObj,
            options: [] // ⚠️ 不要 prettyPrinted（避免空格影响 hash）
        )
    }
    
    /// 递归排序 JSON（Dictionary key 排序）
    private static func sortJSONObject(_ obj: Any) -> Any {
        if let dict = obj as? [String: Any] {
            let sortedKeys = dict.keys.sorted()
            var newDict: [String: Any] = [:]
            
            for key in sortedKeys {
                guard let value = dict[key] else { continue }
                newDict[key] = sortJSONObject(value)
            }
            return newDict
            
        } else if let array = obj as? [Any] {
            // ⚠️ 数组不排序（顺序是有意义的）
            return array.map { sortJSONObject($0) }
            
        } else {
            return obj
        }
    }
}

// MARK: - Methods
public extension Data {
    //MARK: Data轉String
    ///Data轉String
    func toString(encoding: String.Encoding) -> String? {
        String(data: self, encoding: encoding)
    }
    
    //MARK: Data轉Bytes
    ///Data轉Bytes
    func toBytes() -> [UInt8]{
        [UInt8](self)
    }
    
    //MARK: Data轉字典
    ///Data轉字典
    func toDict() -> Dictionary<String, Any>? {
        do{
            return try JSONSerialization.jsonObject(with: self, options: .allowFragments) as? [String: Any]
        } catch {
            PTNSLogConsole(error.localizedDescription,levelType: .error,loggerType: .data)
            return nil
        }
    }
    
    //MARK: 从给定的JSON数据返回一个基础对象。
    ///从给定的JSON数据返回一个基础对象。
    func toObject(options: JSONSerialization.ReadingOptions = []) throws -> Any {
        try JSONSerialization.jsonObject(with: self, options: options)
    }
    
    //MARK: 指定Model类型
    /// 指定Model类型
    func toModel<T>(_ type:T.Type) -> T? where T:Decodable {
        do {
            return try JSONDecoder().decode(type, from: self)
        } catch  {
            PTNSLogConsole("data to model error",levelType: .error,loggerType: .data)
            return nil
        }
    }
}

public extension PTPOP where Base == Data {
    ///hash计算
    func hashString(hashType: PTHashType,
                    lowercase: Bool = true) -> String {
        var output = NSMutableString()
        switch hashType {
            case .md5:
                output = NSMutableString(capacity: Int(CC_MD5_DIGEST_LENGTH))                
                let digestData = Insecure.MD5.hash(data: base)
                output.append(String(digestData.map { String(format: "%02hhx", $0)}.joined().prefix(32)))
            case .sha1:
                var digest = [UInt8](repeating: 0, count: Int(CC_SHA1_DIGEST_LENGTH))
                _ = base.withUnsafeBytes { (messageBytes) -> Bool in
                    CC_SHA1(messageBytes.baseAddress, CC_LONG(base.count), &digest)
                    return true
                }
                output = NSMutableString(capacity: Int(CC_SHA1_DIGEST_LENGTH))
                for byte in digest{
                    output.appendFormat("%02x", byte)
                }
            case .sha224:
                var digest = [UInt8](repeating: 0, count: Int(CC_SHA224_DIGEST_LENGTH))
                _ = base.withUnsafeBytes { (messageBytes) -> Bool in
                    CC_SHA224(messageBytes.baseAddress, CC_LONG(base.count), &digest)
                    return true
                }

                output = NSMutableString(capacity: Int(CC_SHA224_DIGEST_LENGTH))
                for byte in digest{
                    output.appendFormat("%02x", byte)
                }
            case .sha256:
                var digest = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
                _ = base.withUnsafeBytes { (messageBytes) -> Bool in
                    CC_SHA256(messageBytes.baseAddress, CC_LONG(base.count), &digest)
                    return true
                }

                output = NSMutableString(capacity: Int(CC_SHA256_DIGEST_LENGTH))
                for byte in digest{
                    output.appendFormat("%02x", byte)
                }
            case .sha384:
                var digest = [UInt8](repeating: 0, count: Int(CC_SHA384_DIGEST_LENGTH))
                _ = base.withUnsafeBytes { (messageBytes) -> Bool in
                    CC_SHA384(messageBytes.baseAddress, CC_LONG(base.count), &digest)
                    return true
                }

                output = NSMutableString(capacity: Int(CC_SHA384_DIGEST_LENGTH))
                for byte in digest{
                    output.appendFormat("%02x", byte)
                }
            case .sha512:
                var digest = [UInt8](repeating: 0, count: Int(CC_SHA512_DIGEST_LENGTH))
                _ = base.withUnsafeBytes { (messageBytes) -> Bool in
                    CC_SHA512(messageBytes.baseAddress, CC_LONG(base.count), &digest)
                    return true
                }

                output = NSMutableString(capacity: Int(CC_SHA512_DIGEST_LENGTH))
                for byte in digest{
                    output.appendFormat("%02x", byte)
                }
        }

        if !lowercase {
            return String(output).uppercased()
        }
        return String(output)
    }
}
