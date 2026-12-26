import Foundation
import SQLiteData

/// The watch's heart-rate zone configuration, exported in its activity
/// files and replaced wholesale on every activity import: the maximum
/// heart rate behind the zone calculation and the per-zone high
/// boundaries. Drives the heart-rate charts' real zone boundaries.
@Table("hr_zone_configs")
public struct HrZoneConfigEntry: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var maxHeartRate: Int?
    public var thresholdHeartRate: Int?
    public var boundary1: Int?
    public var boundary2: Int?
    public var boundary3: Int?
    public var boundary4: Int?
    public var boundary5: Int?
    public var deviceID: Device.ID?

    public init(
        maxHeartRate: Int? = nil,
        thresholdHeartRate: Int? = nil,
        boundary1: Int? = nil,
        boundary2: Int? = nil,
        boundary3: Int? = nil,
        boundary4: Int? = nil,
        boundary5: Int? = nil,
        deviceID: Device.ID? = nil
    ) {
        id = UUID()
        self.maxHeartRate = maxHeartRate
        self.thresholdHeartRate = thresholdHeartRate
        self.boundary1 = boundary1
        self.boundary2 = boundary2
        self.boundary3 = boundary3
        self.boundary4 = boundary4
        self.boundary5 = boundary5
        self.deviceID = deviceID
    }

    /// The zone boundaries ascending, nils skipped.
    public var boundaries: [Int] {
        [boundary1, boundary2, boundary3, boundary4, boundary5].compactMap { $0 }
    }
}
