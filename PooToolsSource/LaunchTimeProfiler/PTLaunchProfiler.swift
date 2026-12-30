//
//  PTLaunchProfiler.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 28/5/2026.
//  Copyright © 2026 crazypoo. All rights reserved.
//

import UIKit

// English: Import the umbrella Core target explicitly for standalone SwiftPM builds.
// Español: Importa explícitamente el target Core para las compilaciones SwiftPM independientes.
// 中文：独立 SwiftPM 编译时，显式导入 Core 聚合 target。
#if SWIFT_PACKAGE
import ptools
#endif
import Foundation
import SnapKit

/// 冷启动耗时分析器
@MainActor
public class PTLaunchProfiler {

    public enum LaunchKind: String, Sendable {
        case cold
        case warm
        case unknown
    }

    public struct LaunchSpan: Sendable, Equatable {
        public let id: UUID
        public let name: String
        public let startMonotonicNanoseconds: UInt64
        public let endMonotonicNanoseconds: UInt64?

        public var duration: TimeInterval? {
            guard let endMonotonicNanoseconds,
                  endMonotonicNanoseconds >= startMonotonicNanoseconds else { return nil }
            return Double(endMonotonicNanoseconds - startMonotonicNanoseconds) / 1_000_000_000
        }
    }
    
    /// 全局单例
    public static let shared = PTLaunchProfiler()
    
    /// 里程碑数据模型
    public struct Milestone {
        public let name: String
        public let timestamp: TimeInterval
        public let threadName: String
        public let monotonicNanoseconds: UInt64?
        public let isProcessStartKnown: Bool
        /// 距离进程启动的相对时间
        public var timeOffsetFromStart: TimeInterval = 0
        /// 距离上一个里程碑的间距时间
        public var timeOffsetFromPrevious: TimeInterval = 0
    }
    
    // MARK: - 私有属性
    private let lock = NSRecursiveLock()
    private var milestones: [Milestone] = []
    private var processStartTime: TimeInterval?
    private var processStartKnown = false
    private var mainStartMonotonicNanoseconds: UInt64? = nil
    private var didFinishLaunchingMonotonicNanoseconds: UInt64? = nil
    private var firstScreenRenderMonotonicNanoseconds: UInt64? = nil
    private var spans: [UUID: LaunchSpan] = [:]
    public private(set) var launchKind: LaunchKind = .unknown
    private var mainStartTime: TimeInterval = 0
    private var didFinishLaunchingTime: TimeInterval = 0
    private var firstScreenRenderTime: TimeInterval = 0
    
    private var isFinished: Bool = false
    
    // MARK: - 初始化
    // English: Hosts may own a profiler explicitly; shared remains the process-start compatibility instance.
    // Español: El host puede poseer un profiler explícito; shared conserva la instancia compatible de inicio de proceso.
    // 中文：宿主可以显式持有性能分析器，shared 继续作为进程启动兼容实例。
    public init() {
        // sysctl is the only accepted source for the process creation wall time.
        // If it is unavailable, keep the process-start milestone unknown rather
        // than substituting the profiler construction time.
        self.processStartTime = fetchProcessStartTime()
        self.processStartKnown = processStartTime != nil
        self.launchKind = processStartKnown ? .cold : .unknown
        if let processStartTime {
            appendMilestone(name: "📌 [System] Process Created (Pre-Main Start)",
                            timestamp: processStartTime,
                            monotonicNanoseconds: nil)
        }
    }
    
    // MARK: - 核心生命周期打点 API
    
    /// 记录 Main 阶段开始 (建议在 AppDelegate 的 init 中最早调用)
    public func markMainStart() {
        lock.lock(); defer { lock.unlock() }
        guard mainStartTime == 0 else { return }
        mainStartTime = Date().timeIntervalSince1970
        mainStartMonotonicNanoseconds = DispatchTime.now().uptimeNanoseconds
        appendMilestone(name: "🎬 [Lifecycle] Main() Started (App Delegate Init)")
    }
    
    /// 记录 didFinishLaunchingWithOptions 结束
    public func markDidFinishLaunching() {
        lock.lock(); defer { lock.unlock() }
        guard didFinishLaunchingTime == 0 else { return }
        didFinishLaunchingTime = Date().timeIntervalSince1970
        didFinishLaunchingMonotonicNanoseconds = DispatchTime.now().uptimeNanoseconds
        appendMilestone(name: "📦 [Lifecycle] Did Finish Launching")
    }
    
