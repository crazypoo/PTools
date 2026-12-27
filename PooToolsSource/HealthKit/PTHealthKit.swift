//
//  PTHealthKit.swift
//  PooTools_Example
//
//  Created by jax on 2022/10/12.
//  Copyright © 2022 crazypoo. All rights reserved.
//

import UIKit
import HealthKit

// English: Import the umbrella Core target explicitly for standalone SwiftPM builds.
// Español: Importa explícitamente el target Core para las compilaciones SwiftPM independientes.
// 中文：独立 SwiftPM 编译时，显式导入 Core 聚合 target。
#if SWIFT_PACKAGE
import ptools
#endif

public typealias StepBlock = (_ isLoad:Bool,_ stepCount:Double) -> Void

private final class PTHealthKitCompletionOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var didFinish = false
    private let completion: @Sendable (Bool) -> Void

    init(_ completion: @escaping @Sendable (Bool) -> Void) {
        self.completion = completion
    }

    func finish(_ value: Bool) {
        let shouldFinish = lock.withLock {
            guard !didFinish else { return false }
            didFinish = true
            return true
        }
        if shouldFinish { completion(value) }
    }
}

@MainActor
public class PTHealthKit: NSObject {
    public static let share = PTHealthKit()
    
    var isLoad:Bool = false
    var stepCounts:Double = 0
    lazy var healthStore:HKHealthStore = {
        let store = HKHealthStore()
        return store
    }()
    private var statisticsQuery: HKStatisticsCollectionQuery?
    private var isStarted = false
    private var isInvalidated = false
    private var queryGeneration: UInt64 = 0

    public var loadBlock:StepBlock?
    
    public override init() {
        super.init()
    }

    // Lifecycle methods own the long-lived HealthKit query.
    // Estos métodos de ciclo de vida controlan la consulta persistente de HealthKit.
    // 生命周期方法负责管理长期运行的 HealthKit 查询。
    public func start() {
        guard !isInvalidated, !isStarted else { return }
        isStarted = true
        kitSetting()
    }

    public func stop() {
        queryGeneration &+= 1
        if let statisticsQuery {
            healthStore.stop(statisticsQuery)
            self.statisticsQuery = nil
        }
        isStarted = false
    }

    public func invalidate() {
        guard !isInvalidated else { return }
        isInvalidated = true
        stop()
        loadBlock = nil
    }
    
    func dataTypesToRead()->Set<HKObjectType> {
        guard let stepType = HKQuantityType.quantityType(forIdentifier: HKQuantityTypeIdentifier.stepCount) else {
            return []
        }
        return [stepType]
    }

    func kitSetting() {
        guard HKHealthStore.isHealthDataAvailable() else {
            isStarted = false
            PTNSLogConsole("HKHealthStore is not available",levelType: .error,loggerType: .health)
            return
        }
        let types = dataTypesToRead()
        let generation = queryGeneration
        healthStore.requestAuthorization(toShare: nil, read: types) { [weak self] success, error in
            Task { @MainActor [weak self] in
                guard let self,
                      self.isStarted,
                      !self.isInvalidated,
                      self.queryGeneration == generation else { return }
                guard success else {
                    self.isStarted = false
                    PTNSLogConsole("You didn't allow HealthKit to access these read data types. The error was: \(String(describing: error)).",levelType: .error,loggerType: .health)
                    return
                }
                self.stepAll(generation: generation)
            }
        }
    }
    
