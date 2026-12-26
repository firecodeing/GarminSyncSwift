import Foundation
import SQLiteData

@Table("hrv_samples")
public struct HrvSample: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var timestamp: Date
    /// Required (DM3): the persist loop skips samples whose FIT value is
    /// missing.
    public var value: Double
    public var deviceID: Device.ID?

    public init(timestamp: Date, value: Double, deviceID: Device.ID? = nil) {
        id = UUID()
        self.timestamp = timestamp
        self.value = value
        self.deviceID = deviceID
    }
}