    /// 记录首屏渲染完成 (调用后将自动锁死记录并打印完整报告)
    public func markFirstScreenRender() {
        lock.lock(); defer { lock.unlock() }
        guard !isFinished else { return }
        
        firstScreenRenderTime = Date().timeIntervalSince1970
        firstScreenRenderMonotonicNanoseconds = DispatchTime.now().uptimeNanoseconds
        appendMilestone(name: "📱 [Lifecycle] First Screen Rendered (viewDidAppear)")
        
        isFinished = true
        processAndRenderReport()
    }
    
    // MARK: - 自定义里程碑打点 API
    
    /// 动态添加一个自定义打点标签 (支持任意线程调用)
    /// - Parameter name: 标签名称，如 "SDK_💡_WeChatInit_Start"
    public func addMilestone(named name: String) {
        lock.lock(); defer { lock.unlock() }
        guard !isFinished else { return }
        appendMilestone(name: "🏷️ \(name)")
    }

    public func markWarmLaunch() {
        lock.lock(); defer { lock.unlock() }
        guard !isFinished else { return }
        launchKind = .warm
    }

    public func beginSpan(named name: String) -> UUID {
        lock.lock(); defer { lock.unlock() }
        let id = UUID()
        spans[id] = LaunchSpan(id: id,
                               name: name,
                               startMonotonicNanoseconds: DispatchTime.now().uptimeNanoseconds,
                               endMonotonicNanoseconds: nil)
        return id
    }

    @discardableResult
    public func endSpan(_ id: UUID) -> LaunchSpan? {
        lock.lock(); defer { lock.unlock() }
        guard let span = spans[id], span.endMonotonicNanoseconds == nil else { return spans[id] }
        let ended = LaunchSpan(id: span.id,
                               name: span.name,
                               startMonotonicNanoseconds: span.startMonotonicNanoseconds,
                               endMonotonicNanoseconds: DispatchTime.now().uptimeNanoseconds)
        spans[id] = ended
        return ended
    }
    
    /// 测量特定代码块的耗时，并自动生成开始/结束的里程碑数据
    /// - Parameters:
    ///   - name: 任务名称
    ///   - block: 需要测量耗时的闭包
    public func measure(named name: String, block: () -> Void) {
        addMilestone(named: "\(name) -> [Start]")
        block()
        addMilestone(named: "\(name) -> [End]")
    }
    
    // MARK: - 获取所有采集数据 (供未来可视化面板使用)
    
    /// 获取当前所有已记录的里程碑数据
    public func getAllMilestones() -> [Milestone] {
        lock.lock(); defer { lock.unlock() }
        return milestones
    }
    
    // MARK: - 私有辅助方法
    
    /// 内部安全的追加里程碑记录
    private func appendMilestone(name: String,
                                 timestamp: TimeInterval = Date().timeIntervalSince1970,
                                 monotonicNanoseconds: UInt64? = DispatchTime.now().uptimeNanoseconds) {
        let currentThread = Thread.current
        let threadDesc = currentThread.isMainThread ? "Main Thread" : (currentThread.name ?? "Sub Thread-\(Unmanaged.passUnretained(currentThread).toOpaque())")
        
        let milestone = Milestone(name: name,
                                  timestamp: timestamp,
                                  threadName: threadDesc,
                                  monotonicNanoseconds: monotonicNanoseconds,
                                  isProcessStartKnown: processStartKnown)
        milestones.append(milestone)
    }
    
    /// 获取进程启动绝对时间（C语言系统底层 API）
    private func fetchProcessStartTime() -> TimeInterval? {
        var kinfo = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        
        let result = sysctl(&mib, u_int(mib.count), &kinfo, &size, nil, 0)
        if result == 0 {
            let startTime = kinfo.kp_proc.p_un.__p_starttime
            return TimeInterval(startTime.tv_sec) + TimeInterval(startTime.tv_usec) / 1_000_000.0
        }
        return nil
    }
    
