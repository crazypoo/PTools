version_path = File.join(__dir__, 'VERSION')
version = File.read(version_path).strip
raise "PooTools VERSION must be semantic" unless version.match?(/\A\d+\.\d+\.\d+\z/)

Pod::Spec.new do |s|
    s.name        = 'PooTools'
    s.version     = version
    s.author           = { 'crazypoo' => '273277355@qq.com' }
    s.homepage    = 'http://crazypoo.github.io/PTools/'
    s.summary     = '多年来积累的轮子'
    s.source           = { :git => 'https://github.com/crazypoo/PTools.git', :tag => s.version.to_s }
    s.license          = { :type => 'MIT', :file => 'LICENSE' }
    s.platform = :ios, '17.0'
#    s.requires_arc = true
#    s.static_framework = true
    s.ios.deployment_target = '17.0'
    s.swift_versions = ['6.0']
    s.xcconfig = {"ENABLE_BITCODE" => "NO"}
    s.pod_target_xcconfig = {
      'IPHONEOS_DEPLOYMENT_TARGET' => '17.0',
      'SWIFT_VERSION' => '6.0',
      'OTHER_SWIFT_FLAGS[config=Debug]' => '-D DEBUG'
    }
    s.header_mappings_dir = 'PooToolsSource'
    
    s.default_subspec = "Core"

    # English: Foundation layers are published as opt-in subspecs for dependency-light integrations.
    # Español: Las capas Foundation se publican como subspecs opcionales para integraciones con pocas dependencias.
    # 中文：Foundation 分层以可选 subspec 形式发布，供轻依赖集成使用。
    s.subspec 'PToolsCore' do |subspec|
        subspec.source_files = 'PooToolsSource/PToolsCore/*.{h,m,swift}'
        subspec.frameworks = 'Foundation'
    end

    # English: Publish the pure variant engine as an opt-in Foundation-only subspec.
    # Español: Publica el motor puro de variantes como un subspec opt-in basado solo en Foundation.
    # 中文：将纯规格引擎作为仅依赖 Foundation 的可选 subspec 发布。
    s.subspec 'VariantCore' do |subspec|
        subspec.source_files = 'PooToolsSource/PToolsVariantCore/**/*.swift'
        subspec.frameworks = 'Foundation'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS" => "POOTOOLS_VARIANT_CORE POOTOOLS_COCOAPODS"
        }
    end

    # English: Publish the UIKit-native Auto Layout DSL without SnapKit or the PTools umbrella.
    # Español: Publica el DSL nativo de Auto Layout para UIKit sin SnapKit ni el umbrella de PTools.
    # 中文：公开不依赖 SnapKit 和 PTools umbrella 的 UIKit 原生 Auto Layout DSL。
    s.subspec 'ConstraintLayout' do |subspec|
        subspec.source_files = 'PooToolsSource/PToolsConstraintLayout/**/*.swift'
        subspec.frameworks = 'UIKit', 'Foundation'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS" => "POOTOOLS_CONSTRAINT_LAYOUT POOTOOLS_COCOAPODS"
        }
    end

    # English: Publish the offline acknowledgements data contract without UIKit or the generator.
    # Español: Publica el contrato offline de acknowledgements sin UIKit ni el generador.
    # 中文：公开不依赖 UIKit 和生成器的离线致谢数据契约。
    s.subspec 'AcknowledgementsCore' do |subspec|
        subspec.source_files = 'PooToolsSource/PToolsAcknowledgementsCore/*.{h,m,swift}'
        subspec.frameworks = 'Foundation'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS" => "POOTOOLS_ACKNOWLEDGEMENTS_CORE POOTOOLS_COCOAPODS"
        }
    end

    # English: Keep the UIKit acknowledgements screens optional and dependent on the Core contract.
    # Español: Mantiene opcionales las pantallas UIKit y dependientes del contrato Core.
    # 中文：将 UIKit 致谢页面保持为可选层，并依赖 Core 契约。
    s.subspec 'Acknowledgements' do |subspec|
        subspec.dependency 'PooTools/AcknowledgementsCore'
        # English: Reuse PTBaseViewController for the UIKit screen when the PTools UI layer is selected.
        # Español: Reutiliza PTBaseViewController para la pantalla UIKit cuando se selecciona la capa UI de PTools.
        # 中文：选择 PTools UI 层时复用 PTBaseViewController。
        subspec.dependency 'PooTools/Core'
        # English: Reuse the canonical PTSearchViewController instead of creating a second search pipeline.
        # Español: Reutiliza PTSearchViewController como canal de búsqueda único en lugar de crear otro pipeline.
        # 中文：复用唯一的 PTSearchViewController 搜索管线，避免重复实现搜索逻辑。
        subspec.dependency 'PooTools/Search'
        subspec.source_files = 'PooToolsSource/PToolsAcknowledgements/**/*.{h,m,swift}'
        subspec.frameworks = 'UIKit', 'Foundation'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS" => "POOTOOLS_ACKNOWLEDGEMENTS POOTOOLS_COCOAPODS"
        }
    end

    # English: Publish the Foundation-only PTModel core without SmartCodable or KakaJSON.
    # Español: Publica el núcleo PTModel basado solo en Foundation sin SmartCodable ni KakaJSON.
    # 中文：公开仅依赖 Foundation 的 PTModel 核心，不引入 SmartCodable 或 KakaJSON。
    s.subspec 'ModelCore' do |subspec|
        subspec.source_files = 'PooToolsSource/PToolsModelCore/**/*.{h,m,swift}'
        subspec.frameworks = 'Foundation'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS" => "POOTOOLS_MODEL_CORE POOTOOLS_COCOAPODS"
        }
    end

    # English: Keep the high-level PTModel product as a thin compatibility layer over ModelCore.
    # Español: Mantiene el producto PTModel como una capa de compatibilidad delgada sobre ModelCore.
    # 中文：将高级 PTModel 产品保持为 ModelCore 之上的轻量兼容层。
    s.subspec 'Model' do |subspec|
        subspec.dependency 'PooTools/ModelCore'
        subspec.source_files = 'PooToolsSource/PToolsModel/**/*.{h,m,swift}'
        subspec.frameworks = 'Foundation'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS" => "POOTOOLS_MODEL POOTOOLS_COCOAPODS"
        }
    end

    # English: Keep UIKit model codecs optional and outside the Foundation-only model core.
    # Español: Mantiene opcionales los codecs de modelos UIKit y fuera del núcleo basado solo en Foundation.
    # 中文：将 UIKit 模型 codec 作为可选层，保持在仅 Foundation 的模型核心之外。
    s.subspec 'PToolsModelUIKit' do |subspec|
        subspec.dependency 'PooTools/ModelCore'
        subspec.source_files = 'PooToolsSource/PToolsModelUIKit/*.{h,m,swift}'
        subspec.frameworks = 'UIKit', 'Foundation'
    end

    # English: Keep Combine and Observation bridges optional so Core clients do not import UI observation frameworks.
    # Español: Mantiene opcionales los puentes Combine y Observation para que Core no importe frameworks de observación UI.
    # 中文：将 Combine 与 Observation 桥接作为可选层，避免 Core 客户端引入 UI 观察框架。
    s.subspec 'PToolsModelCombine' do |subspec|
        subspec.source_files = 'PooToolsSource/PToolsModelCombine/*.{h,m,swift}'
        subspec.frameworks = 'Foundation', 'Combine'
    end

    # English: Legacy model codecs are explicit opt-in adapters and never part of the new Model default path.
    # Español: Los codecs heredados son adaptadores opt-in explícitos y nunca forman parte de la ruta Model nueva.
    # 中文：旧模型 codec 只能显式 opt-in，不进入新的 Model 默认路径。
    s.subspec 'ModelLegacySmartCodable' do |subspec|
        subspec.dependency 'SmartCodable'
        subspec.source_files = 'PooToolsSource/PToolsModelLegacySmartCodable/*.{h,m,swift}'
        subspec.frameworks = 'Foundation'
    end

    s.subspec 'ModelLegacyKakaJSON' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'KakaJSON'
        subspec.source_files = 'PooToolsSource/PToolsModelLegacyKakaJSON/*.{h,m,swift}'
        subspec.frameworks = 'Foundation'
    end

    # English: Publish the Foundation-only date context without a third-party date dependency.
    # Español: Publica el contexto de fechas basado solo en Foundation sin una dependencia de terceros.
    # 中文：公开仅依赖 Foundation 的日期语境，移除第三方日期依赖。
    s.subspec 'Date' do |subspec|
        subspec.source_files = 'PooToolsSource/PToolsDate/*.{h,m,swift}'
        subspec.frameworks = 'Foundation'
    end

    # English: Publish the logging contract without importing UIKit or legacy logging dependencies.
    # Español: Publica el contrato de logging sin importar UIKit ni las dependencias de logging heredadas.
    # 中文：发布不引入 UIKit 和旧日志依赖的日志契约。
    s.subspec 'Logging' do |subspec|
        subspec.source_files = 'PooToolsSource/PToolsLogging/**/*.swift'
        subspec.frameworks = 'Foundation', 'OSLog'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS" => "POOTOOLS_LOGGING POOTOOLS_COCOAPODS"
        }
    end

    s.subspec 'PToolsUIFoundation' do |subspec|
        subspec.dependency 'PooTools/PToolsCore'
        subspec.dependency 'SnapKit'
        subspec.source_files = 'PooToolsSource/PToolsUIFoundation/**/*.{h,m,swift}'
        subspec.frameworks = 'UIKit','Foundation'
    end

    # English: Publish the reusable scene-aware overlay infrastructure below feature modules.
    # Español: Publica la infraestructura de overlays consciente de escenas por debajo de los módulos de funciones.
    # 中文：将多 Scene 浮层基础设施作为功能模块之下的独立 subspec 发布。
    s.subspec 'Overlay' do |subspec|
        subspec.dependency 'PooTools/PToolsCore'
        subspec.dependency 'PooTools/PToolsUIFoundation'
        subspec.dependency 'PooTools/Logging'
        subspec.source_files = 'PooToolsSource/Overlay/**/*.{h,m,swift}'
        subspec.frameworks = 'UIKit', 'Foundation'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS" => "POOTOOLS_OVERLAY POOTOOLS_COCOAPODS"
        }
    end

    # English: Publish native UIKit banners without bringing a legacy notification dependency into Core.
    # Español: Publica banners UIKit nativos sin introducir una dependencia de notificaciones heredada en Core.
    # 中文：发布原生 UIKit Banner，避免旧通知依赖进入 Core。
    s.subspec 'Banner' do |subspec|
        subspec.dependency 'PooTools/Overlay'
        subspec.dependency 'PooTools/Symbols'
        subspec.dependency 'PooTools/Logging'
        subspec.dependency 'PooTools/PToolsCore'
        subspec.source_files = 'PooToolsSource/Banner/**/*.{h,m,swift}'
        subspec.frameworks = 'UIKit', 'Foundation'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS" => "POOTOOLS_BANNER POOTOOLS_COCOAPODS"
        }
    end

    # English: Publish typed SF Symbols and the normalized catalog as a small reusable layer.
    # Español: Publica los SF Symbols tipados y el catálogo normalizado como una capa reutilizable pequeña.
    # 中文：将类型化 SF Symbols 和标准化目录作为轻量可复用层公开。
    s.subspec 'Symbols' do |subspec|
        subspec.source_files = 'PooToolsSource/PToolsSymbols/**/*.swift'
        subspec.resource_bundles = {
            'PooToolsSymbolsResources' => ['PooToolsSource/PToolsSymbols/Resources/**/*']
        }
        subspec.frameworks = 'UIKit','Foundation','OSLog'
    end

    s.subspec 'PToolsPermissionCore' do |subspec|
        subspec.source_files = 'PooToolsSource/PToolsPermissionCore/*.{h,m,swift}'
        subspec.frameworks = 'Foundation'
        # English: Mark this source as embedded when CocoaPods merges it into the aggregate target.
        # Español: Marca estas fuentes como insertadas cuando CocoaPods las combina en el target agregado.
        # 中文：当 CocoaPods 将源码合并进聚合 target 时，标记为嵌入式契约。
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS" => "POOTOOLS_COCOAPODS POOTOOLS_EMBED_PERMISSION_CORE"
        }
    end

    s.subspec 'PToolsPermissionUI' do |subspec|
        subspec.dependency 'PooTools/PToolsPermissionCore'
        subspec.dependency 'PooTools/PToolsUIFoundation'
        subspec.source_files = 'PooToolsSource/PToolsPermissionUI/*.{h,m,swift}'
        subspec.frameworks = 'UIKit','Foundation'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS" => "POOTOOLS_COCOAPODS POOTOOLS_EMBED_PERMISSION_CORE"
        }
    end

    # English: MediaCore contains only transport-neutral descriptors and protocols.
    # Español: MediaCore solo contiene descriptores y protocolos multimedia neutrales al transporte.
    # 中文：MediaCore 只包含与传输无关的媒体描述符和协议。
    s.subspec 'MediaCore' do |subspec|
        subspec.source_files = 'PooToolsSource/PToolsMediaCore/*.{h,m,swift}'
        subspec.frameworks = 'Foundation'
    end

    # English: Publish the Foundation-only device layer as an independent subspec.
    # Español: Publica la capa de dispositivos basada solo en Foundation como un subspec independiente.
    # 中文：将仅依赖 Foundation 的设备层作为独立 subspec 发布。
    s.subspec 'Device' do |subspec|
        subspec.source_files = 'PooToolsSource/PToolsDevice/**/*.swift'
        subspec.resource_bundles = {
            'PooToolsDeviceResources' => ['PooToolsSource/PToolsDevice/PrivacyInfo.xcprivacy']
        }
        subspec.frameworks = 'Foundation'
    end

    # English: Publish the Foundation-first platform services as opt-in subspecs.
    # Español: Publica los servicios de plataforma basados en Foundation como subspecs opcionales.
    # 中文：将 Foundation-first 平台服务作为可选 subspec 发布。
    s.subspec 'Connectivity' do |subspec|
        subspec.source_files = 'PooToolsSource/PToolsConnectivity/**/*.swift'
        subspec.frameworks = 'Foundation', 'Network'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS" => "POOTOOLS_CONNECTIVITY POOTOOLS_COCOAPODS"
        }
    end

    s.subspec 'StorageCore' do |subspec|
        subspec.source_files = 'PooToolsSource/PToolsStorageCore/**/*.swift'
        subspec.frameworks = 'Foundation'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS" => "POOTOOLS_STORAGE_CORE POOTOOLS_COCOAPODS"
        }
    end

    s.subspec 'Storage' do |subspec|
        subspec.dependency 'PooTools/StorageCore'
        subspec.dependency 'PooTools/KeyChain'
        subspec.source_files = 'PooToolsSource/PToolsStorage/**/*.swift'
        subspec.frameworks = 'Foundation', 'Security'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS" => "POOTOOLS_STORAGE POOTOOLS_COCOAPODS"
        }
    end

    s.subspec 'RouteCore' do |subspec|
        subspec.source_files = 'PooToolsSource/PToolsRouteCore/**/*.swift'
        subspec.frameworks = 'Foundation'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS" => "POOTOOLS_ROUTE_CORE POOTOOLS_COCOAPODS"
        }
    end

    s.subspec 'DeepLink' do |subspec|
        subspec.dependency 'PooTools/RouteCore'
        subspec.source_files = 'PooToolsSource/PToolsDeepLink/**/*.swift'
        subspec.frameworks = 'Foundation'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS" => "POOTOOLS_DEEPLINK POOTOOLS_COCOAPODS"
        }
    end

    s.subspec 'Notifications' do |subspec|
        subspec.dependency 'PooTools/RouteCore'
        subspec.dependency 'PooTools/NotificationPermission'
        subspec.source_files = 'PooToolsSource/PToolsNotifications/**/*.swift'
        subspec.frameworks = 'Foundation', 'UserNotifications', 'UniformTypeIdentifiers'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS" => "POOTOOLS_NOTIFICATIONS POOTOOLS_COCOAPODS"
        }
    end

    s.subspec 'BackgroundTasks' do |subspec|
        subspec.source_files = 'PooToolsSource/PToolsBackgroundTasks/**/*.swift'
        subspec.frameworks = 'Foundation', 'BackgroundTasks'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS" => "POOTOOLS_BACKGROUND_TASKS POOTOOLS_COCOAPODS"
        }
    end

    # English: Publish the P1 application-capability modules as opt-in subspecs.
    # Español: Publica los módulos de capacidades P1 como subspecs opt-in.
    # 中文：将 P1 应用能力模块作为可选 subspec 发布。
    s.subspec 'Theme' do |subspec|
        subspec.dependency 'PooTools/PToolsUIFoundation'
        subspec.source_files = 'PooToolsSource/PToolsTheme/**/*.swift'
        subspec.frameworks = 'Foundation', 'UIKit'
    end

    s.subspec 'Accessibility' do |subspec|
        subspec.dependency 'PooTools/PToolsUIFoundation'
        subspec.source_files = 'PooToolsSource/PToolsAccessibility/**/*.swift'
        subspec.frameworks = 'Foundation', 'UIKit'
    end

    s.subspec 'ContentState' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PooTools/Theme'
        subspec.dependency 'PooTools/Accessibility'
        subspec.dependency 'PooTools/Connectivity'
        subspec.source_files = 'PooToolsSource/PToolsContentState/**/*.swift'
        subspec.frameworks = 'Foundation', 'UIKit'
    end

    s.subspec 'Form' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PooTools/PToolsCore'
        subspec.dependency 'PooTools/Theme'
        subspec.dependency 'PooTools/ContentState'
        subspec.dependency 'PooTools/Accessibility'
        subspec.dependency 'PooTools/Input'
        subspec.dependency 'PooTools/Picker'
        subspec.dependency 'PooTools/CheckBox'
        subspec.dependency 'PooTools/Slider'
        subspec.dependency 'PooTools/Stepper'
        subspec.source_files = 'PooToolsSource/PToolsForm/**/*.swift'
        subspec.frameworks = 'Foundation', 'UIKit'
    end

    s.subspec 'Bluetooth' do |subspec|
        subspec.source_files = 'PooToolsSource/PToolsBluetooth/**/*.swift'
        subspec.frameworks = 'Foundation', 'CoreBluetooth'
    end

    s.subspec 'Documents' do |subspec|
        subspec.dependency 'PooTools/PDF'
        subspec.source_files = 'PooToolsSource/PToolsDocuments/**/*.swift'
        subspec.frameworks = 'Foundation', 'UIKit', 'UniformTypeIdentifiers', 'QuickLook'
    end

    s.subspec 'SimulationCore' do |subspec|
        subspec.source_files = 'PooToolsSource/PToolsSimulationCore/**/*.swift'
        subspec.frameworks = 'Foundation'
    end

    s.subspec 'Simulation' do |subspec|
        subspec.dependency 'PooTools/SimulationCore'
        subspec.dependency 'PooTools/Connectivity'
        subspec.dependency 'PooTools/Bluetooth'
        subspec.dependency 'PooTools/PToolsCore'
        subspec.dependency 'PooTools/PToolsDevice'
        subspec.source_files = 'PooToolsSource/PToolsSimulation/**/*.swift'
        subspec.frameworks = 'Foundation'
    end

    # English: Publish P2 configuration, feedback, and audio as optional native modules.
    # Español: Publica Configuration, Feedback y Audio de P2 como módulos nativos opcionales.
    # 中文：将 P2 的 Configuration、Feedback 和 Audio 作为可选原生模块发布。
    s.subspec 'Configuration' do |subspec|
        subspec.dependency 'PooTools/Storage'
        subspec.source_files = 'PooToolsSource/PToolsConfiguration/**/*.swift'
        subspec.frameworks = 'Foundation'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS" => "POOTOOLS_CONFIGURATION POOTOOLS_COCOAPODS"
        }
    end

    s.subspec 'Feedback' do |subspec|
        subspec.dependency 'PooTools/PToolsCore'
        subspec.source_files = 'PooToolsSource/PToolsFeedback/**/*.swift'
        subspec.frameworks = 'Foundation', 'UIKit', 'CoreHaptics'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS" => "POOTOOLS_FEEDBACK POOTOOLS_COCOAPODS"
        }
    end

    s.subspec 'Audio' do |subspec|
        subspec.dependency 'PooTools/MicPermission'
        subspec.source_files = 'PooToolsSource/PToolsAudio/**/*.swift'
        subspec.frameworks = 'Foundation', 'AVFoundation', 'AudioToolbox'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS" => "POOTOOLS_AUDIO POOTOOLS_COCOAPODS"
        }
    end

    # English: AppIntents is extension-safe and bridges to the existing RouteCore contract.
    # Español: AppIntents es seguro para extensiones y se conecta con el contrato RouteCore existente.
    # 中文：AppIntents 支持扩展目标，并桥接现有 RouteCore 契约。
    s.subspec 'AppIntents' do |subspec|
        subspec.dependency 'PooTools/RouteCore'
        subspec.source_files = 'PooToolsSource/PToolsAppIntents/**/*.swift'
        subspec.frameworks = 'Foundation', 'AppIntents'
        # English: AppIntents sources are extension-safe, but the umbrella PooTools pod also contains UIKit app APIs.
        # Español: Las fuentes AppIntents son seguras para extensiones, pero el pod paraguas PooTools también contiene API UIKit de la app.
        # 中文：AppIntents 源码支持扩展，但 PooTools 总 Pod 同时包含应用侧 UIKit API。
        # English: Keep the aggregate pod available to the UIKit host; extension targets must depend on the dedicated safe products.
        # Español: Mantén el pod agregado disponible para el host UIKit; los targets de extensión deben usar productos seguros dedicados.
        # 中文：让聚合 Pod 可供 UIKit 宿主使用；扩展 Target 应依赖专用的安全产品。
        subspec.pod_target_xcconfig = {
            "APPLICATION_EXTENSION_API_ONLY" => "NO",
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS" => "POOTOOLS_APPINTENTS POOTOOLS_COCOAPODS"
        }
    end

    # English: WidgetCore keeps shared state and WidgetKit reloads separate from SwiftUI widget UI.
    # Español: WidgetCore separa el estado compartido y las recargas de WidgetKit de la UI SwiftUI del widget.
    # 中文：WidgetCore 将共享状态和 WidgetKit 刷新与 Widget 的 SwiftUI UI 分离。
    s.subspec 'WidgetCore' do |subspec|
        subspec.dependency 'PooTools/Storage'
        subspec.dependency 'PooTools/RouteCore'
        subspec.dependency 'PooTools/DeepLink'
        subspec.source_files = 'PooToolsSource/PToolsWidgetCore/**/*.swift'
        subspec.frameworks = 'Foundation', 'WidgetKit'
        subspec.pod_target_xcconfig = {
            # English: This value applies to the aggregate CocoaPods target, not only WidgetCore files.
            # Español: Este valor se aplica al target agregado de CocoaPods, no solo a los archivos de WidgetCore.
            # 中文：该值作用于 CocoaPods 聚合 Target，而不仅是 WidgetCore 文件。
            "APPLICATION_EXTENSION_API_ONLY" => "NO",
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS" => "POOTOOLS_WIDGET_CORE POOTOOLS_COCOAPODS"
        }
    end

    # English: Activities exposes lifecycle coordination without owning business ActivityAttributes UI.
    # Español: Activities coordina el ciclo de vida sin adueñarse de la UI de ActivityAttributes de negocio.
    # 中文：Activities 只协调生命周期，不负责业务 ActivityAttributes 的 UI 设计。
    s.subspec 'Activities' do |subspec|
        subspec.source_files = 'PooToolsSource/PToolsActivities/**/*.swift'
        subspec.frameworks = 'Foundation', 'ActivityKit'
        subspec.pod_target_xcconfig = {
            # English: Keep UIKit application sources compilable when Activities is selected in the host pod.
            # Español: Mantén compilables las fuentes UIKit de la aplicación cuando el host incluye Activities.
            # 中文：宿主 Pod 选择 Activities 时，保持应用侧 UIKit 源码可编译。
            "APPLICATION_EXTENSION_API_ONLY" => "NO",
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS" => "POOTOOLS_ACTIVITIES POOTOOLS_COCOAPODS"
        }
    end

    # English: Application infrastructure is opt-in and never enters the default Core subspec.
    # Español: La infraestructura de aplicaciones es opt-in y nunca entra en el subspec Core predeterminado.
    # 中文：应用基础设施全部为可选 subspec，不进入默认 Core。
    s.subspec 'DatabaseCore' do |subspec|
        subspec.source_files = 'PooToolsSource/PToolsDatabaseCore/**/*.swift'
        subspec.frameworks = 'Foundation'
    end

    s.subspec 'Database' do |subspec|
        subspec.dependency 'PooTools/DatabaseCore'
        subspec.source_files = 'PooToolsSource/PToolsDatabase/**/*.swift'
        subspec.frameworks = 'Foundation'
        subspec.libraries = 'sqlite3'
    end

    s.subspec 'AuthCore' do |subspec|
        subspec.source_files = 'PooToolsSource/PToolsAuthCore/**/*.swift'
        subspec.frameworks = 'Foundation'
    end

    s.subspec 'Auth' do |subspec|
        subspec.dependency 'PooTools/AuthCore'
        subspec.dependency 'PooTools/Storage'
        subspec.source_files = 'PooToolsSource/PToolsAuth/**/*.swift'
        subspec.frameworks = 'Foundation'
    end

    s.subspec 'SyncCore' do |subspec|
        subspec.source_files = 'PooToolsSource/PToolsSyncCore/**/*.swift'
        subspec.frameworks = 'Foundation'
    end

    s.subspec 'Sync' do |subspec|
        subspec.dependency 'PooTools/SyncCore'
        subspec.source_files = 'PooToolsSource/PToolsSync/**/*.swift'
        subspec.frameworks = 'Foundation'
    end

    s.subspec 'TransferCore' do |subspec|
        subspec.source_files = 'PooToolsSource/PToolsTransferCore/**/*.swift'
        subspec.frameworks = 'Foundation'
    end

    s.subspec 'Transfer' do |subspec|
        subspec.dependency 'PooTools/TransferCore'
        subspec.source_files = 'PooToolsSource/PToolsTransfer/**/*.swift'
        subspec.frameworks = 'Foundation', 'CryptoKit'
    end

    s.subspec 'StoreKit' do |subspec|
        subspec.source_files = 'PooToolsSource/PToolsStoreKit/**/*.swift'
        subspec.frameworks = 'Foundation', 'StoreKit'
    end

    s.subspec 'ObservabilityCore' do |subspec|
        subspec.dependency 'PooTools/PToolsCore'
        subspec.source_files = 'PooToolsSource/PToolsObservabilityCore/**/*.swift'
        subspec.frameworks = 'Foundation'
    end

    s.subspec 'Observability' do |subspec|
        subspec.dependency 'PooTools/ObservabilityCore'
        subspec.source_files = 'PooToolsSource/PToolsObservability/**/*.swift'
        subspec.frameworks = 'Foundation'
    end

    s.subspec 'WebCore' do |subspec|
        subspec.source_files = 'PooToolsSource/PToolsWebCore/**/*.swift'
        subspec.frameworks = 'Foundation'
    end

    s.subspec 'WebBridge' do |subspec|
        subspec.dependency 'PooTools/WebCore'
        subspec.source_files = 'PooToolsSource/PToolsWebBridge/**/*.swift'
        subspec.frameworks = 'Foundation', 'WebKit'
    end

    s.subspec 'Web' do |subspec|
        subspec.dependency 'PooTools/WebBridge'
        subspec.source_files = 'PooToolsSource/PToolsWeb/**/*.swift'
        subspec.frameworks = 'Foundation', 'UIKit', 'WebKit'
    end

    s.subspec 'MapCore' do |subspec|
        subspec.source_files = 'PooToolsSource/PToolsMapCore/**/*.swift'
        subspec.frameworks = 'Foundation'
    end

    s.subspec 'Map' do |subspec|
        subspec.dependency 'PooTools/MapCore'
        subspec.source_files = 'PooToolsSource/PToolsMap/**/*.swift'
        subspec.frameworks = 'Foundation', 'UIKit', 'MapKit', 'CoreLocation', 'Contacts'
    end

    s.subspec 'AppIntegrity' do |subspec|
        subspec.source_files = 'PooToolsSource/PToolsAppIntegrity/**/*.swift'
        subspec.frameworks = 'Foundation', 'DeviceCheck'
    end

    s.subspec 'RealtimeCore' do |subspec|
        subspec.source_files = 'PooToolsSource/PToolsRealtimeCore/**/*.swift'
        subspec.frameworks = 'Foundation'
    end

    s.subspec 'Realtime' do |subspec|
        subspec.dependency 'PooTools/RealtimeCore'
        subspec.dependency 'PooTools/SocketKit'
        subspec.source_files = 'PooToolsSource/PToolsRealtime/**/*.swift'
        subspec.frameworks = 'Foundation', 'Network'
    end

    s.subspec "Core" do |subspec|
        subspec.dependency 'PooTools/PToolsCore'
        subspec.dependency 'PooTools/PToolsPermissionCore'
        # English: Core media adapters use the shared Foundation-only transfer executor.
        # Español: Los adaptadores multimedia de Core usan el ejecutor compartido basado solo en Foundation.
        # 中文：Core 媒体适配器复用共享的 Foundation-only 传输执行器。
        subspec.dependency 'PooTools/TransferCore'
        subspec.dependency 'PooTools/Device'
        subspec.dependency 'PooTools/Date'
        subspec.dependency 'PooTools/PToolsUIFoundation'
        subspec.dependency 'PooTools/Logging'
        subspec.dependency 'PooTools/Symbols'
        subspec.dependency 'SnapKit'
        subspec.dependency 'IQKeyboardToolbarManager'
        subspec.dependency 'IQKeyboardManagerSwift'
        subspec.dependency 'Kingfisher'
        subspec.dependency 'lottie-ios'
        subspec.resource_bundles = {
            'PooToolsResource' => ['PooToolsSource/Resource/**/*','PooToolsSource/Resource/PrivacyInfo.xcprivacy','PooToolsSource/Resources/*.lproj']
        }
        subspec.frameworks = 'UIKit','Foundation','AVKit','CoreFoundation','CoreText','AVFoundation','Photos','AudioToolbox'
        # English: Embed the canonical contract once because CocoaPods subspecs share one aggregate target.
        # Español: Inserta el contrato canónico una sola vez porque los subspecs de CocoaPods comparten un target agregado.
        # 中文：由于 CocoaPods subspec 共用一个聚合 target，只嵌入一次规范契约源码。
        subspec.source_files = 'PooToolsSource/Core/*.{h,m,swift,S}','PooToolsSource/Blur/*.{h,m,swift}','PooToolsSource/ActionsheetAndAlert/*.{h,m,swift}','PooToolsSource/Base/*.{h,m,swift}','PooToolsSource/AppStore/*.{h,m,swift}','PooToolsSource/ApplicationFunction/*.{h,m,swift}','PooToolsSource/BlackMagic/*.{h,m,swift}','PooToolsSource/Button/*.{h,m,swift}','PooToolsSource/Category/*.{h,m,swift}','PooToolsSource/Log/*.{h,m,swift}','PooToolsSource/StatusBar/*.{h,m,swift}','PooToolsSource/Protocol/*.{h,m,swift}','PooToolsSource/Animation/*.{h,m,swift}','PooToolsSource/PermissionCore/*.{h,m,swift}','PooToolsSource/PToolsPermissionCore/*.{h,m,swift}','PooToolsSource/PToolsTransferCore/**/*.swift','PooToolsSource/PhotoLibraryPermission/*.{h,m,swift}','PooToolsSource/AppDelegate/*.{h,m,swift}','PooToolsSource/Foundation/*.{h,m,swift}','PooToolsSource/Language/*.{h,m,swift}','PooToolsSource/DarkMode/*.{h,m,swift}','PooToolsSource/Line/*.{h,m,swift}','PooToolsSource/Badge/*.{h,m,swift}','PooToolsSource/Rotation/*.{h,m,swift}','PooToolsSource/Switch/*.{h,m,swift}','PooToolsSource/Colors/*.{h,m,swift}','PooToolsSource/Font/**/*.{h,m,swift}','PooToolsSource/PToolsFontCore/**/*.swift','PooToolsSource/FloatPanel/*.{h,m,swift}','PooToolsSource/SideMenuControl/*.{h,m,swift}','PooToolsSource/iCloud/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_COCOAPODS POOTOOLS_SPLIT_CORE POOTOOLS_SPLIT_UIFOUNDATION POOTOOLS_SPLIT_PERMISSION_CORE POOTOOLS_EMBED_PERMISSION_CORE POOTOOLS_EMBED_TRANSFER_CORE"
        }
    end

    # English: Adaptive split navigation is optional and reuses the existing Core navigation stack.
    # Español: La navegación adaptativa en columnas es opcional y reutiliza la pila de navegación Core existente.
    # 中文：自适应分栏导航保持可选，并复用现有 Core 导航栈。
    s.subspec 'SplitView' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.source_files = 'PooToolsSource/SplitView/*.{h,m,swift}'
        subspec.frameworks = 'UIKit', 'Foundation'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS" => "POOTOOLS_SPLITVIEW POOTOOLS_COCOAPODS"
        }
    end
    
    # English: Keep the old Network spelling as a thin compatibility alias.
    # Español: Mantiene la grafía antigua de Network como un alias de compatibilidad ligero.
    # 中文：保留旧的 Network 拼写作为轻量兼容别名。
    s.subspec 'NetWork' do |subspec|
        subspec.dependency 'PooTools/Network'
    end

    s.subspec 'Network' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PooTools/TransferCore'
        subspec.dependency 'PooTools/Connectivity'
        subspec.dependency 'PooTools/ModelCore'
        subspec.dependency 'PooTools/ModelLegacySmartCodable'
        subspec.dependency 'PooTools/ModelLegacyKakaJSON'
        subspec.dependency 'PooTools/Loading'
        subspec.dependency 'Alamofire'
        subspec.source_files = 'PooToolsSource/NetWork/*.{h,m,swift}','PooToolsSource/NetWorkModelCore/**/*.swift'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_NETWORK POOTOOLS_COCOAPODS"
        }
    end

    s.subspec 'NotificationBanner' do |subspec|
        # English: Compatibility alias only; the legacy third-party dependency is intentionally gone.
        # Español: Solo alias de compatibilidad; la dependencia de terceros heredada se eliminó intencionadamente.
        # 中文：仅保留兼容别名，旧第三方依赖已明确移除。
        subspec.dependency 'PooTools/Banner'
    end
        
    s.subspec 'DataEncrypt' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'CryptoSwift'
        subspec.source_files = 'PooToolsSource/AESAndDES/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_DATAENCRYPT POOTOOLS_COCOAPODS"
        }
    end

    # English: Publish the native CryptoKit/Security facade without third-party security types.
    # Español: Publica la fachada nativa de CryptoKit/Security sin tipos de seguridad de terceros.
    # 中文：发布不暴露第三方安全类型的 CryptoKit/Security 原生门面。
    s.subspec 'Security' do |subspec|
        subspec.source_files = 'PooToolsSource/Security/*.{h,m,swift}'
        subspec.frameworks = 'Foundation', 'CryptoKit', 'Security', 'LocalAuthentication'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_SECURITY POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'Stepper' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.source_files = 'PooToolsSource/Stepper/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_STEPPER POOTOOLS_COCOAPODS"
        }
    end
            
    s.subspec 'BankCard' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.source_files = 'PooToolsSource/BankCard/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_BANKCARD POOTOOLS_COCOAPODS"
        }
    end
    
    # English: Expose the corrected BioID spelling and preserve BilogyID as a forwarding alias.
    # Español: Expone la grafía corregida BioID y conserva BilogyID como alias de reenvío.
    # 中文：提供正确的 BioID 拼写，并保留 BilogyID 作为转发别名。
    s.subspec 'BilogyID' do |subspec|
        subspec.dependency 'PooTools/BioID'
    end

    s.subspec 'BioID' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PooTools/FaceIDPermission'
        subspec.dependency 'PooTools/KeyChain'
        subspec.frameworks = 'LocalAuthentication','Security'
        subspec.source_files = 'PooToolsSource/BioID/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_BIOID POOTOOLS_BILOGYID POOTOOLS_COCOAPODS"
        }
    end

    s.subspec 'Calendar' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PooTools/CalendarPermission'
        subspec.dependency 'PooTools/RemindersPermission'
        subspec.frameworks = 'EventKit'
        subspec.source_files = 'PooToolsSource/Calendar/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_CALENDAR POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'Telephony' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.frameworks = 'CoreTelephony','WebKit','MessageUI'
        subspec.source_files = 'PooToolsSource/CallMessageMail/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_TELEPHONY POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'CheckBox' do |subspec|
        subspec.source_files = 'PooToolsSource/CheckBox/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_CHECKBOX POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'CheckDirtyWord' do |subspec|
        subspec.source_files = 'PooToolsSource/CheckDirtyWord/*.{h,m,swift}'
        subspec.resource_bundles = {
            'PooToolsCheckDirtyWordResource' => ['PooToolsSource/CheckDirtyWord/Resource/**/*']
        }
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_CHECKDIRTYWORD POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'CodeView' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.source_files = 'PooToolsSource/CodeView/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_CODEVIEW POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'Country' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.source_files = 'PooToolsSource/Country/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_COUNTRY POOTOOLS_COCOAPODS"
        }
    end
        
    s.subspec 'Guide' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PooTools/PageControl'
        subspec.source_files = 'PooToolsSource/Guide/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_GUIDE POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'Input' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PooTools/PToolsUIFoundation'
        subspec.dependency 'PhoneNumberKit'
        subspec.dependency 'SnapKit'
        subspec.source_files = 'PooToolsSource/Input/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_INPUT POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'CustomerNumberKeyboard' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.source_files = 'PooToolsSource/Keyboard/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_CUSTOMERNUMBERKEYWORD POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'KeyChain' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.source_files = 'PooToolsSource/KeyChain/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_KEYCHAIN POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'CustomerLabel' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.frameworks = 'QuartzCore'
        subspec.source_files = 'PooToolsSource/Label/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_CUSTOMERLABEL POOTOOLS_COCOAPODS"
        }
    end
            
    s.subspec 'Loading' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.source_files = 'PooToolsSource/Loading/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_LOADING POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'MediaViewer' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PooTools/MediaCore'
        subspec.dependency 'PooTools/ProgressBar'
        subspec.dependency 'PooTools/PageControl'
        subspec.dependency 'PooTools/LivePhoto'
        subspec.frameworks = 'Photos'
        subspec.source_files = 'PooToolsSource/MediaViewer/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_MEDIAVIEWER POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'Motion' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PooTools/MotionPermission'
        subspec.frameworks = 'CoreMotion'
        subspec.source_files = 'PooToolsSource/Motion/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_MOTION POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'PhoneInfo' do |subspec|
        subspec.frameworks = 'Security'
        subspec.source_files = 'PooToolsSource/PhoneInfo/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_PHONEINFO POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'RateView' do |subspec|
        subspec.dependency 'PooTools/PToolsUIFoundation'
        subspec.dependency 'SnapKit'
        subspec.source_files = 'PooToolsSource/RateView/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_RATE POOTOOLS_COCOAPODS"
        }
    end
        
    s.subspec 'PageControl' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.source_files = 'PooToolsSource/PageControl/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_PAGECONTROL POOTOOLS_COCOAPODS"
        }
    end

    s.subspec 'ScrollBanner' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PooTools/PageControl'
        subspec.source_files = 'PooToolsSource/ScrollBanner/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_SCROLLBANNER POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'SearchBar' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.source_files = 'PooToolsSource/SearchBar/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_SEARCHBAR POOTOOLS_COCOAPODS"
        }
    end

    # English: SearchViewController is an opt-in container layered on Core and SearchBar.
    # Español: SearchViewController es un contenedor opcional sobre Core y SearchBar.
    # 中文：SearchViewController 是建立在 Core 和 SearchBar 之上的可选容器模块。
    s.subspec 'Search' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PooTools/PToolsUIFoundation'
        subspec.dependency 'PooTools/SearchBar'
        subspec.source_files = 'PooToolsSource/Search/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_SEARCH POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'Segmented' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.source_files = 'PooToolsSource/Segmented/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_SEGMENT POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'HandSign' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.source_files = 'PooToolsSource/SignView/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_HANDSIGN POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'Slider' do |subspec|
        subspec.dependency 'PooTools/PToolsUIFoundation'
        subspec.dependency 'SnapKit'
        subspec.source_files = 'PooToolsSource/Slider/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_SLIDER POOTOOLS_COCOAPODS"
        }
    end
            
    s.subspec 'CheckUpdate' do |subspec|
        subspec.dependency 'PooTools/NetWork'
        subspec.source_files = 'PooToolsSource/CheckUpdate/*.{h,m,swift}'
        subspec.dependency 'SwiftJWT'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_CHECKUPDATE POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'Layout' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'CollectionViewPagingLayout'
        subspec.source_files = 'PooToolsSource/Layout/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_LAYOUT POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'Location' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PooTools/Storage'
        subspec.dependency 'PooTools/LocationPermission'
        subspec.source_files = 'PooToolsSource/Location/*.{h,m,swift}'
        subspec.frameworks = 'CoreLocation'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_LOCATION POOTOOLS_COCOAPODS"
        }
    end
        
    s.subspec 'Tabbar' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_TABBAR POOTOOLS_COCOAPODS"
        }
    end

    s.subspec 'SmartScreenshot' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.source_files = 'PooToolsSource/ScreenShot/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_SMARTSCREENSHOT POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'ZipArchive' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'SSZipArchive'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_ZIPARCHIVE POOTOOLS_ZIPARCHINE POOTOOLS_COCOAPODS"
        }
    end
    
    # English: Native Network.framework HTTP server; the old condition remains an internal 5.x alias.
    # Español: Servidor HTTP nativo basado en Network.framework; la condición antigua queda como alias interno de 5.x.
    # 中文：基于 Network.framework 的原生 HTTP Server；旧条件仅作为 5.x 内部兼容别名保留。
    s.subspec 'HTTPServer' do |subspec|
        subspec.source_files = 'PooToolsSource/PToolsHTTPServer/**/*.swift'
        subspec.frameworks = 'Foundation', 'Network', 'UniformTypeIdentifiers', 'Security'
        subspec.libraries = 'z'
    end

    s.subspec 'HTTPFilePortal' do |subspec|
        subspec.dependency 'PooTools/HTTPServer'
        subspec.source_files = 'PooToolsSource/PToolsHTTPFilePortal/**/*.swift'
        subspec.resources = 'PooToolsSource/PToolsHTTPFilePortal/Resources/**/*'
        subspec.frameworks = 'Foundation'
    end

    # English: Keep the old subspec name as a dependency-free forwarding alias until 6.0.
    # Español: Conserva el nombre antiguo del subspec como alias sin dependencias hasta 6.0.
    # 中文：保留旧 subspec 名称作为无第三方依赖的转发别名，直到 6.0 再移除。
    s.subspec 'GCDWebServer' do |subspec|
        subspec.dependency 'PooTools/HTTPFilePortal'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_HTTPSERVER POOTOOLS_CGDWEBSERVER POOTOOLS_COCOAPODS"
        }
    end
                
    s.subspec 'PagingControl' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.source_files = 'PooToolsSource/SegmentControl/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_PAGINGCONTROL POOTOOLS_COCOAPODS"
        }
    end
            
    s.subspec 'ScanQRCode' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PooTools/PhotoPicker'
        subspec.dependency 'PooTools/CameraPermission'
        subspec.source_files = 'PooToolsSource/QRCodeScan/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_SCANQRCODE POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'Picker' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.source_files = 'PooToolsSource/Picker/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_PICKER POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'Instructions' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PooTools/Overlay'
        subspec.source_files = 'PooToolsSource/Instructions/**/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_INSTRUCTIONS POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'ApplicationLinks' do |subspec|
        # English: Use the native PTools application-link implementation with no third-party runtime.
        # Español: Usa la implementación nativa de enlaces de PTools sin runtime de terceros.
        # 中文：使用 PTools 原生应用链接实现，不引入任何第三方运行时。
        subspec.source_files = 'PooToolsSource/PToolsAppz/**/*.{h,m,swift}'
        subspec.frameworks = 'Foundation'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_APPLICATION_LINKS POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'StepCount' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PooTools/HealthPermission'
        subspec.frameworks = 'HealthKit'
        subspec.source_files = 'PooToolsSource/HealthKit/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_STEPCOUNT POOTOOLS_COCOAPODS"
        }
    end
        
    s.subspec 'DEBUG' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PooTools/Overlay'
        subspec.dependency 'PooTools/Symbols'
        subspec.dependency 'PooTools/NetWork'
        subspec.dependency 'PooTools/Share'
        subspec.dependency 'PooTools/SearchBar'
        subspec.dependency 'PooTools/PDF'
        subspec.dependency 'PooTools/Connectivity'
        subspec.dependency 'PooTools/Storage'
        subspec.dependency 'PooTools/RouteCore'
        subspec.dependency 'PooTools/DeepLink'
        subspec.dependency 'PooTools/Notifications'
        subspec.dependency 'PooTools/BackgroundTasks'
        subspec.source_files = 'PooToolsSource/PToolsDebugCore/**/*.swift','PooToolsSource/PToolsDebugMetricsCore/**/*.swift','PooToolsSource/PToolsDebugMetricsUI/**/*.swift','PooToolsSource/PToolsDebugConsoleUI/**/*.swift','PooToolsSource/PToolsDebugInventoryCore/**/*.swift','PooToolsSource/Debug/*.{h,m,swift}','PooToolsSource/LocalConsole/*.{h,m,swift}','PooToolsSource/DevMask/*.{h,m,swift}','PooToolsSource/TouchInspector/*.{h,m,swift}','PooToolsSource/DEBUGLocation/*.{h,m,swift}','PooToolsSource/Inspector/*.{h,m,swift}','PooToolsSource/DebugLibs/*.{h,m,swift}','PooToolsSource/DebugCrash/*.{h,m,swift}','PooToolsSource/DebugFile/*.{h,m,swift}','PooToolsSource/DebugColor/*.{h,m,swift}','PooToolsSource/DebugRuler/*.{h,m,swift}','PooToolsSource/DebugPerformance/*.{h,m,swift}','PooToolsSource/DebugCategory/*.{h,m,swift}','PooToolsSource/DebugUserDefault/*.{h,m,swift}','PooToolsSource/DebugNetwork/*.{h,m,swift}'
    subspec.pod_target_xcconfig = {
        "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_DEBUG POOTOOLS_COCOAPODS"
    }
    end
    
    # Optional diagnostics stream for PTNetwork Studio. Not included by default.
    s.subspec 'DEBUG_StudioBridge' do |subspec|
        subspec.dependency 'PooTools/DEBUG'
        subspec.source_files = 'PooToolsSource/DebugStudioBridge/**/*.swift', 'PooToolsSource/PToolsStudioProtocolCore/**/*.swift', 'PooToolsSource/PToolsDebugInspectorCore/**/*.swift', 'PooToolsSource/PToolsDebugInspectorUI/**/*.swift'
        subspec.frameworks = 'Foundation', 'Security', 'CryptoKit'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS" => "POOTOOLS_DEBUG_STUDIO_BRIDGE POOTOOLS_COCOAPODS"
        }
    end

    s.subspec 'DEBUG_TrackingEyes' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PooTools/DEBUG'
        subspec.dependency 'PooTools/CameraPermission'
        subspec.source_files = 'PooToolsSource/WhereIsMyEye/*.{h,m,swift}'
    subspec.pod_target_xcconfig = {
        "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_DEBUGTRACKINGEYES POOTOOLS_COCOAPODS"
    }
    end

    s.subspec 'Contact' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PooTools/ContactsPermission'
        subspec.source_files = 'PooToolsSource/Contact/*.{h,m,swift}'
    subspec.pod_target_xcconfig = {
        "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_CONTACT POOTOOLS_COCOAPODS"
    }
    end
    
    #########Permission#########
    s.subspec 'NotificationPermission' do |subspec|
        subspec.dependency 'PooTools/PToolsPermissionCore'
        subspec.source_files = 'PooToolsSource/NotificationPermission/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_PERMISSION_NOTIFICATION POOTOOLS_SPLIT_PERMISSION_CORE POOTOOLS_EMBED_PERMISSION_CORE POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'CameraPermission' do |subspec|
        subspec.dependency 'PooTools/PToolsPermissionCore'
        subspec.source_files = 'PooToolsSource/CameraPermission/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_PERMISSION_CAMERA POOTOOLS_SPLIT_PERMISSION_CORE POOTOOLS_EMBED_PERMISSION_CORE POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'LocationPermission' do |subspec|
        subspec.dependency 'PooTools/PToolsPermissionCore'
        subspec.source_files = 'PooToolsSource/LocationPermission/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_PERMISSION_LOCATION POOTOOLS_SPLIT_PERMISSION_CORE POOTOOLS_EMBED_PERMISSION_CORE POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'CalendarPermission' do |subspec|
        subspec.dependency 'PooTools/PToolsPermissionCore'
        subspec.source_files = 'PooToolsSource/CalendarPermission/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_PERMISSION_CALENDAR POOTOOLS_SPLIT_PERMISSION_CORE POOTOOLS_EMBED_PERMISSION_CORE POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'MotionPermission' do |subspec|
        subspec.dependency 'PooTools/PToolsPermissionCore'
        subspec.source_files = 'PooToolsSource/MotionPermission/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_PERMISSION_MOTION POOTOOLS_SPLIT_PERMISSION_CORE POOTOOLS_EMBED_PERMISSION_CORE POOTOOLS_COCOAPODS"
        }
    end
        
    s.subspec 'TrackingPermission' do |subspec|
        subspec.dependency 'PooTools/PToolsPermissionCore'
        subspec.source_files = 'PooToolsSource/TrackingPermission/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_PERMISSION_TRACKING POOTOOLS_SPLIT_PERMISSION_CORE POOTOOLS_EMBED_PERMISSION_CORE POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'RemindersPermission' do |subspec|
        subspec.dependency 'PooTools/PToolsPermissionCore'
        subspec.source_files = 'PooToolsSource/RemindersPermission/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_PERMISSION_REMINDERS POOTOOLS_SPLIT_PERMISSION_CORE POOTOOLS_EMBED_PERMISSION_CORE POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'SpeechRecognizerPermission' do |subspec|
        subspec.dependency 'PooTools/PToolsPermissionCore'
        subspec.source_files = 'PooToolsSource/SpeechPremission/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_PERMISSION_SPEECH POOTOOLS_SPLIT_PERMISSION_CORE POOTOOLS_EMBED_PERMISSION_CORE POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'HealthPermission' do |subspec|
        subspec.dependency 'PooTools/PToolsPermissionCore'
        subspec.source_files = 'PooToolsSource/HealthPermission/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_PERMISSION_HEALTH POOTOOLS_SPLIT_PERMISSION_CORE POOTOOLS_EMBED_PERMISSION_CORE POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'FaceIDPermission' do |subspec|
        subspec.dependency 'PooTools/PToolsPermissionCore'
        subspec.source_files = 'PooToolsSource/FaceIDPermission/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_PERMISSION_FACEIDPERMISSION POOTOOLS_SPLIT_PERMISSION_CORE POOTOOLS_EMBED_PERMISSION_CORE POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'ContactsPermission' do |subspec|
        subspec.dependency 'PooTools/PToolsPermissionCore'
        subspec.source_files = 'PooToolsSource/ContactsPermission/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_PERMISSION_CONTACTS POOTOOLS_SPLIT_PERMISSION_CORE POOTOOLS_EMBED_PERMISSION_CORE POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'MicPermission' do |subspec|
        subspec.dependency 'PooTools/PToolsPermissionCore'
        subspec.source_files = 'PooToolsSource/MicPermission/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_PERMISSION_MIC POOTOOLS_SPLIT_PERMISSION_CORE POOTOOLS_EMBED_PERMISSION_CORE POOTOOLS_COCOAPODS"
        }
    end

    # English: Preserve the historical MeidaPermission name while publishing MediaPermission as canonical.
    # Español: Conserva el nombre histórico MeidaPermission y publica MediaPermission como nombre canónico.
    # 中文：保留历史 MeidaPermission 名称，同时提供规范的 MediaPermission。
    s.subspec 'MeidaPermission' do |subspec|
        subspec.dependency 'PooTools/MediaPermission'
    end

    s.subspec 'MediaPermission' do |subspec|
        subspec.dependency 'PooTools/PToolsPermissionCore'
        subspec.source_files = 'PooToolsSource/MeidaLibraryPermission/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_PERMISSION_MEDIA POOTOOLS_SPLIT_PERMISSION_CORE POOTOOLS_EMBED_PERMISSION_CORE POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'BluetoothPermission' do |subspec|
        subspec.dependency 'PooTools/PToolsPermissionCore'
        subspec.source_files = 'PooToolsSource/BluetoothPermission/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_PERMISSION_BLUETOOTH POOTOOLS_SPLIT_PERMISSION_CORE POOTOOLS_EMBED_PERMISSION_CORE POOTOOLS_COCOAPODS"
        }
    end

    s.subspec 'SiriPermission' do |subspec|
        subspec.dependency 'PooTools/PToolsPermissionCore'
        subspec.source_files = 'PooToolsSource/SiriPermission/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_PERMISSION_SIRI POOTOOLS_SPLIT_PERMISSION_CORE POOTOOLS_EMBED_PERMISSION_CORE POOTOOLS_COCOAPODS"
        }
    end
    #########Permission#########

    s.subspec 'HarbethKit' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PooTools/Symbols'
        subspec.dependency 'Harbeth'
        subspec.dependency 'PooTools/CameraPermission'
