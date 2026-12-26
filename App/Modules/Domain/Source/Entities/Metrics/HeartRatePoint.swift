import Foundation

public struct HeartRatePoint: Equatable, Sendable {
    public let timestamp: Date
    public let heartRate: Int

    public init(timestamp: Date, heartRate: Int) {
        self.timestamp = timestamp
        self.heartRate = heartRate
    }
}
