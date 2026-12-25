platform :ios, '17.0'
use_frameworks!

post_install do |installer|
    installer.pods_project.targets.each do |target|
      target.build_configurations.each do |config|
        config.build_settings.delete 'IPHONEOS_DEPLOYMENT_TARGET'
        if config.name == 'Debug'
          config.build_settings['STRIP_INSTALLED_PRODUCT'] = 'NO' # strip Linked product
        else
          config.build_settings['STRIP_INSTALLED_PRODUCT'] = 'YES'
        end
      end
      target.respond_to?(:product_type) and target.product_type == "com.apple.product-type.bundle"
            target.build_configurations.each do |config|
                config.build_settings['CODE_SIGNING_ALLOWED'] = 'NO'
      end
  end
end

target 'PooTools_Example' do
  
  # English: Keep interactive inspectors out of Release and Archive link phases.
  # Español: Mantiene los inspectores interactivos fuera de Release y Archive.
  # 中文：交互式调试工具只进入 Debug，避免 Release/Archive 链接和运行时依赖。
  pod 'FLEX', :configurations => ['Debug']
  pod 'InAppViewDebugger', :configurations => ['Debug']
  pod 'LookinServer', :configurations => ['Debug']
#  pod 'Bugly'
#  pod 'LifetimeTracker', :configurations => ['Debug']
#  pod "HyperioniOS/Core", :configurations => ['Debug']
#  pod 'HyperioniOS/AttributesInspector', :configurations => ['Debug'] # Optional plugin
#  pod 'HyperioniOS/Measurements', :configurations => ['Debug'] # Optional plugin
#  pod 'HyperioniOS/SlowAnimations', :configurations => ['Debug'] # Optional plugin
#  pod 'WoodPeckeriOS', :configurations => ['Debug']
#  pod 'netfox', :configurations => ['Debug']
#  pod 'DiDiPrism'
#  pod 'DiDiPrism_Ability', :subspecs => ['WithBehaviorRecord', 'WithBehaviorReplay', 'WithBehaviorDetect', 'WithDataVisualization']
  # English: Bugly is optional for the example app; use a vendor-provided XCFramework in a host project when needed.
  # Español: Bugly es opcional para el ejemplo; usa un XCFramework del proveedor en el proyecto anfitrión cuando sea necesario.
  # 中文：示例工程中的 Bugly 为可选依赖；需要时由宿主项目接入供应商提供的 XCFramework。
#  pod 'Reveal-SDK', :configurations => ['Debug']
##JD包体分析
#https://github.com/helele90/APPAnalyze

  # PTools is linked through the repository-root local Swift Package reference
  # in PooTools.xcodeproj. CocoaPods remains limited to the third-party Demo host.

  # English: Keep modules imported directly by the example target explicit.
  # Español: Mantén explícitos los módulos que el target de ejemplo importa directamente.
  # 中文：示例 Target 直接导入的模块必须显式声明，不能依赖传递依赖可见性。
  pod 'SVGAPlayer'

#  pod 'MetaCodable'
#  pod 'MetaCodable/HelperCoders'

  pod 'SwiftLint'
  pod 'Swinject'
  pod 'KTVHTTPCache'
  pod 'FlagKit'
#  pod 'Protobuf'
#  pod 'SVGAPlayer'
end
