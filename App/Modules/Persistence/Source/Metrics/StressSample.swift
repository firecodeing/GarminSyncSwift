import Foundation
import SQLiteData

@Table("stress_samples")
public struct StressSample: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var timestamp: Date
    /// Required (DM3): the FIT parser already guards nil stress values, and
    /// the persist loop skips the rest.
    public var value: Int
    public var deviceID: Device.ID?

    public init(timestamp: Date, value: Int, deviceID: Device.ID? = nil) {
        id = UUID()
        self.timestamp = timestamp
        self.value = value
        self.deviceID = deviceID
    }
}