#        subspec.dependency 'PooTools/MicPermission'
        subspec.source_files = 'PooToolsSource/C7Collector/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_HARBETHKIT POOTOOLS_COCOAPODS"
        }
    end
        
    # English: Publish the native UIKit popover product above OverlayCore.
    # Español: Publica el producto popover nativo de UIKit sobre OverlayCore.
    # 中文：在 OverlayCore 之上发布 UIKit 原生 Popover 产品层。
    s.subspec 'Popover' do |subspec|
        subspec.dependency 'PooTools/Overlay'
        subspec.dependency 'PooTools/Symbols'
        subspec.source_files = 'PooToolsSource/Popover/**/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_POPOVER POOTOOLS_COCOAPODS"
        }
    end

    # English: Keep PopoverKit as a source-compatible subspec alias without the removed third-party dependency.
    # Español: Conserva PopoverKit como alias compatible sin la dependencia de terceros eliminada.
    # 中文：保留 PopoverKit 作为兼容别名，但不再依赖已移除的第三方库。
    s.subspec 'PopoverKit' do |subspec|
        subspec.dependency 'PooTools/PToolsCore'
        subspec.dependency 'PooTools/Popover'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_POPOVER POOTOOLS_POPOVERKIT POOTOOLS_COCOAPODS"
        }
    end
        
    s.subspec 'SVG' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PocketSVG'
        subspec.dependency 'Protobuf', '= 3.22.1'
        subspec.dependency 'SVGAPlayer'
        subspec.source_files = 'PooToolsSource/KingfisherSVG/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_SVG POOTOOLS_COCOAPODS"
        }
    end
    
