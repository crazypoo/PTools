//
//  PTObjCRuntimeImageInspector.swift
//  PooTools
//
// English: Reports Objective-C runtime visibility explicitly; an empty result is not a load failure.
// Español: Informa explícitamente la visibilidad del runtime Objective-C; un resultado vacío no es un fallo de carga.
// 中文：明确表达 Objective-C Runtime 可见性，空结果不再代表镜像加载失败。
//

import Foundation
#if SWIFT_PACKAGE
import ptools
#endif
import ObjectiveC

enum PTObjCRuntimeImageInspector {
    static func inspect(path: String,
                        maximumClasses: Int = 5_000,
                        isCancelled: @Sendable () -> Bool = { false }) -> PTObjCClassInspectionResult {
        guard !path.isEmpty else {
            return .unavailable(reason: "Image path unavailable")
        }

        var classCount: UInt32 = 0
        let result: PTObjCClassInspectionResult = path.withCString { imagePath in
            guard let classNames = objc_copyClassNamesForImage(imagePath, &classCount) else {
                return classCount == 0 ? .loaded([]) : .failed(message: "Runtime class buffer unavailable")
            }

            defer { free(classNames) }
            let limit = min(max(1, maximumClasses), 20_000)
            var names: [String] = []
            names.reserveCapacity(min(Int(classCount), limit))
            for index in 0..<min(Int(classCount), limit) {
                if isCancelled() {
                    return .unavailable(reason: "Inspection cancelled")
                }
                names.append(String(cString: classNames[index]))
            }
            return .loaded(names.sorted())
        }
        return result
    }
}
