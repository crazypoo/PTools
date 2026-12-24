//
//  PTTestNewModel.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 2024/3/8.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import ptools

// English: Demo models use the public Codable/PTModel contract directly.
// Español: Los modelos de Demo usan directamente el contrato público Codable/PTModel.
// 中文：Demo 模型直接使用公开的 Codable/PTModel 契约，不再依赖第三方 model codec。

// MARK: - Popover

struct LXSiwftBaseModel: PTCodableModelProtocol {
    var code: String = ""
    var tip: String = ""

    init() {}
}

struct LXHomePopoverModel: PTCodableModelProtocol {
    var code: String = ""
    var tip: String = ""
    var image: String = ""
    var couponId: String = ""

    init() {}
}

struct LXHomePopoverMainModel: PTCodableModelProtocol {
    var code: String = ""
    var tip: String = ""
    var msg: LXHomePopoverModel?

    init() {}
}

// MARK: - 首页 Banner

struct YDSBaseModelEX: PTCodableModelProtocol {
    var code: String = ""
    var tips: String = ""
    var error: String = ""
    var status: Int = 0
    var timestamp: String = ""
    var path: String = ""

    init() {}
}

struct YDSBaseResultModel: PTCodableModelProtocol {
    var pages: Int = 0
    var startRow: String = ""
    var endRow: String = ""
    var recordsFiltered: String = ""
    var recordsTotal: Int = 0
    var pageNum: String = ""

    init() {}
}

struct YDSBaseModel: PTCodableModelProtocol {
    var code: String = ""
    var tips: String = ""
    var error: String = ""
    var status: Int = 0
    var timestamp: String = ""
    var path: String = ""
    var msg: String = ""

    init() {}
}

struct YDSHomeBannerMainModel: PTCodableModelProtocol {
    var code: String = ""
    var tips: String = ""
    var error: String = ""
    var status: Int = 0
    var timestamp: String = ""
    var path: String = ""
    var msg: String = ""
    var result: YDSHomeBannerResultModel?

    init() {}
}

struct YDSHomeBannerResultModel: PTCodableModelProtocol {
    var pages: Int = 0
    var startRow: String = ""
    var endRow: String = ""
    var recordsFiltered: String = ""
    var recordsTotal: Int = 0
    var pageNum: String = ""
    var data: [YDSHomeBannerModel] = []

    init() {}
}

struct YDSHomeBannerModel: PTCodableModelProtocol {
    var id: String = ""
    var content: String = ""
    var name: String = ""
    var pic: String = ""
    var createdDate: String = ""
    /// 1 商品、2 消息、3 网址、4 其他、5 开屏、6 商品、7 兑换码。
    var type: Int = 0
    var sort: Int = 0

    init() {}
}
