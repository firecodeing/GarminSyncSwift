import Foundation

/// A persisted HRV sample mapped to a domain point, paralleling
/// `HeartRatePoint` for heart-rate data.
public struct HrvPoint: Equatable, Sendable {
    public let timestamp: Date
    public let value: Double

    public init(timestamp: Date, value: Double) {
        self.timestamp = timestamp
        self.value = value
    }
}
