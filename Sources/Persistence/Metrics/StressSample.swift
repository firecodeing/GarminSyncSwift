import Foundation
import SQLiteData

@Table("stress_samples")
public struct StressSample: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var timestamp: Date
    public var value: Int?
    public var deviceID: Device.ID?

    public init(timestamp: Date, value: Int? = nil, deviceID: Device.ID? = nil) {
        id = UUID()
        self.timestamp = timestamp
        self.value = value
        self.deviceID = deviceID
    }
}