#    s.subspec 'SVGA' do |subspec|
#        subspec.dependency 'PooTools/Core'
#        subspec.dependency 'Protobuf', '= 3.22.1'
#        subspec.dependency 'SVGAPlayer'
#        subspec.source_files = 'PooToolsSource/SVGA/*.{h,m,swift}'
#        subspec.pod_target_xcconfig = {
#            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_SVGA POOTOOLS_COCOAPODS"
#        }
#    end
    
    s.subspec 'Share' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PooTools/CustomerLabel'
        subspec.dependency 'SnapKit'
        subspec.source_files = 'PooToolsSource/Share/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_SHARE POOTOOLS_COCOAPODS"
        }
    end
            
    s.subspec 'Vision' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.source_files = 'PooToolsSource/Vision/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_VISION POOTOOLS_COCOAPODS"
        }
    end
         
    s.subspec 'Router' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PooTools/RouteCore'
        subspec.dependency 'PooTools/DeepLink'
        subspec.source_files = 'PooToolsSource/Router/*.{h,m,swift}'
        subspec.public_header_files = 'PooToolsSource/Router/*.h'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_ROUTER POOTOOLS_COCOAPODS"
        }
    end

    s.subspec 'Ping' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.source_files = 'PooToolsSource/Ping/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_PING POOTOOLS_COCOAPODS"
        }
    end

    s.subspec 'VideoEditor' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PooTools/Symbols'
        subspec.dependency 'PooTools/MediaCore'
        subspec.dependency 'PooTools/HarbethKit'
        subspec.dependency 'PooTools/ProgressBar'
        subspec.dependency 'PooTools/Loading'
        subspec.source_files = 'PooToolsSource/VideoEditor/*.{h,m,swift}'
