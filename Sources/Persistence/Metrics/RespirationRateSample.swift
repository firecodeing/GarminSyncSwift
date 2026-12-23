import Foundation
import SQLiteData

@Table("respiration_rate_samples")
public struct RespirationRateSample: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var timestamp: Date
    public var rate: Double?
    public var deviceID: Device.ID?

    public init(timestamp: Date, rate: Double? = nil, deviceID: Device.ID? = nil) {
        id = UUID()
        self.timestamp = timestamp
        self.rate = rate
        self.deviceID = deviceID
    }
}
