//
//  PTNetworkModelBridge.swift
//
// English: Typed response payloads keep raw bytes and metadata together without crossing actors with dynamic values.
// Español: Los payloads tipados mantienen bytes y metadatos juntos sin cruzar actores con valores dinámicos.
// 中文：类型化响应载荷把原始字节和元数据绑定在一起，不让动态值跨 actor 传递。
//

import Foundation
#if SWIFT_PACKAGE || (canImport(PToolsCore) && canImport(PToolsModelCore))
import PToolsCore
import PToolsModelCore
#endif

public struct PTNetworkResponsePayload: Sendable {
    public let url: URL?
    public let data: Data
    public let metadata: PTResponseMetadata

    public init(url: URL? = nil, data: Data, metadata: PTResponseMetadata = .init()) {
        self.url = url
        self.data = data
        self.metadata = metadata
    }

    public init(url: String, data: Data, metadata: PTResponseMetadata = .init()) {
        self.init(url: URL(string: url), data: data, metadata: metadata)
    }

    public var string: String? {
        String(data: data, encoding: .utf8)
    }

    // English: Keep UTF-8 access explicit for callers that want to avoid treating the payload as an always-present string.
    // Español: Mantiene explícito el acceso UTF-8 para no tratar el payload como una cadena siempre disponible.
    // 中文：提供明确的 UTF-8 访问入口，避免调用方把 payload 当成必然存在的字符串。
    public var utf8String: String? { string }
}

// English: Typed model responses keep raw bytes separate from model decoding and legacy wrappers.
// Español: Las respuestas tipadas separan los bytes sin procesar de la decodificación y los wrappers heredados.
// 中文：类型化模型响应把原始字节与模型解码、旧版包装器彻底分开。
public struct PTModelNetworkResponse<Model: Sendable>: Sendable {
    public let payload: PTNetworkResponsePayload
    public let model: Model

    public init(payload: PTNetworkResponsePayload, model: Model) {
        self.payload = payload
        self.model = model
    }
}

// English: Make the two JSON representations an explicit boundary instead of
// relying on a same-named type alias at each call site. Exact model JSON keeps
// numeric lexemes; the Core representation preserves the historical Int64/Double contract.
// Español: Expone el límite entre las dos representaciones JSON para no depender de alias
// con el mismo nombre. El modelo exacto conserva lexemas numéricos; Core mantiene el contrato histórico.
// 中文：显式定义两种 JSON 表示之间的边界，避免调用方依赖同名 typealias。精确模型 JSON 保留数字字面量；Core 表示保持历史 Int64/Double 契约。
public enum PTNetworkJSONValueBridge {
#if SWIFT_PACKAGE || (canImport(PToolsCore) && canImport(PToolsModelCore))
    // English: Qualify the two module-owned JSON types because both dependencies export
    // a public symbol named PTJSONValue.
    // Español: Califica los dos tipos JSON de sus módulos porque ambas dependencias exportan
    // un símbolo público llamado PTJSONValue.
    // 中文：两个依赖模块都导出名为 PTJSONValue 的公共符号，这里显式限定模块归属。
    public static func decodeExact(
        _ data: Data,
        duplicateKeyPolicy: PTDuplicateKeyPolicy = .keepLast,
        limits: PTModelLimits = .init()
    ) throws -> PToolsModelCore.PTJSONValue {
        try PToolsModelCore.PTJSONValue(data: data,
                        duplicateKeyPolicy: duplicateKeyPolicy,
                        limits: limits)
    }

    public static func decodeCore(_ data: Data) throws -> PToolsCore.PTCoreJSONValue {
        try JSONDecoder().decode(PToolsCore.PTCoreJSONValue.self, from: data)
    }

    public static func encodeExact(_ value: PToolsModelCore.PTJSONValue) throws -> Data {
        try value.jsonData(sortedKeys: true)
    }

    public static func encodeCore(_ value: PToolsCore.PTCoreJSONValue) throws -> Data {
        try JSONEncoder().encode(value)
    }
#else
    public static func decodeExact(
        _ data: Data,
        duplicateKeyPolicy: PTDuplicateKeyPolicy = .keepLast,
        limits: PTModelLimits = .init()
    ) throws -> PTJSONValue {
        try PTJSONValue(data: data,
                        duplicateKeyPolicy: duplicateKeyPolicy,
                        limits: limits)
    }

    public static func decodeCore(_ data: Data) throws -> PTCoreJSONValue {
        try JSONDecoder().decode(PTCoreJSONValue.self, from: data)
    }

    public static func encodeExact(_ value: PTJSONValue) throws -> Data {
        try value.jsonData(sortedKeys: true)
    }

    public static func encodeCore(_ value: PTCoreJSONValue) throws -> Data {
        try JSONEncoder().encode(value)
    }
#endif
}

