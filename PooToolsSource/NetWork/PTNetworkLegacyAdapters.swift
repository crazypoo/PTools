//
//  PTNetworkLegacyAdapters.swift
//  PooTools
//
// English: Keep SmartCodable and KakaJSON behind an explicit Network compatibility boundary.
// Español: Mantiene SmartCodable y KakaJSON detrás de un límite explícito de compatibilidad de Network.
// 中文：将 SmartCodable 和 KakaJSON 保留在显式的 Network 兼容边界之后。
//

import Foundation

#if SWIFT_PACKAGE
import PToolsModelLegacySmartCodable
import PToolsModelLegacyKakaJSON
import PToolsNetworkModelCore
#endif

// English: This file is owned by PooToolsNetwork, not PToolsNetworkModelCore. New consumers
// can depend on the typed core without importing either legacy codec.
// Español: Este archivo pertenece a PooToolsNetwork, no a PToolsNetworkModelCore. Los nuevos
// consumidores pueden depender del core tipado sin importar ninguno de los codecs heredados.
// 中文：该文件由 PooToolsNetwork 持有，而不是 PToolsNetworkModelCore。新调用方可以只依赖
// typed core，不被迫导入任一旧 codec。
public extension PTNetworkResponseDecoder {
    static func legacy<T: Sendable>(_ type: T.Type,
                                    kind: PTNetworkDecoderKind) -> PTNetworkResponseDecoder<T> {
        PTNetworkResponseDecoder<T>(kind: kind) { payload in
            let decoded: Any
            switch kind {
            case .smartCodable:
                decoded = try PTLegacySmartCodableAdapter.decode(type, data: payload.data)
            case .kakaJSON:
                decoded = try PTLegacyKakaJSONAdapter.decode(type, data: payload.data)
            default:
                throw PTNetworkDecodeError.unsupportedDecoder(kind)
            }
            guard let model = decoded as? T else {
                throw PTNetworkDecodeError.underlying("Legacy decoder returned an unexpected model type.")
            }
            return model
        }
    }

    static func smartCodable<T: Sendable>(_ type: T.Type) -> PTNetworkResponseDecoder<T> {
        legacy(type, kind: .smartCodable)
    }

    static func kakaJSON<T: Sendable>(_ type: T.Type) -> PTNetworkResponseDecoder<T> {
        legacy(type, kind: .kakaJSON)
    }
}

// English: Legacy reference models are decoded on the caller's MainActor and never cross
// the transport actor.
// Español: Los modelos de referencia heredados se decodifican en el MainActor del llamador
// y nunca cruzan el actor de transporte.
// 中文：旧版引用模型只在调用方 MainActor 解码，不跨越 Network transport actor。
@MainActor
public struct PTNetworkLegacyResponseDecoder<Output> {
    private let closure: (PTNetworkResponsePayload) throws -> Output

    public init(decode: @escaping (PTNetworkResponsePayload) throws -> Output) {
        self.closure = decode
    }

    public func decode(_ payload: PTNetworkResponsePayload) throws -> Output {
        guard !payload.data.isEmpty else { throw PTNetworkDecodeError.emptyPayload }
        return try closure(payload)
    }

    public static func legacy(_ type: Any.Type,
                              kind: PTNetworkDecoderKind) -> PTNetworkLegacyResponseDecoder<Any> {
        PTNetworkLegacyResponseDecoder<Any> { payload in
            switch kind {
            case .smartCodable:
                return try PTLegacySmartCodableAdapter.decode(type, data: payload.data)
            case .kakaJSON:
                return try PTLegacyKakaJSONAdapter.decode(type, data: payload.data)
            default:
                throw PTNetworkDecodeError.unsupportedDecoder(kind)
            }
        }
    }

    public static func smartCodable<T>(_ type: T.Type) -> PTNetworkLegacyResponseDecoder<T> {
        PTNetworkLegacyResponseDecoder<T> { payload in
            guard let model = try legacy(type, kind: .smartCodable).decode(payload) as? T else {
                throw PTNetworkDecodeError.underlying("SmartCodable returned an unexpected model type.")
            }
            return model
        }
    }

    public static func kakaJSON<T>(_ type: T.Type) -> PTNetworkLegacyResponseDecoder<T> {
        PTNetworkLegacyResponseDecoder<T> { payload in
            guard let model = try legacy(type, kind: .kakaJSON).decode(payload) as? T else {
                throw PTNetworkDecodeError.underlying("KakaJSON returned an unexpected model type.")
            }
            return model
        }
    }
}
