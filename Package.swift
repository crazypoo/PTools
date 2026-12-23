// swift-tools-version: 6.0
import PackageDescription
import CompilerPluginSupport

let package = Package(
    name: "ptools",
    // English: Declare a default localization for legacy .lproj resources and Xcode String Catalogs.
    // Español: Declara una localización predeterminada para recursos .lproj y catálogos de Xcode.
    // 中文：旧版 .lproj 资源和 Xcode String Catalog 都需要声明默认本地化语言。
    defaultLocalization: "en",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
        .tvOS(.v17),
        .watchOS(.v10),
        .visionOS(.v1)
    ],
    products: [
        // ==========================================
        // 核心基座
        // ==========================================
        .library(name: "ptools", targets: ["ptools"]),
        // English: Keep the Example application's historical umbrella import available
        // after the SwiftPM product split. This is a compatibility facade only; the
        // feature products remain independently consumable.
        // Español: Mantiene disponible el import umbrella histórico del Example
        // después de separar los productos SwiftPM. Solo es una fachada de compatibilidad.
        // 中文：SwiftPM 产品拆分后保留 Example 旧的 umbrella import；它只是兼容门面，
        // 各功能产品仍然可以独立接入。
        .library(name: "PooTools", targets: ["PooTools"]),
        // English: Publish the Foundation and OSLog-ready logging contract independently.
        // Español: Publica de forma independiente el contrato de logging basado en Foundation y preparado para OSLog.
        // 中文：独立公开基于 Foundation、可逐步接入 OSLog 的日志契约。
        .library(name: "PToolsLogging", targets: ["PToolsLogging"]),
        // English: Publish the Foundation-only layers so clients can depend on the smallest stable module.
        // Español: Publica las capas basadas solo en Foundation para que los clientes dependan del módulo mínimo estable.
        // 中文：公开仅依赖 Foundation 的分层模块，让调用方按需依赖最小稳定模块。
        .library(name: "PToolsCore", targets: ["PToolsCore"]),
        // English: Publish the native application-link module without the former Appz dependency.
        // Español: Publica el módulo nativo de enlaces de aplicaciones sin la antigua dependencia Appz.
        // 中文：公开不再依赖旧 Appz 的原生应用链接模块。
        .library(name: "PToolsApplicationLinks", targets: ["PToolsApplicationLinks"]),
        // English: Publish the pure SKU/variant engine without UIKit or commerce-specific models.
        // Español: Publica el motor puro de SKU/variantes sin UIKit ni modelos comerciales específicos.
        // 中文：公开不依赖 UIKit 和商城业务模型的纯 SKU/规格引擎。
        .library(name: "PToolsVariantCore", targets: ["PToolsVariantCore"]),
        // English: Publish the native, SnapKit-independent Auto Layout DSL as a separate product.
        // Español: Publica el DSL nativo de Auto Layout independiente de SnapKit como producto separado.
        // 中文：将不依赖 SnapKit 的原生 Auto Layout DSL 作为独立产品发布。
        .library(name: "PToolsConstraintLayout", targets: ["PToolsConstraintLayout"]),
        // English: Publish the offline license manifest contract without UIKit or the generator.
        // Español: Publica el contrato offline del manifest de licencias sin UIKit ni el generador.
        // 中文：公开离线许可证 Manifest 契约，不引入 UIKit 或生成器。
        .library(name: "PToolsAcknowledgementsCore", targets: ["PToolsAcknowledgementsCore"]),
        // English: Keep the optional UIKit renderer separate from the headless data product.
        // Español: Mantiene el renderer UIKit opcional separado del producto de datos headless.
        // 中文：将可选 UIKit 展示层与纯数据产品分离。
        .library(name: "PToolsAcknowledgements", targets: ["PToolsAcknowledgements"]),
        // English: Publish the dependency-free PTModel contracts and conversion core.
        // Español: Publica los contratos y el núcleo de conversión PTModel sin dependencias de terceros.
        // 中文：公开不依赖第三方的 PTModel 契约和转换核心。
        .library(name: "PToolsModelCore", targets: ["PToolsModelCore"]),
        .library(name: "PToolsModel", targets: ["PToolsModel"]),
        // English: Keep legacy model adapters optional so new clients do not pull third-party codecs.
        // Español: Mantiene opcionales los adaptadores heredados para que los clientes nuevos no arrastren codecs de terceros.
        // 中文：将旧模型适配器保持为可选，避免新项目被迫引入第三方 codec。
        .library(name: "PToolsModelLegacySmartCodable", targets: ["PToolsModelLegacySmartCodable"]),
        .library(name: "PToolsModelLegacyKakaJSON", targets: ["PToolsModelLegacyKakaJSON"]),
        // English: Publish the Foundation-only response bridge so typed Network consumers do not depend on an internal target.
        // Español: Publica el puente de respuestas basado solo en Foundation para que los consumidores de Network no dependan de un target interno.
        // 中文：公开仅依赖 Foundation 的响应桥接层，避免类型化 Network 调用方依赖内部 target。
        .library(name: "PToolsNetworkModelCore", targets: ["PToolsNetworkModelCore"]),
        // English: Publish the Foundation-only font catalog so clients can use PTFont metadata without the UIKit umbrella.
        // Español: Publica el catálogo de fuentes basado solo en Foundation para usar metadatos PTFont sin el umbrella de UIKit.
        // 中文：公开仅依赖 Foundation 的字体目录，让调用方无需引入 UIKit umbrella 即可使用 PTFont 元数据。
        .library(name: "PToolsFontCatalogCore", targets: ["PToolsFontCatalogCore"]),
        // English: Keep UIKit and Combine model adapters optional and out of the Foundation-only core.
        // Español: Mantiene opcionales los adaptadores de UIKit y Combine, fuera del núcleo Foundation-only.
        // 中文：将 UIKit 和 Combine 模型适配器保持为可选产品，不进入 Foundation-only Core。
        .library(name: "PToolsModelUIKit", targets: ["PToolsModelUIKit"]),
        .library(name: "PToolsModelCombine", targets: ["PToolsModelCombine"]),
        // English: Publish a small reproducible PTModel benchmark runner without UIKit dependencies.
        // Español: Publica un runner reproducible de benchmarks PTModel sin dependencias de UIKit.
        // 中文：公开一个不依赖 UIKit 的可复现 PTModel 基准测试入口。
        .executable(name: "PTModelBenchmark", targets: ["PTModelBenchmark"]),
        // English: Publish small opt-in consumer executables to compile the legacy boundary in isolation.
        // Español: Publica ejecutables pequeños y opt-in para compilar el límite heredado de forma aislada.
        // 中文：公开小型可选 Consumer 可执行目标，单独验证旧版兼容边界。
        .executable(name: "PTModelLegacySmartCodableFixture", targets: ["PTModelLegacySmartCodableFixture"]),
        .executable(name: "PTModelLegacyKakaJSONFixture", targets: ["PTModelLegacyKakaJSONFixture"]),
        .executable(name: "PTModelMixedLegacyFixture", targets: ["PTModelMixedLegacyFixture"]),
        .executable(name: "PTModelOnlyFixture", targets: ["PTModelOnlyFixture"]),
        // English: Run dependency collection and strict license validation on the macOS build host.
        // Español: Ejecuta la recopilación y validación estricta en el host macOS de compilación.
        // 中文：在 macOS 构建主机上执行依赖收集和严格许可证校验。
        .executable(name: "pt-acknowledgements", targets: ["PTAcknowledgementsGenerator"]),
        // English: Publish the Foundation-only device identity and capability layer independently.
        // Español: Publica de forma independiente la capa de identidad y capacidades basada solo en Foundation.
        // 中文：独立公开仅依赖 Foundation 的设备身份与能力层。
        .library(name: "PToolsDevice", targets: ["PToolsDevice"]),
        // English: Publish Foundation-first platform services as opt-in products.
        // Español: Publica los servicios de plataforma basados en Foundation como productos opcionales.
        // 中文：将 Foundation-first 平台服务作为可选产品公开。
        .library(name: "PToolsConnectivity", targets: ["PToolsConnectivity"]),
        .library(name: "PToolsStorageCore", targets: ["PToolsStorageCore"]),
        .library(name: "PToolsStorage", targets: ["PToolsStorage"]),
        .library(name: "PToolsRouteCore", targets: ["PToolsRouteCore"]),
        .library(name: "PToolsDeepLink", targets: ["PToolsDeepLink"]),
        .library(name: "PToolsNotifications", targets: ["PToolsNotifications"]),
        .library(name: "PToolsBackgroundTasks", targets: ["PToolsBackgroundTasks"]),
        // English: Publish the P1 application-capability modules as opt-in products.
        // Español: Publica los módulos de capacidades P1 como productos opt-in.
        // 中文：将 P1 应用能力模块作为可选产品公开。
        .library(name: "PToolsTheme", targets: ["PToolsTheme"]),
        .library(name: "PToolsAccessibility", targets: ["PToolsAccessibility"]),
        .library(name: "PToolsContentState", targets: ["PToolsContentState"]),
        .library(name: "PToolsForm", targets: ["PToolsForm"]),
        .library(name: "PToolsBluetooth", targets: ["PToolsBluetooth"]),
        .library(name: "PToolsDocuments", targets: ["PToolsDocuments"]),
        .library(name: "PToolsSimulationCore", targets: ["PToolsSimulationCore"]),
        .library(name: "PToolsSimulation", targets: ["PToolsSimulation"]),
        // English: Publish the optional P2 modern system modules without pulling them into Core.
        // Español: Publica los módulos modernos opcionales de P2 sin incorporarlos a Core.
        // 中文：公开可选的 P2 现代系统模块，但不把它们带入 Core 默认路径。
        .library(name: "PToolsConfiguration", targets: ["PToolsConfiguration"]),
        .library(name: "PToolsFeedback", targets: ["PToolsFeedback"]),
        .library(name: "PToolsAudio", targets: ["PToolsAudio"]),
        .library(name: "PToolsAppIntents", targets: ["PToolsAppIntents"]),
        .library(name: "PToolsWidgetCore", targets: ["PToolsWidgetCore"]),
        .library(name: "PToolsActivities", targets: ["PToolsActivities"]),
        // English: Publish the Foundation-only date context and calendar-aware value types.
        // Español: Publica el contexto de fechas y los tipos conscientes del calendario basados solo en Foundation.
        // 中文：独立公开仅依赖 Foundation 的日期语境和日历感知值类型。
        .library(name: "PToolsDate", targets: ["PToolsDate"]),
        .library(name: "PToolsUIFoundation", targets: ["PToolsUIFoundation"]),
        // English: Publish adaptive UIKit split navigation as an opt-in container module.
        // Español: Publica la navegación UIKit adaptativa en columnas como un módulo de contenedor opt-in.
        // 中文：将自适应 UIKit 分栏导航作为可选容器模块公开。
        .library(name: "PooToolsSplitView", targets: ["PooToolsSplitView"]),
        // English: Publish the reusable scene-aware overlay infrastructure independently from banner content.
        // Español: Publica la infraestructura de overlays consciente de escenas separada del contenido del banner.
        // 中文：独立公开与 Banner 内容解耦的多 Scene 浮层基础设施。
        .library(name: "PToolsOverlay", targets: ["PToolsOverlay"]),
        .library(name: "PooToolsBanner", targets: ["PooToolsBanner"]),
        // English: Publish the native UIKit popover product on top of OverlayCore.
        // Español: Publica el producto popover nativo de UIKit sobre OverlayCore.
        // 中文：在 OverlayCore 之上公开 UIKit 原生 Popover 产品层。
        .library(name: "PooToolsPopover", targets: ["PooToolsPopover"]),
        // English: Publish the typed SF Symbols runtime independently from the UIKit umbrella.
        // Español: Publica el runtime tipado de SF Symbols de forma independiente del umbrella UIKit.
        // 中文：独立公开类型化 SF Symbols 运行时，避免必须引入完整 UIKit umbrella。
        .library(name: "PToolsSymbols", targets: ["PToolsSymbols"]),
        // English: Publish permission contracts separately so system services do not import the full UI umbrella.
        // Español: Publica los contratos de permisos por separado para que los servicios del sistema no importen todo el umbrella de UI.
        // 中文：独立公开权限契约，避免系统服务引入完整 UI umbrella。
        .library(name: "PToolsPermissionCore", targets: ["PToolsPermissionCore"]),
        .library(name: "PToolsPermissionUI", targets: ["PToolsPermissionUI"]),
        // English: Publish transport-neutral media contracts without pulling in feature UI or Network.
        // Español: Publica contratos multimedia neutrales al transporte sin arrastrar UI de funciones ni Network.
        // 中文：公开与传输无关的媒体契约，避免引入功能 UI 和 Network。
        .library(name: "PooToolsMediaCore", targets: ["PooToolsMediaCore"]),
        // English: Publish the native embedded HTTP server without UIKit or third-party server code.
        // Español: Publica el servidor HTTP embebido nativo sin UIKit ni código de servidor de terceros.
        // 中文：公开不依赖 UIKit 和第三方服务端代码的原生嵌入式 HTTP Server。
        .library(name: "PToolsHTTPServer", targets: ["PToolsHTTPServer"]),
        .library(name: "PToolsHTTPFilePortal", targets: ["PToolsHTTPFilePortal"]),
        // English: Publish application infrastructure as opt-in products; Core stays unchanged.
        // Español: Publica la infraestructura de aplicaciones como productos opt-in; Core permanece sin cambios.
        // 中文：将应用基础设施作为可选产品发布，不改变 Core 默认入口。
        .library(name: "PToolsDatabaseCore", targets: ["PToolsDatabaseCore"]),
        .library(name: "PToolsDatabase", targets: ["PToolsDatabase"]),
        .library(name: "PToolsAuthCore", targets: ["PToolsAuthCore"]),
        .library(name: "PToolsAuth", targets: ["PToolsAuth"]),
        .library(name: "PToolsSyncCore", targets: ["PToolsSyncCore"]),
        .library(name: "PToolsSync", targets: ["PToolsSync"]),
        .library(name: "PToolsTransferCore", targets: ["PToolsTransferCore"]),
        .library(name: "PToolsTransfer", targets: ["PToolsTransfer"]),
        .library(name: "PToolsStoreKit", targets: ["PToolsStoreKit"]),
        .library(name: "PToolsObservabilityCore", targets: ["PToolsObservabilityCore"]),
        .library(name: "PToolsObservability", targets: ["PToolsObservability"]),
        .library(name: "PToolsWebCore", targets: ["PToolsWebCore"]),
        .library(name: "PToolsWebBridge", targets: ["PToolsWebBridge"]),
        .library(name: "PToolsWeb", targets: ["PToolsWeb"]),
        .library(name: "PToolsMapCore", targets: ["PToolsMapCore"]),
        .library(name: "PToolsMap", targets: ["PToolsMap"]),
        .library(name: "PToolsAppIntegrity", targets: ["PToolsAppIntegrity"]),
        .library(name: "PToolsRealtimeCore", targets: ["PToolsRealtimeCore"]),
        .library(name: "PToolsRealtime", targets: ["PToolsRealtime"]),

        // ==========================================
        // 基础 UI 与细分组件模块
        // ==========================================
        .library(name: "PooToolsCustomerLabel", targets: ["PooToolsCustomerLabel"]),
        .library(name: "PooToolsProgressBar", targets: ["PooToolsProgressBar"]),
        .library(name: "PooToolsPageControl", targets: ["PooToolsPageControl"]),
        .library(name: "PooToolsLoading", targets: ["PooToolsLoading"]),
        .library(name: "PooToolsHud", targets: ["PooToolsHud"]),
        .library(name: "PooToolsLivePhoto", targets: ["PooToolsLivePhoto"]),
        .library(name: "PooToolsShare", targets: ["PooToolsShare"]),
        .library(name: "PooToolsPDF", targets: ["PooToolsPDF"]),
        .library(name: "PooToolsSVG", targets: ["PooToolsSVG"]),

        // ==========================================
        // 权限模块 (Permissions)
        // ==========================================
        .library(name: "PTCameraPermission", targets: ["PTCameraPermission"]),
        .library(name: "PTLocationPermission", targets: ["PTLocationPermission"]),
        .library(name: "PTCalendarPermission", targets: ["PTCalendarPermission"]),
        .library(name: "PTMotionPermission", targets: ["PTMotionPermission"]),
        .library(name: "PTTrackingPermission", targets: ["PTTrackingPermission"]),
        .library(name: "PTRemindersPermission", targets: ["PTRemindersPermission"]),
        .library(name: "PTSpeechPermission", targets: ["PTSpeechPermission"]),
        .library(name: "PTHealthPermission", targets: ["PTHealthPermission"]),
        .library(name: "PTFaceIDPermission", targets: ["PTFaceIDPermission"]),
        .library(name: "PTContactsPermission", targets: ["PTContactsPermission"]),
        .library(name: "PTMicPermission", targets: ["PTMicPermission"]),
        .library(name: "PTMediaPermission", targets: ["PTMediaPermission"]),
        .library(name: "PTBluetoothPermission", targets: ["PTBluetoothPermission"]),
        .library(name: "PTSiriPermission", targets: ["PTSiriPermission"]),
        .library(name: "PTNotificationPermission", targets: ["PTNotificationPermission"]),

        // ==========================================
        // 核心中上层依赖模块
        // ==========================================
        .library(name: "PooToolsNetwork", targets: ["PooToolsNetwork"]),
        .library(name: "PooToolsDataEncrypt", targets: ["PooToolsDataEncrypt"]),
        .library(name: "PooToolsSecurity", targets: ["PooToolsSecurity"]),
        .library(name: "PooToolsSearchBar", targets: ["PooToolsSearchBar"]),
        .library(name: "PooToolsSearch", targets: ["PooToolsSearch"]),
        .library(name: "PooToolsMediaViewer", targets: ["PooToolsMediaViewer"]),
        // English: Preserve the legacy VideoCache product while routing playback through PTools' native cache.
        // Español: Conserva el producto VideoCache heredado y dirige la reproducción a la caché nativa de PTools.
        // 中文：保留旧 VideoCache 产品，并将播放路由到 PTools 原生缓存。
        .library(name: "PooToolsVideoCache", targets: ["ptools"]),

        // ==========================================
        // 高级业务模块
        // ==========================================
        .library(name: "PooToolsImagePicker", targets: ["PooToolsImagePicker"]),
        .library(name: "PooToolsPhotoPicker", targets: ["PooToolsPhotoPicker"]),
        .library(name: "PooToolsHarbethKit", targets: ["PooToolsHarbethKit"]),
        // English: Expose the historical FilterCamera feature as one product over its real implementation targets.
        // Español: Expone la función FilterCamera histórica como un producto sobre sus targets reales.
        // 中文：将历史 FilterCamera 功能作为一个产品，暴露其真实实现 target。
        .library(name: "PooToolsFilterCamera", targets: ["PooToolsFilterCamera"]),
        // English: Keep the old HTML height calculator available without requiring the newer Web stack.
        // Español: Mantiene disponible el calculador de altura HTML antiguo sin exigir la nueva pila Web.
        // 中文：保留旧 HTML 高度计算器，无需引入新的 Web 栈。
        .library(name: "PooToolsWebKit", targets: ["PooToolsWebKit"]),
        .library(name: "PooToolsImageEditor", targets: ["PooToolsImageEditor"]),
        .library(name: "PooToolsVideoEditor", targets: ["PooToolsVideoEditor"]),
        .library(name: "PooToolsCheckDirtyWord", targets: ["PooToolsCheckDirtyWord"]),

        // ==========================================
        // 其他基础功能 Target 映射
        // ==========================================
        .library(name: "PooToolsStepper", targets: ["PooToolsStepper"]),
        .library(name: "PooToolsBankCard", targets: ["PooToolsBankCard"]),
        .library(name: "PooToolsBioID", targets: ["PooToolsBioID"]),
        .library(name: "PooToolsCalendar", targets: ["PooToolsCalendar"]),
        .library(name: "PooToolsTelephony", targets: ["PooToolsTelephony"]),
        .library(name: "PooToolsCheckBox", targets: ["PooToolsCheckBox"]),
        .library(name: "PooToolsCodeView", targets: ["PooToolsCodeView"]),
        .library(name: "PooToolsCountry", targets: ["PooToolsCountry"]),
        .library(name: "PooToolsGuide", targets: ["PooToolsGuide"]),
        .library(name: "PooToolsInstructions", targets: ["PooToolsInstructions"]),
        .library(name: "PooToolsInput", targets: ["PooToolsInput"]),
        .library(name: "PooToolsKeyboard", targets: ["PooToolsKeyboard"]),
        .library(name: "PooToolsKeyChain", targets: ["PooToolsKeyChain"]),
        .library(name: "PooToolsMotion", targets: ["PooToolsMotion"]),
        .library(name: "PooToolsPhoneInfo", targets: ["PooToolsPhoneInfo"]),
        .library(name: "PooToolsRateView", targets: ["PooToolsRateView"]),
        .library(name: "PooToolsScrollBanner", targets: ["PooToolsScrollBanner"]),
        .library(name: "PooToolsSegmented", targets: ["PooToolsSegmented"]),
        .library(name: "PooToolsHandSign", targets: ["PooToolsHandSign"]),
        .library(name: "PooToolsSlider", targets: ["PooToolsSlider"]),
        .library(name: "PooToolsCheckUpdate", targets: ["PooToolsCheckUpdate"]),
        .library(name: "PooToolsLayout", targets: ["PooToolsLayout"]),
        .library(name: "PooToolsLocation", targets: ["PooToolsLocation"]),
        .library(name: "PooToolsSmartScreenshot", targets: ["PooToolsSmartScreenshot"]),
        .library(name: "PooToolsPagingControl", targets: ["PooToolsPagingControl"]),
        .library(name: "PooToolsScanQRCode", targets: ["PooToolsScanQRCode"]),
        .library(name: "PooToolsStepCount", targets: ["PooToolsStepCount"]),
        .library(name: "PooToolsContact", targets: ["PooToolsContact"]),
        .library(name: "PooToolsVision", targets: ["PooToolsVision"]),
        .library(name: "PooToolsRouter", targets: ["PooToolsRouter"]),
        .library(name: "PooToolsPing", targets: ["PooToolsPing"]),
        .library(name: "PooToolsSpeedPanel", targets: ["PooToolsSpeedPanel"]),
        .library(name: "PooToolsNetworkSpeedTest", targets: ["PooToolsNetworkSpeedTest"]),
        .library(name: "PooToolsOSSKitSpeech", targets: ["PooToolsOSSKitSpeech"]),
        .library(name: "PooToolsiOS17Tips", targets: ["PooToolsiOS17Tips"]),
        .library(name: "PooToolsWhatsNewsKit", targets: ["PooToolsWhatsNewsKit"]),
        .library(name: "PooToolsHeartRate", targets: ["PooToolsHeartRate"]),
        .library(name: "PooToolsChinesePinyin", targets: ["PooToolsChinesePinyin"]),
        .library(name: "PooToolsCircle", targets: ["PooToolsCircle"]),
        .library(name: "PooToolsMessageKit", targets: ["PooToolsMessageKit"]),
        .library(name: "PooToolsSocketKit", targets: ["PooToolsSocketKit"]),
        .library(name: "PooToolsTipsView", targets: ["PooToolsTipsView"]),
        .library(name: "PooToolsPicker", targets: ["PooToolsPicker"]),

        // ==========================================
        // 调试工具模块 (DEBUG)
        // ==========================================
        .library(name: "PToolsDebugCore", targets: ["PToolsDebugCore"]),
        .library(name: "PToolsDebugConsoleCore", targets: ["PToolsDebugConsoleCore"]),
        .library(name: "PToolsDebugConsoleUI", targets: ["PToolsDebugConsoleUI"]),
        .library(name: "PToolsDebugMetricsCore", targets: ["PToolsDebugMetricsCore"]),
        .library(name: "PToolsDebugMetricsUI", targets: ["PToolsDebugMetricsUI"]),
        .library(name: "PToolsDebugInspectorCore", targets: ["PToolsDebugInspectorCore"]),
        .library(name: "PToolsDebugInspectorUI", targets: ["PToolsDebugInspectorUI"]),
        .library(name: "PToolsDebugInspectorLegacyUI", targets: ["PToolsDebugInspectorLegacyUI"]),
        .library(name: "PToolsDebugNetworkCore", targets: ["PToolsDebugNetworkCore"]),
        .library(name: "PToolsDebugInventoryCore", targets: ["PToolsDebugInventoryCore"]),
        .library(name: "PToolsDebugStorageCore", targets: ["PToolsDebugStorageCore"]),
        .library(name: "PooToolsDEBUG", targets: ["PooToolsDEBUG"]),
        // Explicit opt-in transport of redacted DebugNetwork events; omitted from PooToolsAll.
        .library(name: "PToolsStudioProtocolCore", targets: ["PToolsStudioProtocolCore"]),
        .library(name: "PToolsDebugStudioBridge", targets: ["PToolsDebugStudioBridge"]),
        .library(name: "PooToolsDEBUGTrackingEyes", targets: ["PooToolsDEBUGTrackingEyes"]),
        .library(name: "PooToolsLaunchTimeProfiler", targets: ["PooToolsLaunchTimeProfiler"]),

        // ==========================================
        // 整合全家桶 (供需要一次性引入全部功能的开发者使用)
        // ==========================================
        .library(name: "PooToolsAll", targets: [
            "ptools", "PToolsLogging", "PToolsDate", "PToolsSymbols", "PToolsModelCore", "PToolsModel",
            "PToolsModelUIKit", "PToolsModelCombine",
            "PToolsConstraintLayout",
            "PToolsConnectivity", "PToolsStorageCore", "PToolsStorage", "PToolsRouteCore",
            "PToolsDeepLink", "PToolsNotifications", "PToolsBackgroundTasks",
            "PToolsTheme", "PToolsAccessibility", "PToolsContentState", "PToolsForm", "PooToolsSplitView",
            "PToolsBluetooth", "PToolsDocuments", "PToolsSimulationCore", "PToolsSimulation",
            "PToolsConfiguration", "PToolsFeedback", "PToolsAudio", "PToolsAppIntents",
            "PToolsWidgetCore", "PToolsActivities",
            "PToolsPermissionCore", "PToolsPermissionUI", "PToolsOverlay", "PooToolsBanner", "PooToolsPopover",
            "PooToolsMediaCore",
            "PToolsHTTPServer", "PToolsHTTPFilePortal",
            "PooToolsCustomerLabel", "PooToolsProgressBar", "PooToolsPageControl", "PooToolsLoading",
            "PooToolsHud", "PooToolsLivePhoto", "PooToolsShare", "PooToolsPDF",
            "PooToolsSVG",
            "PTCameraPermission", "PTLocationPermission", "PTCalendarPermission", "PTMotionPermission",
            "PTTrackingPermission", "PTRemindersPermission", "PTSpeechPermission", "PTHealthPermission",
            "PTFaceIDPermission", "PTContactsPermission", "PTMicPermission", "PTMediaPermission",
            "PTBluetoothPermission", "PTSiriPermission", "PTNotificationPermission",
            "PooToolsNetwork", "PooToolsDataEncrypt", "PooToolsSecurity", "PooToolsSearchBar", "PooToolsSearch",
            "PooToolsMediaViewer", "PooToolsImagePicker", "PooToolsPhotoPicker", "PooToolsHarbethKit",
            "PooToolsImageEditor", "PooToolsVideoEditor", "PooToolsCheckDirtyWord", "PooToolsStepper",
            "PooToolsBankCard", "PooToolsBioID", "PooToolsCalendar", "PooToolsTelephony", "PooToolsCheckBox",
            "PooToolsCodeView", "PooToolsCountry", "PooToolsGuide", "PooToolsInstructions", "PooToolsInput", "PooToolsKeyboard",
            "PooToolsKeyChain", "PooToolsMotion", "PooToolsPhoneInfo", "PooToolsRateView", "PooToolsScrollBanner",
            "PooToolsSegmented", "PooToolsHandSign", "PooToolsSlider", "PooToolsCheckUpdate", "PooToolsLayout",
            "PooToolsLocation", "PooToolsSmartScreenshot", "PooToolsPagingControl", "PooToolsScanQRCode",
            "PooToolsStepCount", "PooToolsContact", "PooToolsVision", "PooToolsRouter", "PooToolsPing",
            "PooToolsSpeedPanel", "PooToolsNetworkSpeedTest", "PooToolsOSSKitSpeech", "PooToolsiOS17Tips",
            "PooToolsWhatsNewsKit", "PooToolsHeartRate", "PooToolsChinesePinyin", "PooToolsCircle",
            "PooToolsMessageKit", "PooToolsSocketKit", "PooToolsTipsView",
            "PooToolsDEBUG", "PooToolsDEBUGTrackingEyes","PooToolsLaunchTimeProfiler","PooToolsPicker"
        ])
    ],
    dependencies: [
        // Core 依赖
        .package(url: "https://github.com/SnapKit/SnapKit.git", exact: "5.7.1"),
        .package(url: "https://github.com/hackiftekhar/IQKeyboardManager.git", exact: "8.0.3"),
        .package(url: "https://github.com/onevcat/Kingfisher.git", exact: "8.9.0"),
        .package(url: "https://github.com/iAmMccc/SmartCodable.git", from: "4.0.0"),
        .package(url: "https://github.com/kakaopensource/KakaJSON.git", exact: "1.1.2"),
        .package(url: "https://github.com/airbnb/lottie-ios.git", from: "4.4.0"),
        
        // English: Keep feature dependencies explicit and reproducible.
        // Español: Mantén las dependencias de funciones explícitas y reproducibles.
        // 中文：保持功能依赖显式且可复现。
        .package(url: "https://github.com/Alamofire/Alamofire.git", from: "5.8.0"),
        // English: Swift-JWT owns its Kitura cryptography dependencies transitively; do not duplicate them in PTools.
        // Español: Swift-JWT mantiene sus dependencias criptográficas de Kitura de forma transitiva; PTools no las duplica.
        // 中文：Swift-JWT 通过传递依赖维护 Kitura 加密组件，PTools 不再重复声明它们。
        
        .package(url: "https://github.com/krzyzanowskim/CryptoSwift.git", from: "1.8.0"),
        .package(url: "https://github.com/PhoneNumberKit/PhoneNumberKit.git", from: "5.0.0"),
        .package(url: "https://github.com/yangKJ/Harbeth.git", exact: "3.0.0"),
        .package(url: "https://github.com/pocketsvg/PocketSVG.git", from: "2.7.0"),
        .package(url: "https://github.com/apple/swift-protobuf.git", exact: "1.37.0"),
        .package(url: "https://github.com/Kitura/Swift-JWT.git", exact: "4.0.0"),
        // English: Keep SwiftSyntax isolated to the SwiftPM macro product; Core remains Foundation-only.
        // Español: Mantiene SwiftSyntax aislado en el producto de macros SwiftPM; Core sigue usando solo Foundation.
        // 中文：仅让 SwiftPM 宏产品依赖 SwiftSyntax，Core 继续保持 Foundation-only。
        .package(url: "https://github.com/swiftlang/swift-syntax.git", from: "600.0.0")

    ],
    targets: [
        // English: Keep logging below UIKit, Debug and feature modules.
        // Español: Mantén logging por debajo de UIKit, Debug y los módulos de funciones.
        // 中文：让日志层位于 UIKit、Debug 和功能模块之下。
        .target(
            name: "PToolsLogging",
            path: "PooToolsSource/PToolsLogging",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        // English: PToolsCore contains only value types, URL parsing, and Foundation/Objective-C compatibility helpers.
        // Español: PToolsCore solo contiene tipos de valor, análisis URL y compatibilidad de Foundation/Objective-C.
        // 中文：PToolsCore 只包含值类型、URL 解析以及 Foundation/Objective-C 兼容辅助能力。
        .target(
            name: "PToolsCore",
            path: "PooToolsSource/PToolsCore",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        // English: Keep application-link contracts Foundation-first and platform adapters conditional.
        // Español: Mantiene los contratos de enlaces basados en Foundation y los adaptadores condicionados por plataforma.
        // 中文：应用链接契约以 Foundation 为基础，平台适配器按条件编译。
        .target(
            name: "PToolsApplicationLinks",
            path: "PooToolsSource/PToolsAppz",
            swiftSettings: [
                .define("POOTOOLS_APPLICATION_LINKS"),
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        .target(
            name: "PToolsVariantCore",
            path: "PooToolsSource/PToolsVariantCore",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        // English: Keep the native layout engine independent from the PTools umbrella and SnapKit.
        // Español: Mantiene el motor nativo de layout independiente del umbrella PTools y de SnapKit.
        // 中文：让原生布局引擎独立于 PTools umbrella 和 SnapKit。
        .target(
            name: "PToolsConstraintLayout",
            path: "PooToolsSource/PToolsConstraintLayout",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        .target(
            name: "PToolsAcknowledgementsCore",
            path: "PooToolsSource/PToolsAcknowledgementsCore",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        .target(
            name: "PToolsAcknowledgements",
            dependencies: [
                "PToolsAcknowledgementsCore",
                "SnapKit",
                .target(name: "PooToolsSearch", condition: .when(platforms: [.iOS, .tvOS, .visionOS])),
                // English: Reuse the PTools base controller on UIKit platforms without coupling the headless product.
                // Español: Reutiliza el controlador base de PTools en plataformas UIKit sin acoplar el producto headless.
                // 中文：在 UIKit 平台复用 PTools 基类，同时不耦合纯数据产品。
                .target(name: "ptools", condition: .when(platforms: [.iOS, .tvOS, .visionOS]))
            ],
            path: "PooToolsSource/PToolsAcknowledgements",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        // English: PTModelCore has no UIKit, SmartCodable, KakaJSON, or runtime reflection dependency.
        // Español: PTModelCore no depende de UIKit, SmartCodable, KakaJSON ni reflexión en tiempo de ejecución.
        // 中文：PTModelCore 不依赖 UIKit、SmartCodable、KakaJSON 或运行时反射。
        .target(
            name: "PToolsModelCore",
            path: "PooToolsSource/PToolsModelCore",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        // English: Keep macro implementation isolated from the Foundation-only runtime and CocoaPods source target.
        // Español: Mantiene la implementación de macros aislada del runtime Foundation-only y del target de CocoaPods.
        // 中文：将宏实现与 Foundation-only runtime 和 CocoaPods 源码 target 隔离。
        .macro(
            name: "PToolsModelMacroPlugin",
            dependencies: [
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftSyntaxBuilder", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax")
            ],
            path: "PToolsModelMacros",
            sources: ["PTModelMacros.swift"]
        ),
        // English: PToolsModel is the high-level product and currently re-exports PTModelCore.
        // Español: PToolsModel es el producto de alto nivel y actualmente reexporta PTModelCore.
        // 中文：PToolsModel 是高级产品层，目前重新导出 PTModelCore。
        .target(
            name: "PToolsModel",
            dependencies: ["PToolsModelCore", "PToolsModelMacroPlugin"],
            path: "PooToolsSource/PToolsModel",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        .target(
            name: "PToolsModelLegacySmartCodable",
            dependencies: ["SmartCodable"],
            path: "PooToolsSource/PToolsModelLegacySmartCodable",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "PToolsModelLegacyKakaJSON",
            dependencies: ["KakaJSON"],
            path: "PooToolsSource/PToolsModelLegacyKakaJSON",
            sources: ["PTLegacyKakaJSONAdapter.swift"],
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "PToolsModelUIKit",
            dependencies: ["PToolsModelCore"],
            path: "PooToolsSource/PToolsModelUIKit",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "PToolsModelCombine",
            path: "PooToolsSource/PToolsModelCombine",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .executableTarget(
            name: "PTModelBenchmark",
            dependencies: ["PToolsModel"],
            path: "Benchmarks/PTModel/Runner",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        .executableTarget(
            name: "PTModelLegacySmartCodableFixture",
            dependencies: [
                "PToolsModelLegacySmartCodable",
                .product(name: "SmartCodable", package: "SmartCodable")
            ],
            path: "Fixtures/PTModelConsumers/SmartCodableLegacyApp"
        ),
        .executableTarget(
            name: "PTModelLegacyKakaJSONFixture",
            dependencies: [
                "PToolsModelLegacyKakaJSON",
                .product(name: "KakaJSON", package: "KakaJSON")
            ],
            path: "Fixtures/PTModelConsumers/KakaJSONLegacyApp"
        ),
        .executableTarget(
            name: "PTModelMixedLegacyFixture",
            dependencies: ["PToolsModelLegacySmartCodable", "PToolsModelLegacyKakaJSON"],
            path: "Fixtures/PTModelConsumers/MixedLegacyApp"
        ),
        .executableTarget(
            name: "PTModelOnlyFixture",
            dependencies: ["PToolsModel"],
            path: "Fixtures/PTModelConsumers/PTModelOnlyApp"
        ),
        .executableTarget(
            name: "PTAcknowledgementsGenerator",
            dependencies: ["PToolsAcknowledgementsCore"],
            path: "Tools/PTAcknowledgementsGenerator",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        // English: PToolsDevice has no PTools or third-party dependency and is safe to reuse across Apple platforms.
        // Español: PToolsDevice no depende de PTools ni de terceros y puede reutilizarse en plataformas Apple.
        // 中文：PToolsDevice 不依赖 PTools 或第三方库，可在 Apple 平台间复用。
        .target(
            name: "PToolsDevice",
            path: "PooToolsSource/PToolsDevice",
            resources: [
                .process("PrivacyInfo.xcprivacy")
            ],
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        // English: Keep date semantics independent from UIKit and third-party date libraries.
        // Español: Mantiene la semántica de fechas independiente de UIKit y de bibliotecas de terceros.
        // 中文：让日期语义独立于 UIKit 和第三方日期库。
        .target(
            name: "PToolsDate",
            path: "PooToolsSource/PToolsDate",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        // English: PToolsUIFoundation owns the standalone SnapKit UI helper without changing legacy source paths.
        // Español: PToolsUIFoundation posee el auxiliar UI independiente de SnapKit sin cambiar las rutas heredadas.
        // 中文：PToolsUIFoundation 独立承载 SnapKit UI 辅助能力，同时不改变旧源码路径。
        .target(
            name: "PToolsUIFoundation",
            dependencies: ["PToolsCore", "SnapKit"],
            path: "PooToolsSource/PToolsUIFoundation",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        // English: Keep SplitView on top of existing UIKit and scene/navigation infrastructure.
        // Español: Mantiene SplitView sobre la infraestructura UIKit, de escenas y navegación existente.
        // 中文：让 SplitView 建立在现有 UIKit、Scene 和导航基础设施之上。
        .target(
            name: "PooToolsSplitView",
            dependencies: ["ptools"],
            path: "PooToolsSource/SplitView",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        // English: Keep scene, host, window, hit-testing, and transition primitives below feature UI.
        // Español: Mantiene escenas, hosts, ventanas, hit-testing y transiciones por debajo de la UI de funciones.
        // 中文：将 Scene、Host、Window、命中测试和转场原语放在功能 UI 之下。
        .target(
            name: "PToolsOverlay",
            dependencies: ["PToolsCore", "PToolsUIFoundation", "PToolsLogging"],
            path: "PooToolsSource/Overlay",
            swiftSettings: [
                .define("POOTOOLS_OVERLAY"),
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        // English: Keep banner content and queue behavior opt-in on top of OverlayCore.
        // Español: Mantiene el contenido y la cola de banners como una capa opcional sobre OverlayCore.
        // 中文：让 Banner 内容和队列能力作为 OverlayCore 之上的可选层。
        .target(
            name: "PooToolsBanner",
            dependencies: ["PToolsOverlay", "PToolsSymbols", "PToolsLogging", "PToolsCore", "SnapKit"],
            path: "PooToolsSource/Banner",
            swiftSettings: [
                .define("POOTOOLS_BANNER"),
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        // English: Keep popover product semantics separate from the shared overlay infrastructure.
        // Español: Mantiene la semántica del producto popover separada de la infraestructura overlay compartida.
        // 中文：让 Popover 产品语义与共享浮层基础设施保持分离。
        .target(
            name: "PooToolsPopover",
            dependencies: ["PToolsOverlay", "PToolsSymbols", "PToolsCore"],
            path: "PooToolsSource/Popover",
            swiftSettings: [
                .define("POOTOOLS_POPOVER"),
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        // English: PToolsSymbols contains only Foundation/UIKit adapters and checked-in catalog data.
        // Español: PToolsSymbols solo contiene adaptadores Foundation/UIKit y datos de catálogo versionados.
        // 中文：PToolsSymbols 只包含 Foundation/UIKit 适配层和已提交的目录数据。
        .target(
            name: "PToolsSymbols",
            path: "PooToolsSource/PToolsSymbols",
            resources: [
                .process("Resources")
            ],
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        // English: Keep permission state, errors, and request protocols independent from UIKit and feature modules.
        // Español: Mantén el estado, los errores y los protocolos de permisos independientes de UIKit y de los módulos de funciones.
        // 中文：让权限状态、错误和请求协议独立于 UIKit 与具体功能模块。
        .target(
            name: "PToolsPermissionCore",
            path: "PooToolsSource/PToolsPermissionCore",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        // English: Keep UIKit-only settings presentation optional and isolated from system permission services.
        // Español: Mantén opcional la presentación de ajustes basada en UIKit y aislada de los servicios de permisos.
        // 中文：让基于 UIKit 的设置页展示保持可选，并与系统权限服务隔离。
        .target(
            name: "PToolsPermissionUI",
            dependencies: ["PToolsPermissionCore", "PToolsUIFoundation"],
            path: "PooToolsSource/PToolsPermissionUI",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        // English: MediaCore contains only Foundation value contracts and never imports a concrete media framework.
        // Español: MediaCore solo contiene contratos de valor de Foundation y nunca importa un framework multimedia concreto.
        // 中文：MediaCore 只包含 Foundation 值类型契约，不导入具体媒体框架。
        .target(
            name: "PooToolsMediaCore",
            path: "PooToolsSource/PToolsMediaCore",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        // English: Keep the HTTP core Foundation/Network-only and strictly Sendable.
        // Español: Mantiene el núcleo HTTP basado solo en Foundation/Network y estrictamente Sendable.
        // 中文：让 HTTP 核心仅依赖 Foundation/Network，并启用严格 Sendable 检查。
        .target(
            name: "PToolsHTTPServer",
            path: "PooToolsSource/PToolsHTTPServer",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ],
            linkerSettings: [
                .linkedLibrary("z")
            ]
        ),
        .target(
            name: "PToolsHTTPFilePortal",
            dependencies: ["PToolsHTTPServer"],
            path: "PooToolsSource/PToolsHTTPFilePortal",
            resources: [.process("Resources")],
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        // English: Keep platform infrastructure below UIKit, Network and Debug.
        // Español: Mantiene la infraestructura de plataforma por debajo de UIKit, Network y Debug.
        // 中文：让平台基础设施位于 UIKit、Network 与 Debug 之下。
        .target(
            name: "PToolsConnectivity",
            path: "PooToolsSource/PToolsConnectivity",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        .target(
            name: "PToolsStorageCore",
            path: "PooToolsSource/PToolsStorageCore",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        .target(
            name: "PToolsStorage",
            dependencies: ["PToolsStorageCore", "PooToolsKeyChain"],
            path: "PooToolsSource/PToolsStorage",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        // English: RouteCore and DeepLink stay Foundation-only; UIKit presentation is optional.
        // Español: RouteCore y DeepLink solo dependen de Foundation; la presentación UIKit es opcional.
        // 中文：RouteCore 和 DeepLink 仅依赖 Foundation，UIKit 展示保持可选。
        .target(
            name: "PToolsRouteCore",
            path: "PooToolsSource/PToolsRouteCore",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        .target(
            name: "PToolsDeepLink",
            dependencies: ["PToolsRouteCore"],
            path: "PooToolsSource/PToolsDeepLink",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        .target(
            name: "PToolsNotifications",
            dependencies: ["PToolsRouteCore", "PTNotificationPermission"],
            path: "PooToolsSource/PToolsNotifications",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        .target(
            name: "PToolsBackgroundTasks",
            path: "PooToolsSource/PToolsBackgroundTasks",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        // English: Theme and accessibility depend on UI foundation only; no feature module is pulled upward.
        // Español: Theme y accessibility dependen solo de UI foundation; ningún módulo de función sube hacia arriba.
        // 中文：Theme 和 Accessibility 只依赖 UIFoundation，不向上引入功能模块。
        .target(
            name: "PToolsTheme",
            dependencies: ["PToolsUIFoundation"],
            path: "PooToolsSource/PToolsTheme",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "PToolsAccessibility",
            dependencies: ["PToolsUIFoundation"],
            path: "PooToolsSource/PToolsAccessibility",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "PToolsContentState",
            dependencies: ["ptools", "PToolsTheme", "PToolsAccessibility", "PToolsConnectivity", "SnapKit"],
            path: "PooToolsSource/PToolsContentState",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "PToolsForm",
            // English: Declare every PTools control used by the form renderer explicitly for SwiftPM consumers.
            // Español: Declara explícitamente cada control PTools usado por el renderer de formularios para consumidores SwiftPM.
            // 中文：为 SwiftPM Consumer 显式声明表单渲染器使用的全部 PTools 控件。
            dependencies: ["ptools", "PToolsCore", "PToolsTheme", "PToolsContentState", "PToolsAccessibility", "PToolsSymbols", "PooToolsPicker", "PooToolsCheckBox", "PooToolsSlider", "PooToolsInput", "PooToolsStepper", "SnapKit"],
            path: "PooToolsSource/PToolsForm",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "PToolsBluetooth",
            path: "PooToolsSource/PToolsBluetooth",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "PToolsDocuments",
            dependencies: ["PooToolsPDF", "SnapKit"],
            path: "PooToolsSource/PToolsDocuments",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "PToolsSimulationCore",
            path: "PooToolsSource/PToolsSimulationCore",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "PToolsSimulation",
            dependencies: ["PToolsSimulationCore", "PToolsConnectivity", "PToolsBluetooth", "PToolsCore", "PToolsDevice"],
            path: "PooToolsSource/PToolsSimulation",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        // English: Configuration uses the existing typed storage actor and remains vendor-neutral.
        // Español: Configuration usa el actor de almacenamiento tipado existente y permanece neutral frente a proveedores.
        // 中文：Configuration 复用现有类型化存储 actor，并保持与厂商无关。
        .target(
            name: "PToolsConfiguration",
            dependencies: ["PToolsStorage", "PToolsStorageCore"],
            path: "PooToolsSource/PToolsConfiguration",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        // English: Feedback owns only native UIKit and CoreHaptics adapters.
        // Español: Feedback solo contiene adaptadores nativos de UIKit y CoreHaptics.
        // 中文：Feedback 只承载 UIKit 和 CoreHaptics 原生适配。
        .target(
            name: "PToolsFeedback",
            dependencies: ["PToolsCore"],
            path: "PooToolsSource/PToolsFeedback",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        // English: Audio coordinates AVFoundation without becoming a media-player replacement.
        // Español: Audio coordina AVFoundation sin convertirse en un reemplazo de reproductor multimedia.
        // 中文：Audio 协调 AVFoundation，但不替代完整媒体播放器。
        .target(
            name: "PToolsAudio",
            dependencies: ["PTMicPermission"],
            path: "PooToolsSource/PToolsAudio",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        // English: AppIntents bridges Apple's static declarations to the Foundation route contract.
        // Español: AppIntents conecta las declaraciones estáticas de Apple con el contrato de rutas de Foundation.
        // 中文：AppIntents 将 Apple 的静态声明桥接到 Foundation 路由契约。
        .target(
            name: "PToolsAppIntents",
            dependencies: ["PToolsRouteCore"],
            path: "PooToolsSource/PToolsAppIntents",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        // English: WidgetCore stays Foundation-first and uses explicit App Group storage identifiers.
        // Español: WidgetCore prioriza Foundation y usa identificadores de almacenamiento App Group explícitos.
        // 中文：WidgetCore 以 Foundation 为首，并要求显式传入 App Group 标识。
        .target(
            name: "PToolsWidgetCore",
            dependencies: ["PToolsStorage", "PToolsStorageCore", "PToolsRouteCore", "PToolsDeepLink"],
            path: "PooToolsSource/PToolsWidgetCore",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        // English: Activities contains only the ActivityKit lifecycle adapter and typed diagnostics.
        // Español: Activities solo contiene el adaptador del ciclo de vida de ActivityKit y diagnósticos tipados.
        // 中文：Activities 只提供 ActivityKit 生命周期适配和类型化诊断。
        .target(
            name: "PToolsActivities",
            path: "PooToolsSource/PToolsActivities",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        // English: Database contracts remain Foundation-only and the implementation links Apple's SQLite3.
        // Español: Los contratos de base de datos solo usan Foundation y la implementación enlaza SQLite3 de Apple.
        // 中文：数据库契约仅依赖 Foundation，实现层链接 Apple 系统 SQLite3。
        .target(
            name: "PToolsDatabaseCore",
            path: "PooToolsSource/PToolsDatabaseCore",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "PToolsDatabase",
            dependencies: ["PToolsDatabaseCore"],
            path: "PooToolsSource/PToolsDatabase",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")],
            linkerSettings: [.linkedLibrary("sqlite3")]
        ),
        .target(
            name: "PToolsAuthCore",
            path: "PooToolsSource/PToolsAuthCore",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "PToolsAuth",
            dependencies: ["PToolsAuthCore", "PToolsStorage", "PToolsStorageCore"],
            path: "PooToolsSource/PToolsAuth",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "PToolsTransferCore",
            path: "PooToolsSource/PToolsTransferCore",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "PToolsTransfer",
            dependencies: ["PToolsTransferCore"],
            path: "PooToolsSource/PToolsTransfer",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "PToolsSyncCore",
            path: "PooToolsSource/PToolsSyncCore",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "PToolsSync",
            dependencies: ["PToolsSyncCore", "PToolsDatabase", "PToolsDatabaseCore", "PToolsConnectivity"],
            path: "PooToolsSource/PToolsSync",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "PToolsStoreKit",
            path: "PooToolsSource/PToolsStoreKit",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "PToolsObservabilityCore",
            dependencies: ["PToolsCore"],
            path: "PooToolsSource/PToolsObservabilityCore",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "PToolsObservability",
            dependencies: ["PToolsObservabilityCore", "PToolsLogging"],
            path: "PooToolsSource/PToolsObservability",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "PToolsWebCore",
            path: "PooToolsSource/PToolsWebCore",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "PToolsWebBridge",
            dependencies: ["PToolsWebCore"],
            path: "PooToolsSource/PToolsWebBridge",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "PToolsWeb",
            dependencies: ["PToolsWebBridge", "SnapKit"],
            path: "PooToolsSource/PToolsWeb",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        // English: This compatibility target owns only PTHTMLHeightCalculator and stays independent from PToolsWeb.
        // Español: Este target de compatibilidad solo contiene PTHTMLHeightCalculator y permanece independiente de PToolsWeb.
        // 中文：这个兼容 target 只负责 PTHTMLHeightCalculator，并独立于 PToolsWeb。
        .target(
            name: "PooToolsWebKit",
            dependencies: ["ptools"],
            path: "PooToolsSource/WebKit",
            swiftSettings: [
                .define("POOTOOLS_WEBKIT"),
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        .target(
            name: "PToolsMapCore",
            path: "PooToolsSource/PToolsMapCore",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "PToolsMap",
            dependencies: ["PToolsMapCore"],
            path: "PooToolsSource/PToolsMap",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "PToolsAppIntegrity",
            path: "PooToolsSource/PToolsAppIntegrity",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "PToolsRealtimeCore",
            path: "PooToolsSource/PToolsRealtimeCore",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "PToolsRealtime",
            dependencies: ["PToolsRealtimeCore", "PooToolsSocketKit"],
            path: "PooToolsSource/PToolsRealtime",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        // ==========================================
        // 核心基座模块 (Core)
        // ==========================================
        // English: Keep the catalog, generated compatibility names, and immutable metadata Foundation-only.
        // Español: Mantiene el catálogo, los nombres de compatibilidad generados y los metadatos inmutables basados solo en Foundation.
        // 中文：将字体目录、生成的兼容名称和不可变元数据保持在 Foundation-only target 中。
        .target(
            name: "PToolsFontCatalogCore",
            path: "PooToolsSource",
            // The shared source root also contains privacy manifests owned by
            // PToolsDevice and the umbrella ptools target. Keep them out of
            // this Foundation-only catalog target.
            exclude: ["Resource/PrivacyInfo.xcprivacy", "PToolsDevice/PrivacyInfo.xcprivacy"],
            sources: [
                "PToolsFontCore/PTFontMetadata.swift",
                "Font/FontName.swift",
                "Font/PTFontCatalog.swift",
                "Font/Generated/PTFontCatalog.generated.swift",
                "Font/Generated/PTFontCompatibility.generated.swift"
            ]
        ),
        // English: Re-export the public PTools feature products for the legacy Example
        // target. CocoaPods exposed these symbols through `import PooTools`; the
        // compatibility target preserves that source-level contract without merging
        // the implementation targets back together.
        // Español: Reexporta los productos públicos de PTools para el target Example
        // heredado. CocoaPods exponía estos símbolos mediante `import PooTools`.
        // 中文：为旧 Demo 重新导出公开的 PTools 功能产品。CocoaPods 以前通过
        // `import PooTools` 暴露这些符号；这里保留源码契约，但不合并实现 target。
        .target(
            name: "PooTools",
            dependencies: [
                "ptools", "PToolsLogging", "PToolsDate", "PToolsSymbols", "PToolsModelCore", "PToolsModel",
                "PToolsAcknowledgementsCore", "PToolsAcknowledgements", "PToolsAuthCore", "PToolsAuth",
                "PToolsSyncCore", "PToolsSync", "PToolsDatabaseCore", "PToolsDatabase",
                "PToolsTransferCore", "PToolsTransfer", "PToolsStoreKit",
                "PToolsObservabilityCore", "PToolsObservability",
                "PToolsWebCore", "PToolsWebBridge", "PToolsWeb",
                "PToolsMapCore", "PToolsMap", "PToolsAppIntegrity",
                "PToolsRealtimeCore", "PToolsRealtime",
                "PToolsNetworkModelCore", "PToolsFontCatalogCore",
                "PToolsModelUIKit", "PToolsModelCombine", "PToolsConstraintLayout",
                "PToolsConnectivity", "PToolsStorageCore", "PToolsStorage", "PToolsRouteCore",
                "PToolsDeepLink", "PToolsNotifications", "PToolsBackgroundTasks",
                "PToolsTheme", "PToolsAccessibility", "PToolsContentState", "PToolsForm", "PooToolsSplitView",
                "PToolsBluetooth", "PToolsDocuments", "PToolsSimulationCore", "PToolsSimulation",
                "PToolsConfiguration", "PToolsFeedback", "PToolsAudio", "PToolsAppIntents",
                "PToolsWidgetCore", "PToolsActivities", "PToolsPermissionCore", "PToolsPermissionUI",
                "PToolsOverlay", "PooToolsBanner", "PooToolsPopover", "PooToolsMediaCore",
                "PToolsHTTPServer", "PToolsHTTPFilePortal",
                "PooToolsCustomerLabel", "PooToolsProgressBar", "PooToolsPageControl", "PooToolsLoading",
                "PooToolsHud", "PooToolsLivePhoto", "PooToolsShare", "PooToolsPDF", "PooToolsSVG",
                "PTCameraPermission", "PTLocationPermission", "PTCalendarPermission", "PTMotionPermission",
                "PTTrackingPermission", "PTRemindersPermission", "PTSpeechPermission", "PTHealthPermission",
                "PTFaceIDPermission", "PTContactsPermission", "PTMicPermission", "PTMediaPermission",
                "PTBluetoothPermission", "PTSiriPermission", "PTNotificationPermission",
                "PooToolsNetwork", "PooToolsDataEncrypt", "PooToolsSecurity", "PooToolsSearchBar", "PooToolsSearch",
                "PooToolsMediaViewer", "PooToolsImagePicker", "PooToolsPhotoPicker", "PooToolsHarbethKit", "PooToolsFilterCamera",
                "PooToolsImageEditor", "PooToolsVideoEditor", "PooToolsCheckDirtyWord", "PooToolsStepper",
                "PooToolsBankCard", "PooToolsBioID", "PooToolsCalendar", "PooToolsTelephony", "PooToolsCheckBox",
                "PooToolsCodeView", "PooToolsCountry", "PooToolsGuide", "PooToolsInstructions", "PooToolsInput",
                "PooToolsKeyboard", "PooToolsKeyChain", "PooToolsMotion", "PooToolsPhoneInfo", "PooToolsRateView",
                "PooToolsScrollBanner", "PooToolsSegmented", "PooToolsHandSign", "PooToolsSlider", "PooToolsCheckUpdate",
                "PooToolsLayout", "PooToolsLocation", "PooToolsSmartScreenshot", "PooToolsPagingControl",
                "PooToolsScanQRCode", "PooToolsStepCount", "PooToolsContact", "PooToolsVision", "PooToolsRouter",
                "PooToolsPing", "PooToolsSpeedPanel", "PooToolsNetworkSpeedTest", "PooToolsOSSKitSpeech",
                "PooToolsiOS17Tips", "PooToolsWhatsNewsKit", "PooToolsHeartRate", "PooToolsChinesePinyin",
                "PooToolsCircle", "PooToolsMessageKit", "PooToolsSocketKit", "PooToolsTipsView", "PooToolsPicker",
                "PooToolsDEBUG", "PooToolsDEBUGTrackingEyes", "PooToolsLaunchTimeProfiler", "PToolsDebugStudioBridge"
            ],
            path: "PooToolsSource",
            exclude: ["Resource/PrivacyInfo.xcprivacy", "PToolsDevice/PrivacyInfo.xcprivacy"],
            sources: ["PooToolsCompat.swift"]
        ),
        .target(
            name: "ptools",
            dependencies: [
                "PToolsLogging",
                "PToolsCore",
                "PToolsApplicationLinks",
                "PToolsTransferCore",
                "PToolsConstraintLayout",
                "PToolsDate",
                "PToolsUIFoundation",
                "PToolsPermissionCore",
                "PToolsDevice",
                "PToolsFontCatalogCore",
                "SnapKit",
                .product(name: "IQKeyboardManagerSwift", package: "IQKeyboardManager"),
                "Kingfisher",
                "PToolsSymbols",
                .product(name: "Lottie", package: "lottie-ios"),
                
            ],
            path: "PooToolsSource",
            exclude: ["PToolsDevice/PrivacyInfo.xcprivacy"],
            sources: [
                "Core", "Blur", "ActionsheetAndAlert", "Base", "AppStore",
                "ApplicationFunction", "BlackMagic", "Button", "Category",
                "Log", "StatusBar", "Protocol", "Animation", "PermissionCore",
                "PhotoLibraryPermission", "AppDelegate", "Foundation",
                "Language", "DarkMode", "Line", "Badge", "Rotation", "Switch",
                "Colors", "Font/PTFont.swift", "Font/PTFontDescriptor.swift", "Font/PTFontRuntime.swift",
                "FloatPanel", "SideMenuControl", "iCloud"
            ],
            resources: [
                .process("Resource")
            ],
            swiftSettings: [
                .define("POOTOOLS_TABBAR"),
                .define("POOTOOLS_PICKER"),
                .define("POOTOOLS_APPLICATION_LINKS"),
                .define("POOTOOLS_LAUNCHTIMEPROFILER"),
                .define("POOTOOLS_VIDEOCACHE"),
                .define("POOTOOLS_SPLIT_CORE"),
                .define("POOTOOLS_SPLIT_UIFOUNDATION"),
                .define("POOTOOLS_SPLIT_PERMISSION_CORE"),
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),

        // ==========================================
        // 基础 UI 与细分组件模块
        // ==========================================
        .target(name: "PooToolsCustomerLabel", dependencies: ["ptools", "SnapKit"], path: "PooToolsSource/Label", swiftSettings: [.define("POOTOOLS_CUSTOMERLABEL")]),
        .target(name: "PooToolsProgressBar", dependencies: ["ptools", "SnapKit"], path: "PooToolsSource/ProgressBar", swiftSettings: [.define("POOTOOLS_PROGRESSBAR")]),
        .target(name: "PooToolsPageControl", dependencies: ["ptools", "PToolsCore"], path: "PooToolsSource/PageControl", swiftSettings: [.define("POOTOOLS_PAGECONTROL")]),
        .target(name: "PooToolsLoading", dependencies: ["ptools", "SnapKit"], path: "PooToolsSource/Loading", swiftSettings: [.define("POOTOOLS_LOADING")]),
        .target(name: "PooToolsHud", dependencies: ["ptools", "PooToolsProgressBar", "SnapKit"], path: "PooToolsSource/Hud", swiftSettings: [.define("POOTOOLS_HUD")]),
        .target(name: "PooToolsLivePhoto", dependencies: ["ptools"], path: "PooToolsSource/LivePhoto", swiftSettings: [.define("POOTOOLS_LIVEPHOTO")]),
        .target(name: "PooToolsShare", dependencies: ["ptools", "PooToolsCustomerLabel", "SnapKit"], path: "PooToolsSource/Share", swiftSettings: [.define("POOTOOLS_SHARE")]),
        .target(name: "PooToolsPDF", dependencies: ["ptools", "SnapKit"], path: "PooToolsSource/PDF", swiftSettings: [.define("POOTOOLS_PDF")]),

        // ==========================================
        // 权限模块 (Permissions)
        // ==========================================
        .target(name: "PTCameraPermission", dependencies: ["PToolsPermissionCore"], path: "PooToolsSource/CameraPermission", swiftSettings: [.define("POOTOOLS_PERMISSION_CAMERA"), .define("POOTOOLS_SPLIT_PERMISSION_CORE")]),
        .target(name: "PTLocationPermission", dependencies: ["PToolsPermissionCore"], path: "PooToolsSource/LocationPermission", swiftSettings: [.define("POOTOOLS_PERMISSION_LOCATION"), .define("POOTOOLS_SPLIT_PERMISSION_CORE")]),
        .target(name: "PTCalendarPermission", dependencies: ["PToolsPermissionCore"], path: "PooToolsSource/CalendarPermission", swiftSettings: [.define("POOTOOLS_PERMISSION_CALENDAR"), .define("POOTOOLS_SPLIT_PERMISSION_CORE")]),
        .target(name: "PTMotionPermission", dependencies: ["PToolsPermissionCore"], path: "PooToolsSource/MotionPermission", swiftSettings: [.define("POOTOOLS_PERMISSION_MOTION"), .define("POOTOOLS_SPLIT_PERMISSION_CORE")]),
        .target(name: "PTTrackingPermission", dependencies: ["PToolsPermissionCore"], path: "PooToolsSource/TrackingPermission", swiftSettings: [.define("POOTOOLS_PERMISSION_TRACKING"), .define("POOTOOLS_SPLIT_PERMISSION_CORE")]),
        .target(name: "PTRemindersPermission", dependencies: ["PToolsPermissionCore"], path: "PooToolsSource/RemindersPermission", swiftSettings: [.define("POOTOOLS_PERMISSION_REMINDERS"), .define("POOTOOLS_SPLIT_PERMISSION_CORE")]),
        .target(name: "PTSpeechPermission", dependencies: ["PToolsPermissionCore"], path: "PooToolsSource/SpeechPremission", swiftSettings: [.define("POOTOOLS_PERMISSION_SPEECH"), .define("POOTOOLS_SPLIT_PERMISSION_CORE")]),
        .target(name: "PTHealthPermission", dependencies: ["PToolsPermissionCore"], path: "PooToolsSource/HealthPermission", swiftSettings: [.define("POOTOOLS_PERMISSION_HEALTH"), .define("POOTOOLS_SPLIT_PERMISSION_CORE")]),
        .target(name: "PTFaceIDPermission", dependencies: ["PToolsPermissionCore"], path: "PooToolsSource/FaceIDPermission", swiftSettings: [.define("POOTOOLS_PERMISSION_FACEIDPERMISSION"), .define("POOTOOLS_SPLIT_PERMISSION_CORE")]),
        .target(name: "PTContactsPermission", dependencies: ["PToolsPermissionCore"], path: "PooToolsSource/ContactsPermission", swiftSettings: [.define("POOTOOLS_PERMISSION_CONTACTS"), .define("POOTOOLS_SPLIT_PERMISSION_CORE")]),
        .target(name: "PTMicPermission", dependencies: ["PToolsPermissionCore"], path: "PooToolsSource/MicPermission", swiftSettings: [.define("POOTOOLS_PERMISSION_MIC"), .define("POOTOOLS_SPLIT_PERMISSION_CORE")]),
        .target(name: "PTMediaPermission", dependencies: ["PToolsPermissionCore"], path: "PooToolsSource/MeidaLibraryPermission", swiftSettings: [.define("POOTOOLS_PERMISSION_MEDIA"), .define("POOTOOLS_SPLIT_PERMISSION_CORE")]),
        .target(name: "PTBluetoothPermission", dependencies: ["PToolsPermissionCore"], path: "PooToolsSource/BluetoothPermission", swiftSettings: [.define("POOTOOLS_PERMISSION_BLUETOOTH"), .define("POOTOOLS_SPLIT_PERMISSION_CORE")]),
        .target(name: "PTSiriPermission", dependencies: ["PToolsPermissionCore"], path: "PooToolsSource/SiriPermission", swiftSettings: [.define("POOTOOLS_PERMISSION_SIRI"), .define("POOTOOLS_SPLIT_PERMISSION_CORE")]),
        .target(name: "PTNotificationPermission", dependencies: ["PToolsPermissionCore"], path: "PooToolsSource/NotificationPermission", swiftSettings: [.define("POOTOOLS_PERMISSION_NOTIFICATION"), .define("POOTOOLS_SPLIT_PERMISSION_CORE")]),

        // ==========================================
        // 核心中上层依赖模块
        // ==========================================
        // English: Keep typed response-path decoding Foundation-only so its XCTest product can run on macOS.
        // Español: Mantiene la decodificación tipada de rutas basada solo en Foundation para ejecutar su producto XCTest en macOS.
        // 中文：将类型化响应路径解码保持为 Foundation-only，让对应 XCTest 产品可以在 macOS 执行。
        .target(
            name: "PToolsNetworkModelCore",
            dependencies: ["PToolsCore", "PToolsModelCore", "PToolsModelLegacySmartCodable", "PToolsModelLegacyKakaJSON"],
            path: "PooToolsSource",
            exclude: ["Resource/PrivacyInfo.xcprivacy", "PToolsDevice/PrivacyInfo.xcprivacy"],
            sources: ["NetWork/PTNetworkModelBridge.swift", "NetWork/PTNetworkResponseSelection.swift", "NetWorkModelCore/PTNetworkResponseSnapshot.swift"]
        ),
        .target(
            name: "PooToolsNetwork",
            // English: Reuse the Foundation-only file executor instead of keeping a second download engine in Network.
            // Español: Reutiliza el ejecutor de archivos basado solo en Foundation en lugar de mantener otro motor en Network.
            // 中文：复用仅依赖 Foundation 的文件执行器，避免 Network 再维护第二套下载引擎。
            dependencies: ["ptools", "PToolsCore", "PToolsTransferCore", "PToolsModelCore", "PToolsModelLegacySmartCodable", "PToolsModelLegacyKakaJSON", "PToolsNetworkModelCore", "PToolsConnectivity", "PooToolsLoading", "Alamofire"],
            path: "PooToolsSource/NetWork",
            sources: [
                "Network+Download.swift", "Network+LegacyCompatibility.swift", "Network+Logging.swift",
                "Network+RequestPipeline.swift", "Network+TypedRequest.swift", "Network.swift",
                "NetworkMetrics.swift", "NetworkSupport.swift", "NetworkTypes.swift",
                "NetworkUploads.swift", "PTNetworkArchitecture.swift"
            ],
            swiftSettings: [.define("POOTOOLS_NETWORK")]
        ),
        .target(name: "PooToolsDataEncrypt", dependencies: ["ptools", "CryptoSwift"], path: "PooToolsSource/AESAndDES", swiftSettings: [.define("POOTOOLS_DATAENCRYPT")]),
        .target(name: "PooToolsSecurity", dependencies: [], path: "PooToolsSource/Security", swiftSettings: [.define("POOTOOLS_SECURITY")]),
        .target(name: "PooToolsSearchBar", dependencies: ["ptools"], path: "PooToolsSource/SearchBar", swiftSettings: [.define("POOTOOLS_SEARCHBAR")]),
        .target(name: "PooToolsSearch", dependencies: ["ptools", "PToolsCore", "PooToolsSearchBar", "PToolsUIFoundation", "SnapKit"], path: "PooToolsSource/Search", swiftSettings: [.define("POOTOOLS_SEARCH")]),
        .target(name: "PooToolsMediaViewer", dependencies: ["ptools", "PToolsUIFoundation", "PooToolsMediaCore", "PooToolsProgressBar", "PooToolsPageControl", "PooToolsLivePhoto", "SnapKit"], path: "PooToolsSource/MediaViewer", swiftSettings: [.define("POOTOOLS_MEDIAVIEWER")]),

        // ==========================================
        // 高级业务模块
        // ==========================================
        .target(name: "PooToolsImagePicker", dependencies: ["ptools", "PTCameraPermission", "SnapKit"], path: "PooToolsSource/ImagePicker", swiftSettings: [.define("POOTOOLS_IMAGEPICKER")]),
        .target(name: "PooToolsPhotoPicker", dependencies: ["ptools", "PToolsCore", "PToolsSymbols", "PToolsUIFoundation", "PooToolsMediaCore", "PooToolsImagePicker", "PTCameraPermission", "PooToolsLoading", "SnapKit"], path: "PooToolsSource", exclude: ["Resource/PrivacyInfo.xcprivacy", "PToolsDevice/PrivacyInfo.xcprivacy"], sources: ["PhotoPicker"], swiftSettings: [.define("POOTOOLS_PHOTOPICKER")]),
        .target(name: "PooToolsHarbethKit", dependencies: ["ptools", "PToolsSymbols", "Harbeth", "PTCameraPermission", "PooToolsMediaViewer", "PooToolsHud", "PooToolsLoading", "SnapKit"], path: "PooToolsSource/C7Collector", sources: ["C7CameraConfig.swift", "C7Collector.swift", "C7CollectorCamera.swift", "C7CollectorVideo.swift", "PTC7VideoExportService.swift", "PTCameraAnimationUtils.swift", "PTCameraFilterConfig.swift", "PTFilterImageCell.swift", "PTHarBethFilter.swift", "PTTakePictureReviewer.swift"], swiftSettings: [.define("POOTOOLS_HARBETHKIT")]),
        // English: Re-export the existing implementation targets without compiling FilterCamera source a second time.
        // Español: Reexporta los targets de implementación existentes sin compilar dos veces el código de FilterCamera.
        // 中文：重新导出已有实现 target，不重复编译 FilterCamera 源码。
        .target(name: "PooToolsFilterCamera", dependencies: ["ptools", "PToolsSymbols", "PooToolsHarbethKit", "PooToolsMediaViewer", "PooToolsImageEditor", "PTCameraPermission", "SnapKit"], path: "PooToolsSource", exclude: ["Resource/PrivacyInfo.xcprivacy", "PToolsDevice/PrivacyInfo.xcprivacy"], sources: ["C7Collector/PTFilterCameraViewController.swift", "FilterCamera/PTFilterCameraCompatibility.swift"], swiftSettings: [.define("POOTOOLS_FILTERCAMERA")]),
        .target(name: "PooToolsImageEditor", dependencies: ["ptools", "PToolsCore", "PToolsSymbols", "PooToolsMediaCore", "Harbeth", "PooToolsHarbethKit", "PooToolsPhotoPicker", "SnapKit"], path: "PooToolsSource/ImageEditor", swiftSettings: [.define("POOTOOLS_IMAGEEDITOR")]),
        .target(name: "PooToolsVideoEditor", dependencies: ["ptools", "PToolsCore", "PToolsSymbols", "PooToolsMediaCore", "Harbeth", "PooToolsHarbethKit", "PooToolsProgressBar", "PooToolsLoading", "SnapKit"], path: "PooToolsSource/VideoEditor", swiftSettings: [.define("POOTOOLS_VIDEOEDITOR")]),
        .target(name: "PooToolsSVG", dependencies: ["ptools", "Kingfisher", "PocketSVG"], path: "PooToolsSource/KingfisherSVG", swiftSettings: [.define("POOTOOLS_SVG")]),
        .target(name: "PooToolsCheckDirtyWord", dependencies: [], path: "PooToolsSource/CheckDirtyWord", resources: [.process("Resource")], swiftSettings: [.define("POOTOOLS_CHECKDIRTYWORD")]),

        // ==========================================
        // 其他基础功能 Target 映射
        // ==========================================
        .target(name: "PooToolsStepper", dependencies: ["ptools", "SnapKit"], path: "PooToolsSource/Stepper", swiftSettings: [.define("POOTOOLS_STEPPER")]),
        .target(name: "PooToolsBankCard", dependencies: ["ptools"], path: "PooToolsSource/BankCard", swiftSettings: [.define("POOTOOLS_BANKCARD")]),
        .target(name: "PooToolsBioID", dependencies: ["ptools", "PTFaceIDPermission", "PooToolsKeyChain"], path: "PooToolsSource/BioID", swiftSettings: [.define("POOTOOLS_BIOID")]),
        .target(name: "PooToolsCalendar", dependencies: ["ptools", "PTCalendarPermission", "PTRemindersPermission"], path: "PooToolsSource/Calendar", swiftSettings: [.define("POOTOOLS_CALENDAR")]),
        .target(name: "PooToolsTelephony", dependencies: ["ptools"], path: "PooToolsSource/CallMessageMail", swiftSettings: [.define("POOTOOLS_TELEPHONY")]),
        .target(name: "PooToolsCheckBox", dependencies: [], path: "PooToolsSource/CheckBox", swiftSettings: [.define("POOTOOLS_CHECKBOX")]),
        .target(name: "PooToolsCodeView", dependencies: ["ptools"], path: "PooToolsSource/CodeView", swiftSettings: [.define("POOTOOLS_CODEVIEW")]),
        .target(name: "PooToolsCountry", dependencies: ["ptools"], path: "PooToolsSource/Country", swiftSettings: [.define("POOTOOLS_COUNTRY")]),
        .target(name: "PooToolsGuide", dependencies: ["ptools", "PooToolsPageControl", "SnapKit"], path: "PooToolsSource/Guide", swiftSettings: [.define("POOTOOLS_GUIDE")]),
        // English: Instructions uses the shared overlay host instead of a third-party coach-mark window.
        // Español: Instructions usa el host de overlay compartido en lugar de una ventana de terceros.
        // 中文：Instructions 使用共享 Overlay 容器，不再创建第三方引导窗口。
        .target(name: "PooToolsInstructions", dependencies: ["PToolsOverlay", "SnapKit"], path: "PooToolsSource/Instructions", swiftSettings: [.define("POOTOOLS_INSTRUCTIONS"), .enableUpcomingFeature("StrictConcurrency")]),
        .target(name: "PooToolsInput", dependencies: ["ptools", "PToolsCore", "PToolsUIFoundation", "PhoneNumberKit", "SnapKit"], path: "PooToolsSource/Input", swiftSettings: [.define("POOTOOLS_INPUT")]),
        .target(name: "PooToolsKeyboard", dependencies: ["ptools", "SnapKit"], path: "PooToolsSource/Keyboard", swiftSettings: [.define("POOTOOLS_CUSTOMERNUMBERKEYWORD")]),
        .target(name: "PooToolsKeyChain", dependencies: ["ptools"], path: "PooToolsSource/KeyChain", swiftSettings: [.define("POOTOOLS_KEYCHAIN")]),
        .target(name: "PooToolsMotion", dependencies: ["ptools", "PTMotionPermission"], path: "PooToolsSource/Motion", swiftSettings: [.define("POOTOOLS_MOTION")]),
        .target(name: "PooToolsPhoneInfo", dependencies: [], path: "PooToolsSource/PhoneInfo", swiftSettings: [.define("POOTOOLS_PHONEINFO")]),
        .target(name: "PooToolsRateView", dependencies: ["ptools", "SnapKit"], path: "PooToolsSource/RateView", swiftSettings: [.define("POOTOOLS_RATE")]),
        .target(name: "PooToolsScrollBanner", dependencies: ["ptools", "PToolsUIFoundation", "PooToolsPageControl", "SnapKit"], path: "PooToolsSource/ScrollBanner", swiftSettings: [.define("POOTOOLS_SCROLLBANNER")]),
        .target(name: "PooToolsSegmented", dependencies: ["ptools", "SnapKit"], path: "PooToolsSource/Segmented", swiftSettings: [.define("POOTOOLS_SEGMENT")]),
        .target(name: "PooToolsHandSign", dependencies: ["ptools", "SnapKit"], path: "PooToolsSource/SignView", swiftSettings: [.define("POOTOOLS_HANDSIGN")]),
        .target(name: "PooToolsSlider", dependencies: ["SnapKit"], path: "PooToolsSource/Slider", swiftSettings: [.define("POOTOOLS_SLIDER")]),
        .target(name: "PooToolsCheckUpdate", dependencies: ["ptools", "PooToolsNetwork", "PooToolsHud", "PooToolsLoading", .product(name: "SwiftJWT", package: "Swift-JWT")], path: "PooToolsSource/CheckUpdate", swiftSettings: [.define("POOTOOLS_CHECKUPDATE")]),
        .target(name: "PooToolsLayout", dependencies: ["ptools"], path: "PooToolsSource/Layout", swiftSettings: [.define("POOTOOLS_LAYOUT")]),
        .target(name: "PooToolsLocation", dependencies: ["ptools", "PToolsStorage", "PToolsStorageCore", "PTLocationPermission"], path: "PooToolsSource/Location", swiftSettings: [.define("POOTOOLS_LOCATION")]),
        .target(name: "PooToolsSmartScreenshot", dependencies: ["ptools"], path: "PooToolsSource/ScreenShot", swiftSettings: [.define("POOTOOLS_SMARTSCREENSHOT")]),
        // English: PagingControl is now entirely native and depends only on the PTools Core contract.
        // Español: PagingControl ahora es completamente nativo y depende solo del contrato Core de PTools.
        // 中文：PagingControl 现在完全使用原生实现，只依赖 PTools Core 契约。
        .target(name: "PooToolsPagingControl", dependencies: ["ptools", "SnapKit"], path: "PooToolsSource/SegmentControl", swiftSettings: [.define("POOTOOLS_PAGINGCONTROL")]),
        .target(name: "PooToolsScanQRCode", dependencies: ["ptools", "PToolsCore", "PooToolsImagePicker", "PooToolsPhotoPicker", "PTCameraPermission", "SnapKit"], path: "PooToolsSource/QRCodeScan", swiftSettings: [.define("POOTOOLS_SCANQRCODE")]),
        .target(name: "PooToolsStepCount", dependencies: ["ptools", "PTHealthPermission"], path: "PooToolsSource/HealthKit", swiftSettings: [.define("POOTOOLS_STEPCOUNT")]),
        .target(name: "PooToolsContact", dependencies: ["ptools", "PTContactsPermission"], path: "PooToolsSource/Contact", swiftSettings: [.define("POOTOOLS_CONTACT")]),
        .target(name: "PooToolsVision", dependencies: ["ptools"], path: "PooToolsSource/Vision", swiftSettings: [.define("POOTOOLS_VISION")]),
        .target(name: "PooToolsRouter", dependencies: ["ptools", "PToolsRouteCore", "PToolsDeepLink"], path: "PooToolsSource/Router", swiftSettings: [.define("POOTOOLS_ROUTER")]),
        .target(name: "PooToolsPing", dependencies: ["ptools", "SnapKit"], path: "PooToolsSource/Ping", swiftSettings: [.define("POOTOOLS_PING")]),
        .target(name: "PooToolsSpeedPanel", dependencies: ["ptools"], path: "PooToolsSource/SpeedPanel", swiftSettings: [.define("POOTOOLS_SPEEDPANEL")]),
        .target(name: "PooToolsNetworkSpeedTest", dependencies: ["ptools"], path: "PooToolsSource/NetworkSpeedTest", swiftSettings: [.define("POOTOOLS_NETWORKSPEEDTEST")]),
        .target(name: "PooToolsOSSKitSpeech", dependencies: ["ptools", "PTSpeechPermission"], path: "PooToolsSource/OSSKit", swiftSettings: [.define("POOTOOLS_OSSKITSPEECH")]),
        .target(name: "PooToolsiOS17Tips", dependencies: ["ptools", "SnapKit"], path: "PooToolsSource/iOS17Tips", swiftSettings: [.define("POOTOOLS_iOS17TIPS")]),
        .target(name: "PooToolsWhatsNewsKit", dependencies: ["ptools", "PToolsUIFoundation", "SnapKit"], path: "PooToolsSource/WhatsNewsKit", swiftSettings: [.define("POOTOOLS_WHATSNEWSKIT")]),
        .target(name: "PooToolsHeartRate", dependencies: ["ptools", .product(name: "Lottie", package: "lottie-ios"), "PTCameraPermission", "SnapKit"], path: "PooToolsSource/HeartRate", swiftSettings: [.define("POOTOOLS_HEARTRATE")]),
        .target(name: "PooToolsChinesePinyin", dependencies: ["ptools"], path: "PooToolsSource/Pinyin", swiftSettings: [.define("POOTOOLS_CHINESEPINYIN")]),
        .target(name: "PooToolsCircle", dependencies: ["ptools"], path: "PooToolsSource/Circle", swiftSettings: [.define("POOTOOLS_CIRCLE")]),
        .target(name: "PooToolsMessageKit", dependencies: ["ptools", "PToolsSymbols", "PooToolsCustomerLabel", "PooToolsProgressBar", "PooToolsNetwork", "SnapKit"], path: "PooToolsSource/MessageKit", swiftSettings: [.define("POOTOOLS_MESSAGEKIT")]),
        .target(name: "PooToolsSocketKit", dependencies: ["ptools", "PooToolsNetwork", "PToolsLogging"], path: "PooToolsSource/SocketKit", swiftSettings: [.define("POOTOOLS_SOCKETKIT")]),
        .target(name: "PooToolsTipsView", dependencies: ["ptools", "PToolsOverlay"], path: "PooToolsSource/TipsView", swiftSettings: [.define("POOTOOLS_TIPSVIEW")]),
        .target(name: "PooToolsPicker", dependencies: ["ptools", "PToolsCore", "SnapKit"], path: "PooToolsSource/Picker", swiftSettings: [.define("POOTOOLS_PICKER")]),

        // ==========================================
        // 调试工具模块 (DEBUG)
        // ==========================================
        .target(
            name: "PooToolsDEBUG",
            dependencies: ["PToolsDebugInspectorLegacyUI", "PToolsDebugConsoleUI", "PToolsDebugMetricsUI", "PToolsDebugNetworkCore", "PToolsDebugCore", "PToolsDebugMetricsCore", "PToolsDebugInventoryCore", "PToolsDebugStorageCore", "ptools", "PooToolsNetwork", "PooToolsShare", "PooToolsSearchBar", "PooToolsPDF", "PToolsSymbols", "PToolsOverlay", "PToolsConnectivity", "PToolsStorage", "PToolsRouteCore", "PToolsDeepLink", "PToolsNotifications", "PToolsBackgroundTasks", "SnapKit"],
            path: "PooToolsSource",
            exclude: ["DebugNetwork/PTNetworkCaptureModels.swift", "DebugNetwork/PTNetworkCaptureStore.swift", "DebugNetwork/PTNetworkRedactor.swift", "Debug/PTDebugInventory.swift", "Resource/PrivacyInfo.xcprivacy", "PToolsDevice/PrivacyInfo.xcprivacy"],
            sources: [
                "Debug", "LocalConsole", "DevMask", "TouchInspector", "DEBUGLocation",
                "DebugLibs", "DebugCrash", "DebugFile", "DebugColor",
                "DebugRuler", "DebugPerformance", "DebugCategory", "DebugUserDefault", "DebugNetwork"
            ],
            swiftSettings: [.define("POOTOOLS_DEBUG")]
        ),
        // Runtime-neutral ownership and bounded metrics: independently buildable.
        // Console event delivery is a standalone Foundation-only target.
        // The original DebugCore continues to re-export its 5.x event API.
        .target(
            name: "PToolsDebugConsoleCore",
            path: "PooToolsSource/PToolsDebugCore",
            sources: ["PTDebugEvents.swift"],
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        // Only scene-bound UIWindow presentation. Debug management remains in
        // PooToolsDEBUG to avoid reverse dependencies/cycles.
        .target(
            name: "PToolsDebugConsoleUI",
            dependencies: ["PToolsOverlay", "SnapKit"],
            path: "PooToolsSource/PToolsDebugConsoleUI",
            swiftSettings: [.define("POOTOOLS_DEBUG")]
        ),
        .target(
            name: "PToolsDebugCore",
            dependencies: ["PToolsDebugConsoleCore"],
            path: "PooToolsSource/PToolsDebugCore",
            exclude: ["PTDebugEvents.swift"],
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "PToolsDebugMetricsCore",
            path: "PooToolsSource/PToolsDebugMetricsCore",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        // Lightweight UIKit grid renderer; no timer, recorder or sampler.
        .target(
            name: "PToolsDebugMetricsUI",
            path: "PooToolsSource/PToolsDebugMetricsUI",
            swiftSettings: [.define("POOTOOLS_DEBUG")]
        ),
        // UIKit-free Inspector snapshot identity reused by Studio and tests.
        .target(
            name: "PToolsDebugInspectorCore",
            dependencies: ["PToolsStudioProtocolCore"],
            path: "PooToolsSource/PToolsDebugInspectorCore",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        // The iOS highlight overlay is a presentation-only Inspector leaf.
        .target(
            name: "PToolsDebugInspectorUI",
            path: "PooToolsSource/PToolsDebugInspectorUI",
            swiftSettings: [.define("POOTOOLS_DEBUG")]
        ),
        // The local, on-device Inspector owns all 300+ UIKit presentation
        // sources. PooToolsDEBUG remains an import-compatibility facade.
        .target(
            name: "PToolsDebugInspectorLegacyUI",
            dependencies: ["ptools", "PToolsCore", "PToolsUIFoundation", "PToolsSymbols", "PToolsOverlay", "SnapKit"],
            path: "PooToolsSource/Inspector",
            swiftSettings: [.define("POOTOOLS_DEBUG")]
        ),
        // File/defaults Debug inventory is pure Foundation and has no UIKit dependency.
        // PR23: immutable capture contract + actor storage + redaction without UIKit.
        // Legacy presentation remains in PooToolsDEBUG.
        .target(
            name: "PToolsDebugNetworkCore",
            path: "PooToolsSource",
            exclude: ["Resource/PrivacyInfo.xcprivacy", "PToolsDevice/PrivacyInfo.xcprivacy"],
            sources: [
                "DebugNetwork/PTNetworkCaptureModels.swift",
                "DebugNetwork/PTNetworkCaptureStore.swift",
                "DebugNetwork/PTNetworkRedactor.swift"
            ],
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "PToolsDebugStorageCore",
            dependencies: ["PToolsDebugInventoryCore"],
            path: "PooToolsSource/Debug",
            sources: ["PTDebugInventory.swift"],
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "PToolsDebugInventoryCore",
            path: "PooToolsSource/PToolsDebugInventoryCore",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        // Standalone target avoids compiling DebugNetwork/StudioBridge sources twice.
        // Shared Foundation-only wire contract. The Mac host never imports UIKit or PooToolsDEBUG.
        .target(
            name: "PToolsStudioProtocolCore",
            path: "PooToolsSource/PToolsStudioProtocolCore",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "PToolsDebugStudioBridge",
            dependencies: ["PooToolsDEBUG", "PToolsDebugStorageCore", "PToolsStudioProtocolCore", "PToolsDebugInspectorCore", "PToolsDebugInspectorUI", "PToolsDebugNetworkCore"],
            path: "PooToolsSource/DebugStudioBridge",
            swiftSettings: [.define("POOTOOLS_DEBUG_STUDIO_BRIDGE")]
        ),
        .target(
            name: "PooToolsDEBUGTrackingEyes",
            dependencies: ["ptools", "PooToolsDEBUG", "PTCameraPermission"],
            path: "PooToolsSource/WhereIsMyEye",
            swiftSettings: [.define("POOTOOLS_DEBUGTRACKINGEYES")]
        ),
        .target(
            name: "PooToolsLaunchTimeProfiler",
            dependencies: ["ptools", "SnapKit"],
            path: "PooToolsSource/LaunchTimeProfiler",
            swiftSettings: [.define("POOTOOLS_LAUNCHTIMEPROFILER")]
        ),

        // English: Keep iOS-only quality targets for Core, UI, Network, list, navigation, media, and permission regression checks.
        // Español: Mantiene objetivos de calidad exclusivos de iOS para las regresiones de Core, UI, Network, listas, navegación, medios y permisos.
        // 中文：保留仅面向 iOS 的质量测试目标，覆盖 Core、UI、Network、列表、导航、媒体和权限回归。
        .testTarget(name: "PToolsBluetoothTests", dependencies: ["PToolsBluetooth"], path: "Tests/PToolsBluetoothTests"),
        .testTarget(name: "PooToolsMotionTests", dependencies: ["PooToolsMotion"], path: "Tests/PooToolsMotionTests"),
        .testTarget(name: "PToolsStudioProtocolCoreTests", dependencies: ["PToolsStudioProtocolCore"], path: "Tests/PToolsStudioProtocolCoreTests"),
        .testTarget(
            name: "PToolsCoreTests",
            dependencies: ["PToolsCore", "PToolsVariantCore"],
            path: "Tests/PooToolsCoreTests"
        ),
        .testTarget(
            name: "PToolsAcknowledgementsCoreTests",
            dependencies: ["PToolsAcknowledgementsCore"],
            path: "Tests/PToolsAcknowledgementsCoreTests",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        // English: Keep model conversion tests independent from UIKit and legacy model frameworks.
        // Español: Mantiene las pruebas de conversión independientes de UIKit y de los frameworks heredados.
        // 中文：模型转换测试独立于 UIKit 和旧版模型框架。
        .testTarget(
            name: "PToolsModelTests",
            dependencies: [
                "PToolsModelCore",
                "PToolsModel",
                "PToolsModelMacroPlugin",
                .product(name: "SwiftSyntaxMacrosTestSupport", package: "swift-syntax")
            ],
            path: "Tests/PToolsModelTests",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        // English: Keep device catalog and resolver tests independent from UIKit-heavy targets.
        // Español: Mantiene las pruebas del catálogo y resolvedor independientes de los objetivos UIKit.
        // 中文：让设备目录和解析器测试独立于 UIKit 重型目标。
        .testTarget(
            name: "PToolsDeviceTests",
            dependencies: ["PToolsDevice"],
            path: "Tests/PToolsDeviceTests"
        ),
        // English: Keep calendar, timezone, locale, parsing, and timestamp regressions isolated from UIKit targets.
        // Español: Mantiene aisladas las regresiones de calendario, zona horaria, región, análisis y timestamps de los objetivos UIKit.
        // 中文：将日历、时区、区域、解析和时间戳回归与 UIKit 目标隔离。
        .testTarget(
            name: "PToolsDateTests",
            dependencies: ["PToolsDate"],
            path: "Tests/PToolsDateTests"
        ),
        .testTarget(
            name: "PToolsUIFoundationTests",
            // English: Reuse the existing iOS UI test target for paging query regressions.
            // Español: Reutiliza el objetivo de pruebas UI iOS existente para las regresiones de consultas de paginación.
            // 中文：复用现有 iOS UI 测试目标覆盖分页查询回归。
            dependencies: ["ptools", "PooToolsPagingControl"],
            path: "Tests/PToolsUIFoundationTests"
        ),
        // English: Keep rich-text value, range, matcher, and bridge regressions isolated from feature targets.
        // Español: Mantiene aisladas las regresiones de valores, rangos, coincidencias y puentes de texto enriquecido.
        // 中文：将富文本值、Range、匹配器和桥接回归测试与功能目标隔离。
        .testTarget(
            name: "PToolsRichTextTests",
            dependencies: ["PToolsUIFoundation"],
            path: "Tests/PToolsRichTextTests"
        ),
        .testTarget(
            name: "PToolsNetworkTests",
            dependencies: ["PToolsNetworkModelCore", "PToolsModelCore"],
            path: "Tests/PToolsNetworkTests",
            sources: ["PTNetworkModelPathTests.swift"]
        ),
        // English: Keep transport and cancellation tests in an iOS-only product instead of blocking Foundation XCTest.
        // Español: Mantiene las pruebas de transporte y cancelación en un producto exclusivo de iOS sin bloquear XCTest de Foundation.
        // 中文：将传输和取消测试放入仅 iOS 的产品，避免阻断 Foundation XCTest。
        .testTarget(
            name: "PToolsNetworkRuntimeTests",
            dependencies: ["PooToolsNetwork", "PToolsModelCore", "PToolsCore", "Alamofire"],
            path: "Tests/PToolsNetworkTests",
            sources: ["PTNetworkQualityTests.swift"]
        ),
        .testTarget(
            name: "PToolsMessageKitTests",
            dependencies: ["PooToolsMessageKit"],
            path: "Tests/PToolsMessageKitTests"
        ),
        .testTarget(
            name: "PToolsListTests",
            dependencies: ["ptools"],
            path: "Tests/PToolsListTests"
        ),
        // English: Verify generated font metadata, runtime discovery, and FontName forwarding on iOS hosts.
        // Español: Verifica los metadatos de fuentes generados, el descubrimiento en runtime y el reenvío FontName en hosts iOS.
        // 中文：在 iOS 宿主中验证生成字体元数据、Runtime 发现和 FontName 转发。
        .testTarget(
            name: "PToolsFontTests",
            dependencies: ["PToolsFontCatalogCore"],
            path: "Tests/PToolsFontTests",
            sources: ["PTFontCatalogTests.swift", "PTFontCompatibilityTests.swift", "PTFontGeneratedConsistencyTests.swift"]
        ),
        // English: Keep UIKit runtime font discovery in an iOS-only XCTest product.
        // Español: Mantiene el descubrimiento de fuentes en runtime UIKit dentro de un producto XCTest exclusivo de iOS.
        // 中文：将 UIKit Runtime 字体发现放入仅 iOS 的 XCTest 产品。
        .testTarget(
            name: "PToolsFontRuntimeTests",
            dependencies: ["ptools", "PToolsFontCatalogCore"],
            path: "Tests/PToolsFontTests",
            sources: ["PTFontRuntimeTests.swift"]
        ),
        .testTarget(
            name: "PToolsNavigationTests",
            dependencies: ["ptools", "PooToolsSplitView"],
            path: "Tests/PToolsNavigationTests"
        ),
        .testTarget(
            name: "PToolsMediaTests",
            dependencies: ["ptools", "PooToolsMediaViewer", "PooToolsImageEditor"],
            path: "Tests/PToolsMediaTests"
        ),
        // English: Keep PhotoPicker selection-policy tests next to the iOS PhotoKit target.
        // Español: Mantiene las pruebas de la política de selección junto al target iOS de PhotoKit.
        // 中文：将 PhotoPicker 选择策略测试放在 iOS PhotoKit target 旁，避免把 UIKit 依赖带入 Core 测试。
        .testTarget(
            name: "PToolsPhotoPickerTests",
            dependencies: ["PooToolsPhotoPicker", "ptools"],
            path: "Tests/PToolsPhotoPickerTests"
        ),
        .testTarget(
            name: "PToolsPermissionTests",
            dependencies: ["ptools", "PToolsPermissionCore"],
            path: "Tests/PToolsPermissionTests"
        ),
        .testTarget(
            name: "PToolsLoggingTests",
            dependencies: ["PToolsLogging"],
            path: "Tests/PToolsLoggingTests"
        ),
        .testTarget(
            name: "PToolsSymbolsTests",
            dependencies: ["PToolsSymbols"],
            path: "Tests/PToolsSymbolsTests"
        ),
        // English: Keep banner queue and overflow behavior covered by small deterministic tests.
        // Español: Mantiene cubiertos con pruebas deterministas la cola y el desbordamiento de banners.
        // 中文：用小型确定性测试覆盖 Banner 队列和溢出行为。
        .testTarget(
            name: "PToolsBannerTests",
            dependencies: ["PooToolsBanner"],
            path: "Tests/PToolsBannerTests"
        ),
        // English: Keep PTBannerView's PTCollectionView adapter and interaction contract covered by deterministic tests.
        // Español: Mantiene cubiertos con pruebas deterministas el adaptador PTCollectionView y el contrato de interacción de PTBannerView.
        // 中文：用确定性测试覆盖 PTBannerView 的 PTCollectionView 适配器和交互契约。
        .testTarget(
            name: "PToolsScrollBannerTests",
            dependencies: ["PooToolsScrollBanner"],
            path: "Tests/PToolsScrollBannerTests"
        ),
        // English: Keep native WebSocket contract tests independent from live network services.
        // Español: Mantén las pruebas del contrato WebSocket nativo independientes de servicios de red reales.
        // 中文：原生 WebSocket 契约测试不依赖真实网络服务。
        .testTarget(
            name: "PToolsSocketKitTests",
            dependencies: ["PooToolsSocketKit"],
            path: "Tests/PToolsSocketKitTests"
        ),
        // English: Keep DebugNetwork contract tests beside the observer target without adding a second capture implementation.
        // Español: Mantiene las pruebas del contrato DebugNetwork junto al objetivo observador sin añadir otra implementación de captura.
        // 中文：让 DebugNetwork 合约测试紧邻观测 target，避免新增第二套抓包实现。
        .testTarget(
            name: "PToolsDebugTests",
            dependencies: ["PooToolsDEBUG", "PooToolsDEBUGTrackingEyes", "PToolsDebugConsoleUI", "PToolsDebugMetricsUI"],
            path: "Tests/PToolsDebugTests",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        .testTarget(
            name: "PToolsDebugConsoleCoreTests",
            dependencies: ["PToolsDebugConsoleCore"],
            path: "Tests/PToolsDebugConsoleCoreTests",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .testTarget(
            name: "PToolsDebugCoreTests",
            dependencies: ["PToolsDebugCore", "PToolsDebugMetricsCore"],
            path: "Tests/PToolsDebugCoreTests",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .testTarget(
            name: "PToolsDebugNetworkCoreTests",
            dependencies: ["PToolsDebugNetworkCore"],
            path: "Tests/PToolsDebugNetworkCoreTests",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .testTarget(
            name: "PToolsDebugInspectorCoreTests",
            dependencies: ["PToolsDebugInspectorCore", "PToolsStudioProtocolCore"],
            path: "Tests/PToolsDebugInspectorCoreTests",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .testTarget(
            name: "PToolsDebugStorageCoreTests",
            dependencies: ["PToolsDebugStorageCore"],
            path: "Tests/PToolsDebugStorageCoreTests",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .testTarget(
            name: "PToolsDebugInventoryCoreTests",
            dependencies: ["PToolsDebugInventoryCore"],
            path: "Tests/PToolsDebugInventoryCoreTests",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .testTarget(
            name: "PToolsDebugStudioBridgeTests",
            dependencies: ["PToolsDebugStudioBridge", "PooToolsDEBUG"],
            path: "Tests/PToolsDebugStudioBridgeTests",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        // English: Keep HTTP framing tests independent from UIKit and live network services.
        // Español: Mantén las pruebas de framing HTTP independientes de UIKit y de servicios de red reales.
        // 中文：HTTP framing 测试独立于 UIKit 和真实网络服务。
        .testTarget(
            name: "PToolsHTTPServerTests",
            dependencies: ["PToolsHTTPServer"],
            path: "Tests/PToolsHTTPServerTests",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        // English: Cover platform contracts without requiring live OS services.
        // Español: Cubre los contratos de plataforma sin requerir servicios reales del sistema.
        // 中文：在不依赖真实系统服务的情况下覆盖平台契约。
        .testTarget(
            name: "PToolsPlatformTests",
            dependencies: [
                "PToolsConnectivity", "PToolsStorageCore", "PToolsStorage",
                "PToolsRouteCore", "PToolsDeepLink", "PToolsNotifications", "PToolsBackgroundTasks"
            ],
            path: "Tests/PToolsPlatformTests",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        // English: Keep deterministic simulation checks independent from UIKit and live system services.
        // Español: Mantiene las comprobaciones de simulación deterministas independientes de UIKit y servicios reales.
        // 中文：确定性模拟检查独立于 UIKit 和真实系统服务。
        .testTarget(
            name: "PToolsAdvancedTests",
            dependencies: ["PToolsSimulationCore", "PToolsSimulation", "PToolsConnectivity", "PToolsBluetooth", "PToolsCore", "PToolsDevice"],
            path: "Tests/PToolsAdvancedTests",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        // English: Keep P2 value-contract checks independent from UIKit and live system services.
        // Español: Mantiene las comprobaciones de valores P2 independientes de UIKit y de servicios reales.
        // 中文：让 P2 值类型契约测试独立于 UIKit 和真实系统服务。
        .testTarget(
            name: "PToolsP2Tests",
            dependencies: ["ptools", "PToolsConfiguration", "PToolsAudio", "PToolsCore", "PToolsFeedback", "PToolsForm", "PToolsDocuments", "PToolsAppIntents", "PToolsWidgetCore", "PToolsActivities", "PToolsRouteCore"],
            path: "Tests/PToolsP2Tests",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        // English: Cover the optional application-infrastructure contracts without requiring live external services.
        // Español: Cubre los contratos opcionales de infraestructura sin requerir servicios externos reales.
        // 中文：覆盖可选应用基础设施契约，不依赖真实外部服务。
        .testTarget(
            name: "PToolsApplicationInfrastructureTests",
            dependencies: [
                "PToolsDatabase", "PToolsRealtimeCore", "PToolsAuthCore", "PToolsAuth",
                "PToolsTransferCore", "PToolsTransfer", "PToolsSyncCore", "PToolsSync",
                "PToolsStoreKit", "PToolsObservabilityCore", "PToolsObservability",
                "PToolsWebCore", "PToolsWebBridge", "PToolsMapCore", "PToolsMap",
                "PToolsAppIntegrity", "PToolsConfiguration"
            ],
            path: "Tests/PToolsApplicationInfrastructureTests",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        // English: Keep CodeView refresh, image replacement, accessibility, and lifecycle checks in an iOS-only target.
        // Español: Mantiene las comprobaciones de actualización, imagen, accesibilidad y ciclo de vida de CodeView en un objetivo exclusivo de iOS.
        // 中文：将 CodeView 的刷新、图片替换、无障碍和生命周期检查放入仅面向 iOS 的测试 target。
        .testTarget(
            name: "PToolsCodeViewTests",
            dependencies: ["PooToolsCodeView"],
            path: "Tests/PToolsCodeViewTests",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        )
    ],
    swiftLanguageModes: [.v6]
)
