import Foundation
import SQLiteData

/// One minute of the raw sleep stream of a watch that does not stage sleep
/// (Q8). Mirrors GarminEntities `FitRawSleepMinute`; the raw values match
/// Gadgetbridge's `SleepMinuteKind` codes.
@Table("raw_sleep_minutes")
public struct RawSleepMinute: Equatable, Identifiable, Sendable {
    /// What the watch said about one minute.
    public enum Kind: Int, Sendable {
        /// Heart rate and movement, left for the estimator to classify.
        case raw = 0
        /// The watch was sure the wearer was awake.
        case awake = 1
        /// Not worn, or no signal.
        case unmeasurable = 2
    }

    public let id: UUID
    public var time: Date
    public var kind: Kind
    /// Movement count for the minute; zero when still. Ignored unless the
    /// kind is raw.
    public var movement: Double
    /// Beats per minute, or nil when the row carried none.
    public var heartRate: Double?
    public var deviceID: Device.ID?

    public init(
        time: Date,
        kind: Kind,
        movement: Double = 0,
        heartRate: Double? = nil,
        deviceID: Device.ID? = nil
    ) {
        id = UUID()
        self.time = time
        self.kind = kind
        self.movement = movement
        self.heartRate = heartRate
        self.deviceID = deviceID
    }
}

extension RawSleepMinute.Kind: QueryBindable {}
