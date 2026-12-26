import Foundation
import SQLiteData

/// One estimated night of a watch that does not stage sleep (Q8). Mirrors
/// GarminEntities `FitEstimatedSleepSession`; estimated nights are never
/// represented as a watch-reported `SleepSession`. The stage spans live in
/// the owned child table `estimated_sleep_stage_spans`.
@Table("estimated_sleep_sessions")
public struct EstimatedSleepSession: Equatable, Identifiable, Sendable {
    public let id: UUID
    /// Sleep onset, not bed time.
    public var onset: Date
    public var end: Date
    /// True until 45 minutes of not sleeping have been seen after `end`.
    public var inProgress: Bool
    public var sleepMinutes: Int
    public var awakeMinutes: Int
    public var unknownMinutes: Int
    /// The deep and REM score thresholds after the sanity loop.
    public var deepThreshold: Double
    public var remThreshold: Double
    public var deviceID: Device.ID?

    public init(
        onset: Date,
        end: Date,
        inProgress: Bool = false,
        sleepMinutes: Int = 0,
        awakeMinutes: Int = 0,
        unknownMinutes: Int = 0,
        deepThreshold: Double = 0,
        remThreshold: Double = 0,
        deviceID: Device.ID? = nil
    ) {
        id = UUID()
        self.onset = onset
        self.end = end
        self.inProgress = inProgress
        self.sleepMinutes = sleepMinutes
        self.awakeMinutes = awakeMinutes
        self.unknownMinutes = unknownMinutes
        self.deepThreshold = deepThreshold
        self.remThreshold = remThreshold
        self.deviceID = deviceID
    }
}
