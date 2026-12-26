import Foundation
import SQLiteData

/// One watch battery level parsed from a monitoring file: the battery's
/// history over time. Renamed from `BatterySampleEntry` (Q6): the table name
/// `battery_samples` is unchanged, and `level` is required (DM3) — the
/// persist loop skips samples whose FIT capacity value is missing.
@Table("battery_samples")
public struct DeviceBatterySampleEntry: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var timestamp: Date
    public var level: Int
    public var deviceID: Device.ID?

    public init(timestamp: Date, level: Int, deviceID: Device.ID? = nil) {
        id = UUID()
        self.timestamp = timestamp
        self.level = level
        self.deviceID = deviceID
    }
}
