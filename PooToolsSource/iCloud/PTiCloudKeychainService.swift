//
//  PTiCloudKeychainService.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 2/9/25.
//  Copyright © 2025 crazypoo. All rights reserved.
//

import Foundation
@preconcurrency import AuthenticationServices
#if SWIFT_PACKAGE
import PToolsSecurityCore
#endif

// English: iCloud Keychain is an adapter over the canonical typed Keychain
// service. It must not maintain a second Security query implementation.
// Español: iCloud Keychain es un adaptador sobre el servicio tipado canónico.
// 中文：iCloud Keychain 只是规范类型化 Keychain 服务的适配器，不再维护第二套 Security 查询实现。
public enum PTiCloudKeychainService {

    private static func query(service: String, account: String) -> PTKeychainQuery {
        PTKeychainQuery(service: service, account: account, synchronizable: true)
    }

    public static func save(service: String, account: String, password: String) throws {
        guard let data = password.data(using: .utf8) else {
            throw PTKeychainError.invalidData
        }
        if case .failure(let error) = PTKeychainService.shared.set(data,
                                                                      for: query(service: service,
                                                                                 account: account)) {
            throw error
        }
    }

    public static func get(service: String, account: String) throws -> String {
        let result = PTKeychainService.shared.data(for: query(service: service, account: account))
        let data: Data
        switch result {
        case .success(let value?): data = value
        case .success(nil): throw PTKeychainError.itemNotFound
        case .failure(let error): throw error
        }
        guard let password = String(data: data, encoding: .utf8) else {
            throw PTKeychainError.invalidData
        }
        return password
    }

    public static func delete(service: String, account: String) throws {
        if case .failure(let error) = PTKeychainService.shared.remove(query(service: service,
                                                                              account: account)) {
            throw error
        }
    }

    public static func exists(service: String, account: String) -> Bool {
        guard case .success(let value) = PTKeychainService.shared.data(
            for: query(service: service, account: account)
        ) else { return false }
        return value != nil
    }

    public static func deleteAll(service: String) throws {
        if case .failure(let error) = PTKeychainService.shared.removeAll(service: service,
                                                                          synchronizable: true) {
            throw error
        }
    }

    /// Saves the identity used by iOS AutoFill. The password remains in the
    /// canonical synchronizable Keychain record above.
    public static func saveCredential(username: String, serviceIdentifier: String) {
        let credentialIdentity = ASPasswordCredentialIdentity(
            serviceIdentifier: ASCredentialServiceIdentifier(identifier: serviceIdentifier, type: .domain),
            user: username,
            recordIdentifier: nil
        )

        let store = ASCredentialIdentityStore.shared
        store.getState { state in
            guard state.isEnabled else {
                PTNSLogConsole("AutoFill Credential Provider is not enabled.")
                return
            }

            store.saveCredentialIdentities([credentialIdentity]) { success, error in
                if success {
                    PTNSLogConsole("Credential saved successfully to Identity Store!")
                } else {
                    PTNSLogConsole("Error saving credential: \(error?.localizedDescription ?? "Unknown error")")
                }
            }
        }
    }
}
