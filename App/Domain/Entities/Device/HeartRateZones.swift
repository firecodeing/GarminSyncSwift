import Foundation

/// The watch's heart-rate zone configuration, synced from its activity
/// files: the state of the device's zone setup, not a history sample.
public struct HeartRateZones: Equatable, Sendable {
    /// Maximum heart rate from the zones-target definition, in bpm.
    public let maxHeartRate: Int?
    /// Lactate-threshold heart rate from the zones-target definition, in bpm.
    public let thresholdHeartRate: Int?
    /// Upper bound of zones 1-5 in bpm, ascending. The last value is the
    /// effective maximum of zone 5.
    public let zoneBoundaries: [Int]

    public init(maxHeartRate: Int?, thresholdHeartRate: Int?, zoneBoundaries: [Int]) {
        self.maxHeartRate = maxHeartRate
        self.thresholdHeartRate = thresholdHeartRate
        self.zoneBoundaries = zoneBoundaries
    }
}