#        subspec.resource_bundles = {
#            'PTVideoEditorResources' => ['PooToolsSource/VideoEditor/*.xcassets']
#        }
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_VIDEOEDITOR POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'SpeedPanel' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.source_files = 'PooToolsSource/SpeedPanel/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_SPEEDPANEL POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'NetworkSpeedTest' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.source_files = 'PooToolsSource/NetworkSpeedTest/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_NETWORKSPEEDTEST POOTOOLS_COCOAPODS"
        }
    end
    
    #
    #<key>LSApplicationQueriesSchemes</key>
    #<array>
    #    <string>undecimus</string>
    #    <string>sileo</string>
    #    <string>zbra</string>
    #    <string>filza</string>
    #   <string>activator</string>
    #</array>
    #
    s.subspec 'SecuritySuite' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'IOSSecuritySuite'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_SECURITYSUITE POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'OSSKitSpeech' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PooTools/SpeechRecognizerPermission'
        subspec.frameworks = 'Speech'
        subspec.source_files = 'PooToolsSource/OSSKit/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_OSSKITSPEECH POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'iOS17Tips' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.source_files = 'PooToolsSource/iOS17Tips/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_iOS17TIPS POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'WhatsNewsKit' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.source_files = 'PooToolsSource/WhatsNewsKit/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_WHATSNEWSKIT POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'HeartRate' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'lottie-ios'
        subspec.dependency 'PooTools/CameraPermission'
        subspec.source_files = 'PooToolsSource/HeartRate/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_HEARTRATE POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'PhotoPicker' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PooTools/Symbols'
        subspec.dependency 'PooTools/MediaCore'
        subspec.dependency 'PooTools/ImagePicker'
        subspec.dependency 'PooTools/Loading'
        subspec.source_files = 'PooToolsSource/PhotoPicker/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_PHOTOPICKER POOTOOLS_COCOAPODS"
        }
    end

    s.subspec 'ImagePicker' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PooTools/CameraPermission'
        subspec.source_files = 'PooToolsSource/ImagePicker/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_IMAGEPICKER POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'FilterCamera' do |subspec|
        # English: Keep this historical subspec as an aggregate over the real C7Collector implementation.
        # Español: Mantiene este subspec histórico como agregado sobre la implementación real de C7Collector.
        # 中文：保留这个历史 subspec 作为真实 C7Collector 实现的聚合入口。
        subspec.dependency 'PooTools/HarbethKit'
        subspec.dependency 'PooTools/MediaViewer'
    end
    
    s.subspec 'ImageEditor' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PooTools/Symbols'
        subspec.dependency 'PooTools/MediaCore'
        subspec.dependency 'PooTools/HarbethKit'
        subspec.dependency 'PooTools/PhotoPicker'
        subspec.source_files = 'PooToolsSource/ImageEditor/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_IMAGEEDITOR POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'ProgressBar' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.source_files = 'PooToolsSource/ProgressBar/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_PROGRESSBAR POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'ChinesePinyin' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.source_files = 'PooToolsSource/Pinyin/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_CHINESEPINYIN POOTOOLS_COCOAPODS"
        }
    end
        
    s.subspec 'Circle' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.source_files = 'PooToolsSource/Circle/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_CIRCLE POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'MessageKit' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PooTools/Symbols'
        subspec.dependency 'PooTools/CustomerLabel'
        subspec.source_files = 'PooToolsSource/MessageKit/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_MESSAGEKIT POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'SocketKit' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PooTools/Network'
        subspec.dependency 'PooTools/Logging'
        subspec.source_files = 'PooToolsSource/SocketKit/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_SOCKETKIT POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'PDF' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.source_files = 'PooToolsSource/PDF/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_PDF POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'IAP' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.source_files = 'PooToolsSource/IAP/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_IAP POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'LivePhoto' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.source_files = 'PooToolsSource/LivePhoto/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_LIVEPHOTO POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'Flag' do |subspec|
        subspec.dependency 'PooTools/Core'
    end
    
    s.subspec 'WebKit' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.frameworks = 'Foundation', 'UIKit', 'WebKit'
        subspec.source_files = 'PooToolsSource/WebKit/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_WEBKIT POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'MXMetricManagerKit' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.source_files = 'PooToolsSource/MXMetricKitManager/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_MXMETRICMANAGERKIT POOTOOLS_MXMERRICKITMANAGER POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'NFCKit' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.source_files = 'PooToolsSource/NFC/*.{h,m,swift}'
        subspec.frameworks = 'CoreNFC'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_NFC POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'TipsView' do |subspec|
        subspec.dependency 'PooTools/Core'
        # PT6-005: PTTipsOverlayIntegration returns PTOverlayHandle and uses
        # PTOverlayHost/PTAnchorResolver; keep CocoaPods' dependency graph in
        # parity with the SwiftPM PooToolsTipsView target.
        subspec.dependency 'PooTools/Overlay'
        subspec.source_files = 'PooToolsSource/TipsView/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_TIPSVIEW POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'VideoCache' do |subspec|
        # English: Keep the 5.x name while using PTools' native file cache instead of a proxy server.
        # Español: Conserva el nombre de 5.x y usa la caché de archivos nativa de PTools en lugar de un servidor proxy.
        # 中文：保留 5.x 名称，改用 PTools 原生文件缓存，不再依赖代理服务器。
        subspec.dependency 'PooTools/Core'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_VIDEOCACHE POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'Hud' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PooTools/ProgressBar'
        subspec.source_files = 'PooToolsSource/Hud/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_HUD POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'LaunchTimeProfiler' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.source_files = 'PooToolsSource/LaunchTimeProfiler/*.{h,m,swift}'
        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_LAUNCHTIMEPROFILER POOTOOLS_COCOAPODS"
        }
    end
    
    s.subspec 'InputAll' do |subspec|
        subspec.dependency 'PooTools/Core'
        subspec.dependency 'PooTools/SplitView'
        subspec.dependency 'PooTools/DataEncrypt'
        subspec.dependency 'PooTools/Security'
        subspec.dependency 'PooTools/Hud'
        subspec.dependency 'PooTools/BankCard'
        subspec.dependency 'PooTools/BilogyID'
        subspec.dependency 'PooTools/Calendar'
        subspec.dependency 'PooTools/Telephony'
        subspec.dependency 'PooTools/CheckBox'
        subspec.dependency 'PooTools/CheckDirtyWord'
        subspec.dependency 'PooTools/CodeView'
        subspec.dependency 'PooTools/Country'
        subspec.dependency 'PooTools/Guide'
        subspec.dependency 'PooTools/Input'
        subspec.dependency 'PooTools/CustomerNumberKeyboard'
        subspec.dependency 'PooTools/KeyChain'
        subspec.dependency 'PooTools/CustomerLabel'
        subspec.dependency 'PooTools/Loading'
        subspec.dependency 'PooTools/MediaViewer'
        subspec.dependency 'PooTools/Motion'
        subspec.dependency 'PooTools/PhoneInfo'
        subspec.dependency 'PooTools/RateView'
        subspec.dependency 'PooTools/PageControl'
        subspec.dependency 'PooTools/ScrollBanner'
        subspec.dependency 'PooTools/SearchBar'
        subspec.dependency 'PooTools/Search'
        subspec.dependency 'PooTools/Segmented'
        subspec.dependency 'PooTools/Slider'
        subspec.dependency 'PooTools/CheckUpdate'
        subspec.dependency 'PooTools/Layout'
        subspec.dependency 'PooTools/Tabbar'
        subspec.dependency 'PooTools/SmartScreenshot'
        subspec.dependency 'PooTools/ZipArchive'
        subspec.dependency 'PooTools/HTTPFilePortal'
        subspec.dependency 'PooTools/PagingControl'
        subspec.dependency 'PooTools/Picker'
        subspec.dependency 'PooTools/Instructions'
        # English: Include UI-safe P2 modules only in the opt-in full bundle, never in Core.
        # Español: Incluye los módulos P2 seguros para UI solo en el bundle completo opt-in, nunca en Core.
        # 中文：仅将适用于普通 App Target 的 P2 模块加入可选完整功能包，不进入 Core 默认依赖。
        subspec.dependency 'PooTools/Configuration'
        subspec.dependency 'PooTools/Feedback'
        subspec.dependency 'PooTools/Audio'
        subspec.dependency 'PooTools/ApplicationLinks'
        subspec.dependency 'PooTools/LaunchTimeProfiler'
        subspec.dependency 'PooTools/HarbethKit'
        subspec.dependency 'PooTools/PopoverKit'
        subspec.dependency 'PooTools/ScanQRCode'
        subspec.dependency 'PooTools/Stepper'
        subspec.dependency 'PooTools/Location'
        subspec.dependency 'PooTools/SVG'
        subspec.dependency 'PooTools/Share'
        subspec.dependency 'PooTools/DEBUG'
        subspec.dependency 'PooTools/DEBUG_TrackingEyes'
        subspec.dependency 'PooTools/Vision'
        subspec.dependency 'PooTools/Banner'
        subspec.dependency 'PooTools/NetWork'
        subspec.dependency 'PooTools/Router'
        subspec.dependency 'PooTools/Ping'
        subspec.dependency 'PooTools/VideoEditor'
        subspec.dependency 'PooTools/SecuritySuite'
        subspec.dependency 'PooTools/OSSKitSpeech'
        subspec.dependency 'PooTools/iOS17Tips'
        subspec.dependency 'PooTools/WhatsNewsKit'
        subspec.dependency 'PooTools/HeartRate'
        subspec.dependency 'PooTools/PhotoPicker'
        subspec.dependency 'PooTools/ImageEditor'
        subspec.dependency 'PooTools/ProgressBar'
        subspec.dependency 'PooTools/ChinesePinyin'
#        subspec.dependency 'PooTools/SVGA'
        subspec.dependency 'PooTools/Circle'
        subspec.dependency 'PooTools/MessageKit'
        subspec.dependency 'PooTools/SocketKit'
        subspec.dependency 'PooTools/PDF'
        subspec.dependency 'PooTools/IAP'
        subspec.dependency 'PooTools/LivePhoto'
        subspec.dependency 'PooTools/Flag'

        subspec.pod_target_xcconfig = {
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS"  => "POOTOOLS_INPUTALL POOTOOLS_COCOAPODS"
        }
    end
end
