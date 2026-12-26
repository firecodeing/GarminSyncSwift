import Foundation
import SQLiteData

/// One watch battery level parsed from a monitoring file: the battery's
/// history over time.
@Table("battery_samples")
public struct BatterySampleEntry: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var timestamp: Date
    public var level: Int?
    public var deviceID: Device.ID?

    public init(timestamp: Date, level: Int? = nil, deviceID: Device.ID? = nil) {
        id = UUID()
        self.timestamp = timestamp
        self.level = level
        self.deviceID = deviceID
    }
}
