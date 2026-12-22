//
//  PTAppUserdefault.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 9/11/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import Foundation
import os.lock

public let DevNetWorkKey = "UI_test_url"
public let DevSocketKey = "UI_test_socket_url"

// English: Serialize synchronous UserDefaults reads and writes without changing the public property API.
// Español: Serializa las lecturas y escrituras síncronas de UserDefaults sin cambiar la API pública de propiedades.
// 中文：在不改变公开属性 API 的前提下，串行化 UserDefaults 的同步读写。
public enum PTUserDefaultsStore {
    private static let lock = OSAllocatedUnfairLock(initialState: ())

    public static func value<T: Sendable>(_ key: String, default defaultValue: T) -> T {
        lock.withLock {
            UserDefaults.standard.object(forKey: key) as? T ?? defaultValue
        }
    }

    public static func optionalValue<T: Sendable>(_ key: String) -> T? {
        lock.withLock {
            UserDefaults.standard.object(forKey: key) as? T
        }
    }

    public static func set<T: Sendable>(_ value: T, forKey key: String) {
        lock.withLock {
            UserDefaults.standard.set(value, forKey: key)
        }
    }
}

// UserDefaults is the single source of truth; the wrapper has no mutable instance state.
// UserDefaults es la única fuente de verdad; el envoltorio no tiene estado mutable de instancia.
// UserDefaults 是唯一数据源；这个包装器不持有可变实例状态。
public final class PTCoreUserDefaultsWrapper: Sendable {

    public static let shared = PTCoreUserDefaultsWrapper()
    private init() {}

    private static func value<T: Sendable>(_ key: String, default defaultValue: T) -> T {
        PTUserDefaultsStore.value(key, default: defaultValue)
    }

    private static func optionalValue<T: Sendable>(_ key: String) -> T? {
        PTUserDefaultsStore.optionalValue(key)
    }

    private static func set<T: Sendable>(_ value: T, forKey key: String) {
        PTUserDefaultsStore.set(value, forKey: key)
    }

    //MARK: 是否再显示更新框(0继续显示1不再显示)
    ///是否再显示更新框(0继续显示1不再显示)
    public var AppNoMoreShowUpdate: Bool {
        get { Self.value("AppNoMoreShowUpdate", default: false) }
        set { Self.set(newValue, forKey: "AppNoMoreShowUpdate") }
    }

    //MARK: App的全局URL环境配置设置(1生产2测试3自定义)
    ///App的全局URL环境配置设置(1生产2测试3自定义)
    public var AppServiceIdentifier: String? {
        get { Self.optionalValue("AppServiceIdentifier") }
        set { Self.set(newValue, forKey: "AppServiceIdentifier") }
    }

    ///App的全局URL环境配置设置(1生产2测试3自定义)
    public var AppSocketServiceIdentifier: String? {
        get { Self.optionalValue("AppSocketServiceIdentifier") }
        set { Self.set(newValue, forKey: "AppSocketServiceIdentifier") }
    }

    //MARK: App的自定义URL环境请求连接
    ///App的自定义SocketURL环境请求连接
    public var AppSocketUrl: String {
        get { Self.value(DevSocketKey, default: "") }
        set { Self.set(newValue, forKey: DevSocketKey) }
    }

    ///App的自定义URL环境请求连接
    public var AppRequestUrl: String {
        get { Self.value(DevNetWorkKey, default: "") }
        set { Self.set(newValue, forKey: DevNetWorkKey) }
    }

    //MARK: App测试环境图片选项(YES是)
    ///App测试环境图片选项(YES是)
    public var WebImageOption: Bool {
        get { Self.value("WebImageOption", default: false) }
        set { Self.set(newValue, forKey: "WebImageOption") }
    }

    //MARK: App语言环境(默认中文zh-Hans)
    ///App语言环境(默认中文zh-Hans)
    public var AppLanguage: String {
        get { Self.value("MyAppLanguage", default: PTDefaultLanguage) }
        set { Self.set(newValue, forKey: "MyAppLanguage") }
    }

    //MARK: App网络测速记录
    ///App网络测速记录
    public var NetworkSpeedTestFunctionHistoria: String {
        get { Self.value("AppNetworkSpeedTestFunctionHistoria", default: "") }
        set { Self.set(newValue, forKey: "AppNetworkSpeedTestFunctionHistoria") }
    }

    //MARK: App权限检测
    ///权限检测
    public var AppFirstPermissionShowed: Bool {
        get { Self.value("AppFirstPermission", default: false) }
        set { Self.set(newValue, forKey: "AppFirstPermission") }
    }

    //MARK: PTWhatsNews记录版本
    ///PTWhatsNews记录版本
    public var PTWhatNewsLatestAppVersionPresented: String {
        get { Self.value("PTWhatNewsLatestAppVersionPresented", default: "") }
        set { Self.set(newValue, forKey: "PTWhatNewsLatestAppVersionPresented") }
    }

}

// English: Keep the historical spelling as a deprecated typealias while the canonical class owns the implementation.
// Español: Mantiene la grafía histórica como typealias obsoleto mientras la clase canónica posee la implementación.
// 中文：规范类拥有实现，历史拼写仅保留为 deprecated typealias。
@available(*, deprecated, renamed: "PTCoreUserDefaultsWrapper")
public typealias PTCoreUserDefultsWrapper = PTCoreUserDefaultsWrapper