    /// 数据二次加工与控制台报告打印
    private func processAndRenderReport() {
        guard !milestones.isEmpty else { return }
        
        // 1. 数据计算
        for i in 0..<milestones.count {
            if let processStartTime {
                milestones[i].timeOffsetFromStart = milestones[i].timestamp - processStartTime
            } else {
                milestones[i].timeOffsetFromStart = 0
            }
            if i == 0, let processStartTime {
                milestones[i].timeOffsetFromPrevious = milestones[i].timestamp - processStartTime
            } else if i > 0,
                      let current = milestones[i].monotonicNanoseconds,
                      let previous = milestones[i - 1].monotonicNanoseconds,
                      current >= previous {
                milestones[i].timeOffsetFromPrevious = Double(current - previous) / 1_000_000_000
            } else if i > 0 {
                milestones[i].timeOffsetFromPrevious = milestones[i].timestamp - milestones[i - 1].timestamp
            } else {
                milestones[i].timeOffsetFromPrevious = 0
            }
        }
        
        // 2. 阶段总计计算
        let preMainDuration: TimeInterval? = {
            guard let processStartTime, mainStartTime > 0 else { return nil }
            return mainStartTime - processStartTime
        }()
        let mainDuration = monotonicDuration(from: mainStartMonotonicNanoseconds,
                                             to: didFinishLaunchingMonotonicNanoseconds)
            ?? ((didFinishLaunchingTime > 0 && mainStartTime > 0) ? didFinishLaunchingTime - mainStartTime : nil)
        let renderDuration = monotonicDuration(from: didFinishLaunchingMonotonicNanoseconds,
                                               to: firstScreenRenderMonotonicNanoseconds)
            ?? ((firstScreenRenderTime > 0 && didFinishLaunchingTime > 0) ? firstScreenRenderTime - didFinishLaunchingTime : nil)
        let totalDuration: TimeInterval? = {
            guard let processStartTime, firstScreenRenderTime > 0 else { return nil }
            return firstScreenRenderTime - processStartTime
        }()
        
        // 3. 打印控制台美化日志
        var reportLines: [String] = []
            
        reportLines.append("\n=========================================================================")
        reportLines.append("🚀 [ptools.LaunchProfiler] APP \(launchKind.rawValue) 启动全链路耗时分析报告")
        reportLines.append("=========================================================================")
        reportLines.append("📌 进程创建时间: \(processStartKnown ? "known" : "unknown")")
        reportLines.append("📊 启动总耗时: \(formattedDuration(totalDuration))")
        reportLines.append("-------------------------------------------------------------------------")
        reportLines.append("⏳ [阶段 1] Pre-Main (系统及动态库加载) : \(formattedDuration(preMainDuration))")
        reportLines.append("⏳ [阶段 2] Main 业务初始化 (AppD init)  : \(formattedDuration(mainDuration))")
        reportLines.append("⏳ [阶段 3] UI 首屏渲染 (呈现给用户)       : \(formattedDuration(renderDuration))")
        reportLines.append("-------------------------------------------------------------------------")
        reportLines.append("📋 详细时间线节点流水 (Timeline Milestones):")
        reportLines.append("-------------------------------------------------------------------------")
        
        for (index, entry) in milestones.enumerated() {
            let startOffset = entry.isProcessStartKnown
                ? String(format: "+%.4fs", entry.timeOffsetFromStart)
                : "unknown"
            let previousOffset = String(format: "+%.4fs", entry.timeOffsetFromPrevious)
            let line = "[#\(String(format: "%02d", index))] 相对起点: \(startOffset)  |  距上节点: \(previousOffset)  |  线程: [\(entry.threadName)]  |  事件: \(entry.name)"
            reportLines.append(line)
        }
        reportLines.append("=========================================================================\n")
        
        // 4. 将所有行拼接并一次性打印，避免被其他线程日志打断
        let finalReport = reportLines.joined(separator: "\n")
        PTNSLogConsole(finalReport)
    }

    private func monotonicDuration(from start: UInt64?, to end: UInt64?) -> TimeInterval? {
        guard let start, let end, end >= start else { return nil }
        return Double(end - start) / 1_000_000_000
    }

    private func formattedDuration(_ duration: TimeInterval?) -> String {
        guard let duration else { return "unknown" }
        return String(format: "%.4f 秒", duration)
    }
}

/// 可视化管理器：负责悬浮入口及数据看板的展现
@MainActor
public final class LaunchVisualizer {
    
    public static let shared = LaunchVisualizer()
    
    // English: A visualizer can be owned by a scene while shared remains the legacy debug entry.
    // Español: El visualizador puede pertenecer a una escena y shared conserva la entrada de depuración heredada.
    // 中文：看板入口可以按场景持有，shared 继续作为旧调试入口。
    public init() {}
    
