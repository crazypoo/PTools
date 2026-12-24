"""Canonical PT6-V5 task catalog used by the status and phase reports."""

from __future__ import annotations


PHASES = {
    "A": "发布真实性、SPM、Demo 与 CI",
    "B": "安全、隐私、数据保护与公开 API",
    "C": "API、模型、Foundation 与依赖架构",
    "D": "网络、同步、存储、后台与系统服务",
    "E": "多媒体、相机、识别、音频",
    "F": "UIKit 核心、高频组件、Scene 与 layout",
    "G": "输入、搜索、表单、MessageKit",
    "H": "系统权限、设备、BLE、地图、传感器",
    "I": "Debug、可观测性、性能、Swift 6 与可测试性",
    "J": "全局治理、发布闭环与交付",
}


_GROUPS = {
    "A": [
        "锁定唯一候选来源", "修正 Docs 路径大小写", "PT6 证据文档路径", "Network 消费者目录及 scheme 大小写",
        "SecurityCore 公开产品注册", "重新生成真实 manifest", "全产品矩阵自动生成", "Demo 模块注册与分类",
        "精确 Xcode 选择", "独立消费者先行", "所有平台声明核对", "SwiftPM-only 发布契约",
        "Demo 依赖唯一所有权", "Demo 切换与全入口编译", "报告/evidence provenance", "矩阵 gate 无制品时正确归因",
    ],
    "B": [
        "Keychain 同步/可访问性组合", "生物识别策略不可假验证", "统一 Keychain engine", "Keychain 更新与删除隔离",
        "File Portal 安全默认", "File Portal 路径/覆盖安全", "HTTP server 协议与资源上限", "HTTP server 生命周期",
        "IP 地址查询明文传输", "TLS 与 pinning 契约", "敏感信息 masking", "隐私清单与实际 API",
        "权限与敏感状态", "Deep link/URL trust", "AppIntegrity/Auth/StoreKit 安全", "WebBridge origin 与 method fail-closed",
        "WebBridge payload 与 legacy prompt",
    ],
    "C": [
        "重新核对公开 API 差异", "API identity 以 module/type 为主", "deprecated 真实入口收尾", "最小公开接口稳定",
        "JSONPath literal 坏路径", "Model null/missing/类型策略", "Network Foundation transport", "Legacy codec 变显式 opt-in",
        "Core 基座减重", "通用工具精细所有权", "字体及符号资源", "数值/日期/字符串工具",
        "SKU/通用配置", "宏与编译器隔离", "存量产品别名治理", "版本与扩展 product 实际解析",
    ],
    "D": [
        "网络 request exactly once", "Auth refresh single-flight", "API 错误语义与 UI 解耦", "Socket 重连和串流",
        "Transfer 断点、暂存及取消", "Upload retry 与进度", "Sync 数据一致性", "Storage atomicity 与 scope",
        "Database migration/transaction", "Document/File 生命周期", "Connectivity/Ping/Speed 测量", "Remote configuration last-good",
        "Background tasks contract", "Widget/AppIntents 轻量入口", "通知、路由与外部操作", "Web 容器 lifecycle",
    ],
    "E": [
        "PhotoPicker terminal callback 单一", "PhotoPicker navigation cancel", "相片批次选取及顺序", "媒体资源生命周期",
        "ImageEditor engine/UI 边界", "VideoEditor export/runtime", "相机与 FilterCamera", "QR/Vision 识别",
        "Audio recording/playback", "GIF/LivePhoto/Image cache", "PDF/截图/分享", "资源跨 target 查找",
    ],
    "F": [
        "Scene/window 全局依赖清理", "Main sync 切换避免死锁", "PTCollectionView 拆分", "PTTabBarView 拆分",
        "NavigationBar 拆分", "转场与浮层一致", "Loading/HUD/Progress", "Banner/ScrollBanner/Paging",
        "UIView/scroll extensions 减分支", "原生 layout DSL", "UI 基础元件可用性", "字体主题颜色反应性",
        "Picker/Calendar/Date UI", "Scroll/列表内容状态", "UIKit 与 SwiftUI 薄桥", "Guide/Instructions/StatusBar",
        "Runtime swizzle 生命周期",
    ],
    "G": [
        "输入事件一致", "Form validation/accessibility", "搜索 race 和 debounce", "历史及本地数据",
        "MessageKit view/data 分责", "MessageKit pagination/refresh", "MessageKit 已读与发送状态", "MessageKit 音频/媒体/附件",
        "富文本与数据检测", "键盘安全区与输入 toolbar",
    ],
    "H": [
        "PermissionCore 单一状态", "Bluetooth 操作世代", "BLE permission/host 状态", "Location permission/GPS",
        "Map route/annotation", "Motion/Health/HeartRate", "Device/PhoneInfo/Screen", "NFC/Contacts/Calendar",
        "App 系统服务", "Tracking/Notification/Photo/Mic 等状态", "Haptic/feedback engine",
    ],
    "I": [
        "Release 禁止 Debug UI/抓包", "Debug Core/UI 边界", "Debug lifecycle", "Debug 存储/网络/Crash",
        "Studio bridge 会话隔离", "Observability/Metrics", "Swift 6 全库 actor 审计", "长任务取消/continuation",
        "Timer/observer/stream inventory", "共享确定性测试工具", "缓存与记忆体 budget", "高频 CPU/帧耗时基准",
        "Build/Link/Bundle 成本", "Accessibility/RTL/Dynamic Type 全库", "Crash 安全与错误语义",
        "可观测的性能目标不是静态 PASS", "多语文档与 accessibility 规范",
    ],
    "J": [
        "全 source directory/target coverage", "全产品/alias 覆盖", "资源与本地化全库", "依赖供应链与授权",
        "静态治理 gates 一致", "单元/整合测试真实结果", "API negative consumer 与 migration", "宿主 App 迁移手册",
        "Jax 真机验证包", "V5 status ledger 与自动进度", "回归与发布候选冻结", "最终发布门槛",
    ],
}


P0_IDS = {
    *(f"PT6-V5-{number:03d}" for number in range(1, 34)),
    *(f"PT6-V5-{number:03d}" for number in (34, 35, 36, 37, 38, 39, 50, 51, 57, 58, 66, 67, 78, 79, 95, 105, 116)),
    *(f"PT6-V5-{number:03d}" for number in range(133, 145)),
}


TASKS: list[dict[str, object]] = []
number = 1
for phase, titles in _GROUPS.items():
    for title in titles:
        task_id = f"PT6-V5-{number:03d}"
        TASKS.append({
            "taskID": task_id,
            "phase": phase,
            "phaseTitle": PHASES[phase],
            "priority": "P0" if task_id in P0_IDS else "P1",
            "title": title,
        })
        number += 1

assert len(TASKS) == 144, len(TASKS)
assert {item["taskID"] for item in TASKS} == {f"PT6-V5-{i:03d}" for i in range(1, 145)}
