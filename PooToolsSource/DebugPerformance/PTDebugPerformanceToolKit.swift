//
//  PTDebugPerformanceToolKit.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 2024/5/26.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit
#if SWIFT_PACKAGE
import ptools
#endif

@MainActor
final class PTDebugPerformanceToolKit {
    
    static let shared = PTDebugPerformanceToolKit.init()
    
    static func generate() {
        // iOS 不提供公开 API 主动制造内存警告，也不应通过私有 API 或大块泄漏模拟。
        // 这里保留调试入口，改为记录当前内存状态，实际压力测试请使用 Instruments。
        let currentMemory = shared.currentMemory
        PTNSLogConsole("当前内存约为 \(String(format: "%.1f MB", currentMemory))，请使用 Instruments 进行内存压力测试")
    }
    
    private var floatingView : PFloatingButton?
    private lazy var fpsLabel : UILabel = {
        let label = UILabel()
        label.textColor = .white
        label.backgroundColor = .black
        label.textAlignment = .center
        label.font = .appfont(size: 12)
        return label
    }()
    
    var floatingShow:Bool {
        get {
            if let floating = floatingView {
                return !floating.isHidden
            } else {
                return false
            }
        } set {
            if let floating = floatingView {
                floating.isHidden = !newValue
            }
        }
    }

    var measurementsTimer: Timer?
    let measurementsLimit = 120
    var currentMeasurementIndex = 0

    var cpuMeasurements: [CGFloat] = []
    var currentCPU: CGFloat = 0
    var maxCPU: CGFloat = 0

    @MainActor var fpsCounter = PTFPSTool.shared
    var currentFPS: CGFloat = 0
    var minFPS: CGFloat = 9999
    var maxFPS: CGFloat = 0
    var fpsMeasurements: [CGFloat] = []

    var currentMemory: CGFloat = 0
    var maxMemory: CGFloat = 0
    var memoryMeasurements: [CGFloat] = []

    var currentLeaks: CGFloat = 0
    var maxLeaks: CGFloat = 0
    var leaksMeasurements: [CGFloat] = []

    var timeBetweenMeasurements: TimeInterval = 1
    var controllerMarked: TimeInterval = 120

    var performanceDataUpdateCallBack:((PTDebugPerformanceToolKit)->Void)?

    // The legacy screen reads the same PTInstrumentSession as Studio/Inspector.
    // It does not own a second FPS/CPU/memory sampler.
    private var sharedRecorderSession: PTInstrumentSession?
    private var recorderLease: PTInstrumentRecorder.Lease?
    private var measurementGeneration = UUID()
    private var measurementTaskGeneration: UUID?
    private var measurementTask: Task<Void, Never>?
    private var lifecycleObserver: NSObjectProtocol?
    