    /// 显示可视化入口（通常在首屏渲染完成后调用）
    public func showEntry() {
        guard let scene = PTSceneContext.activeWindow()?.windowScene else {
            PTNSLogConsole("⚠️ [ptools] 无法找到可用窗口场景，启动看板入口未显示")
            return
        }
        EntryWindow.share.show(in: scene)
        EntryWindow.share.onTap = { [weak self] in
            self?.presentDashboard()
        }
    }
    
    /// 弹出详情数据看板
    private func presentDashboard() {
        guard let topVC = PTSceneContext.currentViewController(in: EntryWindow.share.windowScene) else {
            PTNSLogConsole("⚠️ [ptools] 无法找到顶层 ViewController，看板弹出失败")
            return
        }
        let milestones = PTLaunchProfiler.shared.getAllMilestones()
        let dashboard = DashboardViewController(milestones: milestones)
        let nav = PTBaseNavControl(rootViewController: dashboard)
        nav.modalPresentationStyle = .fullScreen
        topVC.present(nav, animated: true)
    }
    
    private func getTopViewController(base: UIViewController? = nil) -> UIViewController? {
        let currentBase: UIViewController?
                    
        if let baseVC = base {
            currentBase = baseVC
        } else {
            currentBase = PTSceneContext.rootViewController(in: EntryWindow.share.windowScene)
        }
        
        guard let baseToSearch = currentBase else { return nil }
        
        // 2. 如果是导航控制器 (UINavigationController)，取其可见的顶层
        if let nav = baseToSearch as? UINavigationController {
            return getTopViewController(base: nav.visibleViewController)
        }
        
        // 3. 如果是标签控制器 (UITabBarController)，取其当前选中的层
        if let tab = baseToSearch as? UITabBarController, let selected = tab.selectedViewController {
            return getTopViewController(base: selected)
        }
        
        // 4. 如果当前 VC 已经 present 了其他的弹窗，深入弹窗内部继续查找
        if let presented = baseToSearch.presentedViewController {
            return getTopViewController(base: presented)
        }
        
        // 5. 找到了真正的最顶层
        return baseToSearch
    }
}

// MARK: - 内部组件: 悬浮窗入口

@MainActor
private final class EntryWindow: UIWindow {
    static let share = EntryWindow()

    var onTap: (() -> Void)?
    
    lazy var gesLabel:UILabel = {
        let label = UILabel()
        label.text = "🚀"
        label.textAlignment = .center
        label.font = .systemFont(ofSize: 30)
        label.isUserInteractionEnabled = true
        label.backgroundColor = DynamicColor.randomColor
        return label
    }()
    
    init() {
        super.init(frame: .zero)
        
        windowLevel = .alert + 208
        backgroundColor = .clear
        
        self.addSubview(gesLabel)
        gesLabel.snp.makeConstraints { make in
            make.size.equalTo(64)
            make.center.equalToSuperview()
        }
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        gesLabel.addGestureRecognizer(tap)
        gesLabel.addGestureRecognizer(pan)
    }
        
    required init?(coder: NSCoder) { fatalError() }
    
    @objc private func handleTap() { onTap?() }
    
    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        hide()
    }
    
    func show(in scene: UIWindowScene) {
        if windowScene !== scene {
            windowScene = scene
        }
        frame = scene.coordinateSpace.bounds
        isHidden = false
    }

    func show() {
        guard let scene = PTSceneContext.activeWindow()?.windowScene else { return }
        show(in: scene)
    }
    
    func hide() {
        isHidden = true
    }
    
    public override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let view = super.hitTest(point, with: event)
        if view == gesLabel {
            return view
        }

        // 其余屏幕区域交给 Window 响应以处理 Pan 手势
        return nil
    }
}

// MARK: - 内部组件: 详情看板

private class DashboardViewController: PTBaseViewController, UITableViewDataSource, UITableViewDelegate {
    
    private let milestones: [PTLaunchProfiler.Milestone]
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    
    init(milestones: [PTLaunchProfiler.Milestone]) {
        self.milestones = milestones
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) { fatalError() }
    
    private lazy var copyBtn: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setTitleColor(DynamicColor.randomColor, for: .normal)
        btn.setTitle("Copy Log", for: .normal)
        btn.addTarget(self, action: #selector(copyLog), for: .touchUpInside)
        btn.layer.masksToBounds = true
        btn.bounds = CGRect(origin: .zero, size: .init(width: btn.sizeFor().width + 5, height: 34))
        return btn
    }()

