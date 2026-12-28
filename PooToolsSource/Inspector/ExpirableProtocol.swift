import Foundation

protocol ExpirableProtocol {
    var expirationDate: Date { get }
}

extension ExpirableProtocol {
    /// The explicit date overload keeps TTL behavior deterministic in tests
    /// and prevents each cache from inventing its own clock semantics.
    func isValid(at date: Date) -> Bool {
        expirationDate > date
    }

    var isValid: Bool { isValid(at: Date()) }
    var isExpired: Bool { !isValid }
}