public enum PTNetworkDecoderKind: String, Sendable, Codable {
    case ptModel
    case codable
}

public enum PTNetworkDecodeError: Error, LocalizedError, Sendable, Equatable {
    case emptyPayload
    case invalidUTF8
    case unsupportedDecoder(PTNetworkDecoderKind)
    case modelPathNotFound(PTJSONPath)
    case modelPathTypeMismatch(path: PTJSONPath, expected: String, actual: String)
    case modelDecodeFailed(path: PTJSONPath, message: String)
    case underlying(String)

    public var errorDescription: String? {
        switch self {
        case .emptyPayload: return "The network response has no payload."
        case .invalidUTF8: return "The network response is not valid UTF-8."
        case .unsupportedDecoder(let kind): return "Unsupported network decoder: \(kind.rawValue)."
        case .modelPathNotFound(let path): return "No JSON value exists at \(path.description)."
        case .modelPathTypeMismatch(let path, let expected, let actual):
            return "Cannot decode \(path.description) as \(expected); received \(actual)."
        case .modelDecodeFailed(let path, let message):
            return "Model decode failed at \(path.description): \(message)"
        case .underlying(let message): return message
        }
    }
}

public struct PTNetworkResponseDecoder<Output: Sendable>: Sendable {
    public let kind: PTNetworkDecoderKind
    private let closure: @Sendable (PTNetworkResponsePayload) throws -> Output

    public init(kind: PTNetworkDecoderKind,
                decode: @escaping @Sendable (PTNetworkResponsePayload) throws -> Output) {
        self.kind = kind
        self.closure = decode
    }

    public func decode(_ payload: PTNetworkResponsePayload) throws -> Output {
        guard !payload.data.isEmpty else { throw PTNetworkDecodeError.emptyPayload }
        do {
            return try closure(payload)
        } catch let error as PTNetworkDecodeError {
            throw error
        } catch {
            throw PTNetworkDecodeError.underlying(error.localizedDescription)
        }
    }

    /// English: Select the model root explicitly; the root default preserves the pre-5.60 behavior.
    /// Español: Selecciona explícitamente la raíz del modelo; la raíz predeterminada conserva el comportamiento anterior a 5.60.
    /// 中文：显式选择模型根节点；默认使用 root，保持 5.60 之前的行为不变。
    ///
    /// ```swift
    /// let decoder = PTNetworkResponseDecoder<User>.ptModel(User.self, at: "$.data")
    /// let user = try decoder.decode(payload)
    /// ```
    ///
    /// The path is explicit; `data`, `result`, and `payload` are never guessed.
    public static func ptModel<T: Decodable & Sendable>(_ type: T.Type,
                                                        at path: PTJSONPath = .root,
                                                        decoder: PTModelDecoder = .init(policy: .compatible)) -> PTNetworkResponseDecoder<T> {
        PTNetworkResponseDecoder<T>(kind: .ptModel) { payload in
            guard path != .root else {
                return try decoder.decode(type, from: payload.data)
            }

            let root = try decoder.jsonValue(from: payload.data)
            let selected = try PTNetworkResponseSelection.select(root: root, path: path).value

            do {
                return try decoder.decodeValue(type, from: selected, path: path)
            } catch let error as PTModelError {
                if case .typeMismatch(_, let actual) = error,
                   actual == "array" || actual == "object" {
                    throw PTNetworkDecodeError.modelPathTypeMismatch(path: path,
                                                                      expected: "Object",
                                                                      actual: actual.capitalized)
                }
                throw PTNetworkDecodeError.modelDecodeFailed(path: path,
                                                              message: error.localizedDescription)
            } catch let error as PTNetworkDecodeError {
                throw error
            } catch {
                throw PTNetworkDecodeError.modelDecodeFailed(path: path,
                                                              message: error.localizedDescription)
            }
        }
    }

    public static func codable<T: Decodable & Sendable>(_ type: T.Type) -> PTNetworkResponseDecoder<T> {
        PTNetworkResponseDecoder<T>(kind: .codable) { payload in
            let decoder = JSONDecoder()
            do {
                return try decoder.decode(type, from: payload.data)
            } catch {
                throw PTNetworkDecodeError.underlying(error.localizedDescription)
            }
        }
    }

}

public extension PTNetworkResponsePayload {
    // English: Expose the module bridge so the Network facade can consume the immutable transport snapshot.
    // Español: Expone el puente entre módulos para que la fachada Network consuma la instantánea inmutable del transporte.
    // 中文：公开模块桥接初始化方法，让 Network 门面能够消费不可变的传输快照。
    init(snapshot: PTNetworkResponseSnapshot) {
        self.init(url: URL(string: snapshot.url),
                  data: snapshot.data ?? Data(),
                  metadata: snapshot.metadata)
    }
}