    override func viewDidLoad() {
        super.viewDidLoad()
        self.pt_Title = "Launch Performance Profiler"
        self.view.backgroundColor = .systemBackground
        
        setCustomRightButtons(buttons: [copyBtn])
            
        setupTableView()
    }
    
    private func setupTableView() {
        
        let collectionInset:CGFloat = CGFloat.kTabbarSaveAreaHeight
        let collectionInset_Top:CGFloat = CGFloat.kNavBarHeight_Total
        
        tableView.contentInsetAdjustmentBehavior = .never
        tableView.contentInset.top = collectionInset_Top
        tableView.contentInset.bottom = collectionInset
        tableView.verticalScrollIndicatorInsets.bottom = collectionInset

        view.addSubview(tableView)
        tableView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(MilestoneCell.self, forCellReuseIdentifier: "Cell")
    }
    
    @objc private func dismissSelf() { dismiss(animated: true) }
    
    @objc private func copyLog() {
        // 1. 如果没有数据，直接提示
        guard !milestones.isEmpty else {
            let alert = UIAlertController(title: "提示", message: "暂无日志数据可复制", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            present(alert, animated: true)
            return
        }
        
        // 2. 动态拼接真实的日志内容
        var reportLines: [String] = []
        reportLines.append("🚀 [ptools.LaunchProfiler] APP 冷启动耗时日志导出")
        reportLines.append("=========================================================================")
        
        for (index, entry) in milestones.enumerated() {
            let line = String(format: "[#%02d] 相对起点: +%.4fs  |  距上节点: +%.4fs  |  线程: [%@]  |  事件: %@",
                              index,
                              entry.timeOffsetFromStart,
                              entry.timeOffsetFromPrevious,
                              entry.threadName,
                              entry.name)
            reportLines.append(line)
        }
        reportLines.append("=========================================================================")
        
        // 3. 组合成最终字符串并写入系统剪贴板
        let finalLogString = reportLines.joined(separator: "\n")
        UIPasteboard.general.string = finalLogString
        
        // 4. 弹出成功提示
        let alert = UIAlertController(title: "复制成功", message: "完整数据已复制到剪贴板，快去粘贴分享吧！", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
    
    // MARK: - TableView Logic
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { milestones.count }
    
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        // English: A registration mistake must not crash the diagnostic screen.
        // Español: Un error de registro no debe bloquear la pantalla de diagnóstico.
        // 中文：即使注册配置错误，也不能让诊断页面崩溃。
        guard let cell = tableView.dequeueReusableCell(withIdentifier: "Cell", for: indexPath) as? MilestoneCell else {
            return UITableViewCell(style: .default, reuseIdentifier: nil)
        }
        let item = milestones[indexPath.row]
        cell.configure(index: indexPath.row, milestone: item)
        return cell
    }
}

// MARK: - 内部组件: 自定义 Cell

private class MilestoneCell: UITableViewCell {
    let indexLabel = UILabel()
    let nameLabel = UILabel()
    let timeLabel = UILabel()
    let deltaLabel = UILabel()
    
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        
        indexLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .bold)
        indexLabel.textColor = .systemBlue
        
        nameLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        nameLabel.numberOfLines = 0
        
        timeLabel.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        timeLabel.textColor = .secondaryLabel
        
        deltaLabel.font = .monospacedDigitSystemFont(ofSize: 13, weight: .bold)
        deltaLabel.textColor = .systemGreen
        
        let stack = UIStackView(arrangedSubviews: [indexLabel, nameLabel, timeLabel, deltaLabel])
        stack.axis = .vertical
        stack.spacing = 4
        contentView.addSubview(stack)
        stack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(UIEdgeInsets(top: 12, left: 16, bottom: 12, right: 16))
        }
    }
    
    required init?(coder: NSCoder) { fatalError() }
    
    func configure(index: Int, milestone: PTLaunchProfiler.Milestone) {
        indexLabel.text = "POINT #\(index)"
        nameLabel.text = milestone.name
        let offset = milestone.isProcessStartKnown
            ? "+\(String(format: "%.4f", milestone.timeOffsetFromStart))s"
            : "unknown"
        timeLabel.text = "Offset: \(offset) (\(milestone.threadName))"
        deltaLabel.text = "Interval: +\(String(format: "%.4f", milestone.timeOffsetFromPrevious))s"
    }
}
