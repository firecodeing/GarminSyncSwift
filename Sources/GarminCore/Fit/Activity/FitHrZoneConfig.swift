import Foundation

/// The watch's heart-rate zone configuration, exported by the watch in its
/// activity files: the `zones_target` maximum heart rate behind the zone
/// calculation and the per-zone high boundaries of the `hr_zone` rows.
public struct FitHrZoneConfig: Equatable, Sendable {
    /// The maximum heart rate the zone calculation uses.
    public let maxHeartRate: UInt8?
    /// The threshold heart rate, when the zones are threshold-based.
    public let thresholdHeartRate: UInt8?
    /// The zones' high boundaries ascending by zone number (Zone 1's high
    /// first, Zone 5's high the last — usually the maximum heart rate);
    /// empty when the file carries no `hr_zone` rows.
    public let zoneHighBpm: [UInt8]

    public init(maxHeartRate: UInt8?, thresholdHeartRate: UInt8?, zoneHighBpm: [UInt8]) {
        self.maxHeartRate = maxHeartRate
        self.thresholdHeartRate = thresholdHeartRate
        self.zoneHighBpm = zoneHighBpm
    }
}
