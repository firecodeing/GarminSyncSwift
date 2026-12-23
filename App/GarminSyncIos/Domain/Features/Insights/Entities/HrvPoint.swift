import Foundation

/// A persisted HRV sample mapped to a domain point, paralleling
/// `HeartRatePoint` for heart-rate data.
struct HrvPoint: Equatable, Sendable {
    let timestamp: Date
    let value: Double
}
