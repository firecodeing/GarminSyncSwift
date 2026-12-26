import Foundation
import SQLiteData

@Table("respiration_rate_samples")
public struct RespirationRateSample: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var timestamp: Date
    /// Required (DM3): the persist loop skips samples whose FIT rate is
    /// missing.
    public var rate: Double
    public var deviceID: Device.ID?

    public init(timestamp: Date, rate: Double, deviceID: Device.ID? = nil) {
        id = UUID()
        self.timestamp = timestamp
        self.rate = rate
        self.deviceID = deviceID
    }
}