    private func stepAll(generation: UInt64) {
        // English: quantityType already returns the concrete quantity type; avoid a redundant cast warning.
        // Español: quantityType ya devuelve el tipo concreto; evita una conversión redundante y su advertencia.
        // 中文：quantityType 已经返回具体的 HKQuantityType，移除多余转换以消除警告。
        guard let quantityType = HKQuantityType.quantityType(forIdentifier: HKQuantityTypeIdentifier.stepCount) else {
            return
        }
        let calendar = NSCalendar.current
        var interval = DateComponents()
        interval.day = 1
        var anchorComponents = calendar.dateComponents([.day,.month,.year], from: Date())
        anchorComponents.hour = 0
        guard let anchorDate = calendar.date(from: anchorComponents) else { return }
        if let statisticsQuery {
            healthStore.stop(statisticsQuery)
        }
        let query = HKStatisticsCollectionQuery(quantityType: quantityType,
                                                quantitySamplePredicate: nil,
                                                options: .cumulativeSum,
                                                anchorDate: anchorDate,
                                                intervalComponents: interval)
        statisticsQuery = query
        let publish: @Sendable (HKStatisticsCollectionQuery, HKStatisticsCollection?, Error?) -> Void = { [weak self] _, results, error in
            guard let self else { return }
            let calendar = Calendar.autoupdatingCurrent
            let todayDate = calendar.startOfDay(for: Date())
            let endDate = calendar.date(byAdding: .day, value: 1, to: todayDate) ?? todayDate
            var total: Double = 0
            results?.enumerateStatistics(from: todayDate, to: endDate, with: { result, _ in
                if let quantity = result.sumQuantity() {
                    let value = quantity.doubleValue(for: .count())
                    if value.isFinite, value >= 0 { total += value }
                }
            })
            Task { @MainActor [weak self] in
                guard let self,
                      self.isStarted,
                      !self.isInvalidated,
                      self.queryGeneration == generation else { return }
                if let error {
                    PTNSLogConsole("*** An error occurred while calculating the statistics: \(error.localizedDescription) ***",levelType: .error,loggerType: .health)
                    return
                }
                // Each callback is a snapshot for the current day, not a
                // delta. Overwrite to prevent restart/update double counting.
                self.stepCounts = total
                self.isLoad = true
                self.loadBlock?(self.isLoad, self.stepCounts)
            }
        }
        query.initialResultsHandler = publish
        query.statisticsUpdateHandler = publish
        healthStore.execute(query)
    }
    
    @available(iOS 18.0,watchOS 11.0,*)
    public func updateWorkoutEffortScore(_ sample:HKQuantitySample,workout:HKWorkout,newScore:Double,completion:@escaping @Sendable (Bool) -> Swift.Void) {
        let once = PTHealthKitCompletionOnce(completion)
        guard newScore.isFinite, newScore >= 0,
              let sampleType = HKQuantityType.quantityType(forIdentifier: .workoutEffortScore) else {
            once.finish(false)
            return
        }
        let newSample = HKQuantitySample(type: sampleType,
                                         quantity: HKQuantity(unit: HKUnit.appleEffortScore(), doubleValue: newScore),
                                         start: sample.startDate,
                                         end: sample.endDate)
        let store = healthStore

        // Save and relate the replacement before deleting the old sample.
        // A failed save/relationship therefore cannot erase valid history.
        store.save(newSample) { success, error in
            guard success else {
                if let error { PTNSLogConsole(">> health store save failed %@", error.localizedDescription) }
                once.finish(false)
                return
            }
            store.relateWorkoutEffortSample(newSample, with: workout, activity: nil) { related, relationError in
                guard related else {
                    if let relationError { PTNSLogConsole("relateWorkoutEffortSample failed: %@", relationError.localizedDescription) }
                    store.delete(newSample) { _, _ in once.finish(false) }
                    return
                }
                store.delete(sample) { deleted, deleteError in
                    if let deleteError { PTNSLogConsole("cannot delete the old effort sample: %@", deleteError.localizedDescription) }
                    once.finish(deleted && deleteError == nil)
                }
            }
        }
    }
    
    @available(iOS 18.0,watchOS 11.0,*)
    public func addWordoutEffortScore(_ workout:HKWorkout,score:Double,completion:@escaping @Sendable (Bool) -> Swift.Void) {
        let healthStore = HKHealthStore()
        let sampleType = HKQuantityType.quantityType(forIdentifier: .workoutEffortScore)!
        let newSample = HKQuantitySample(type: sampleType, quantity: HKQuantity(unit: HKUnit.appleEffortScore(), doubleValue: score), start: workout.startDate, end: workout.endDate)
        healthStore.save(newSample) { success, error in
            if let error = error {
                PTNSLogConsole(">> healthstore save failed %@",error.localizedDescription)
            }
            if success {
                HKHealthStore().relateWorkoutEffortSample(newSample, with: workout, activity: nil) { reSuccess, reError in
                    if let reError = reError {
                        PTNSLogConsole("relateWorkoutEffortSample failed: %@",reError.localizedDescription)
                    } else {
                        PTNSLogConsole("relateWorkoutEffortSample success")
                    }
                }
            }
            completion(success)
        }
    }
}