    init() {
        lifecycleObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.performanceClose()
                }
            }
    }
    
    deinit {
//        performanceClose()
    }
    
    func performanceClose() {
        measurementsTimer?.invalidate()
        measurementsTimer = nil
        measurementGeneration = UUID()
        measurementTask?.cancel()
        measurementTask = nil
        measurementTaskGeneration = nil
        let lease = recorderLease
        recorderLease = nil
        sharedRecorderSession = nil
        if let lease {
            Task { @MainActor in
                _ = await PTInstrumentRecorder.shared.release(lease)
            }
        }
        fpsCounter.close()
    }
    
    func performanceRestart() {
        measurementsTimer?.invalidate()
        measurementGeneration = UUID()
        measurementTask?.cancel()
        measurementTask = nil
        measurementTaskGeneration = nil
        if recorderLease == nil {
            recorderLease = PTInstrumentRecorder.shared.acquire(
                owner: "legacy-performance",
                instruments: [.fps, .frameTime, .cpu, .memory],
                policy: PTInstrumentSamplingPolicy(
                    cpuMemoryInterval: timeBetweenMeasurements,
                    fpsSampleInterval: max(0.1, timeBetweenMeasurements / 2),
                    maxSessionDuration: 300))
        }
        sharedRecorderSession = recorderLease?.session ?? PTInstrumentRecorder.shared.session
        let timer = Timer(timeInterval: timeBetweenMeasurements,
                          target: self,
                          selector: #selector(updateMeasurements),
                          userInfo: nil,
                          repeats: true)
        measurementsTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }
    
    @MainActor func setupPerformanceMeasurement() {
        currentMeasurementIndex = 0
        cpuMeasurements.removeAll(keepingCapacity: true)
        memoryMeasurements.removeAll(keepingCapacity: true)
        fpsMeasurements.removeAll(keepingCapacity: true)
        leaksMeasurements.removeAll(keepingCapacity: true)
        currentCPU = 0
        currentMemory = 0
        currentFPS = 0
        currentLeaks = 0
        maxCPU = 0
        maxMemory = 0
        minFPS = .greatestFiniteMagnitude
        maxFPS = 0
        maxLeaks = 0
        performanceRestart()
        floatingButtonCreate()
    }
    
    @objc private func updateMeasurements() {
        guard let session = sharedRecorderSession else { return }
        guard measurementTaskGeneration == nil else { return }
        let operationGeneration = measurementGeneration
        measurementTaskGeneration = operationGeneration
        measurementTask = Task { @MainActor [weak self, session, operationGeneration] in
            defer {
                if let self, self.measurementTaskGeneration == operationGeneration {
                    self.measurementTaskGeneration = nil
                    self.measurementTask = nil
                }
            }
            guard let self else { return }
            guard self.measurementGeneration == operationGeneration else { return }
            guard await session.currentState() == .recording else { return }
            let samples = await session.latestSamples(for: [.cpu, .memory, .fps])
            self.currentCPU = CGFloat(samples[.cpu]?.value ?? self.currentCPU)
            self.cpuMeasurements = self.array(self.cpuMeasurements, byAddingMeasurement: self.currentCPU)
            self.maxCPU = max(self.maxCPU, self.currentCPU)

            if samples[.memory]?.unit != "footprintMB" {
                self.currentMemory = CGFloat(samples[.memory]?.value ?? self.currentMemory)
            }
            self.memoryMeasurements = self.array(self.memoryMeasurements, byAddingMeasurement: self.currentMemory)
            self.maxMemory = max(self.maxMemory, self.currentMemory)

            self.currentFPS = CGFloat(samples[.fps]?.value ?? self.currentFPS)
            self.fpsMeasurements = self.array(self.fpsMeasurements, byAddingMeasurement: self.currentFPS)
            if !self.currentFPS.isZero { self.minFPS = min(self.minFPS, self.currentFPS) }
            self.maxFPS = max(self.maxFPS, self.currentFPS)

            self.currentLeaks = self.leak()
            self.maxLeaks = max(self.maxLeaks, self.currentLeaks)
            self.leaksMeasurements = self.array(self.leaksMeasurements, byAddingMeasurement: self.currentLeaks)
            self.updateFloatingView()
            self.performanceDataUpdateCallBack?(self)
            self.currentMeasurementIndex = min(self.measurementsLimit, self.currentMeasurementIndex + 1)
        }
    }

    private func array<T>(_ array: [T], byAddingMeasurement measurement: T) -> [T] {
        var newMeasurements = array

        if currentMeasurementIndex == measurementsLimit {
            // Shift previous measurements
            for index in 0..<measurementsLimit - 1 {
                newMeasurements[index] = newMeasurements[index + 1]
            }

            // Add the new measurement to the end of the array
            newMeasurements[measurementsLimit - 1] = measurement
        } else {
            // Add the next measurement if we haven't reached the limit
            newMeasurements.append(measurement)
        }

        return newMeasurements
    }
    
    func leak() -> CGFloat {
        CGFloat(PTPerformanceLeakDetector.leaks.filter(\.isActive).count)
    }
    
    private func updateFloatingView() {
        if floatingView != nil {
            fpsLabel.text = "CPU:\(String(format: "%.1lf%%", currentCPU)) Memory:\(String(format: "%.1lfMB", currentMemory)) FPS:\(String(format: "%.0lf", currentFPS)) Leaks:\(Int(currentLeaks))"
        }
    }
    
    @MainActor private func floatingButtonCreate() {
        if floatingView == nil {
            guard let hostView = LocalConsole.shared.consoleOverlayWindow ?? PTSceneContext.activeWindow() else { return }
            floatingView = PFloatingButton(inView: hostView, frame: CGRect(x: PTAppBaseConfig.share.defaultViewSpace, y: CGFloat.statusBarHeight(), width: CGFloat.kSCREEN_WIDTH - PTAppBaseConfig.share.defaultViewSpace * 2, height: 30))
            floatingView?.tag = 9999
            floatingView?.autoDocking = false
            floatingView?.addSubview(fpsLabel)
            fpsLabel.snp.makeConstraints { make in
                make.edges.equalToSuperview()
            }
            floatingView?.isHidden = true
        }
    }
}
