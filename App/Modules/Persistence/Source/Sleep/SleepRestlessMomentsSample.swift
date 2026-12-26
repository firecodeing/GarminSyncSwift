import Foundation
import SQLiteData

/// One restless-moments record of a night (Q8). Mirrors GarminEntities
/// `FitSleepRestlessMomentsSample`.
@Table("sleep_restless_moments")
public struct SleepRestlessMomentsSample: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var timestamp: Date
    /// Kept whenever non-nil, including 0.
    public var restlessMomentsCount: Int?
    public var deviceID: Device.ID?

    public init(timestamp: Date, restlessMomentsCount: Int? = nil, deviceID: Device.ID? = nil) {
        id = UUID()
        self.timestamp = timestamp
        self.restlessMomentsCount = restlessMomentsCount
        self.deviceID = deviceID
    }
}
