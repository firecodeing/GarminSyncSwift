import Foundation

/// One RAW stored monitoring row: the per-record values exactly as the
/// watch sent them, before any read-time derivation. Garmin FIT monitoring
/// records carry CUMULATIVE per-day per-activity-bucket counters (the FIT
/// SDK profile's `accumulated: false` marking does not match executed
/// watch data), so a raw record re-states its bucket's running total
/// since midnight rather than an interval delta.
///
/// Records are stored as-is (no parse-time or persist-time merging); the
/// interpretation lives exclusively in ``MonitoringDerivation`` so the
/// app, the widget and the graphs can never diverge.
public struct MonitoringRawSample: Equatable, Sendable {
    public let timestamp: Date
    /// The record's activity bucket (the parser's computed activity
    /// type); nil = the NOT_MEASURED bucket.
    public let activityType: Int?
    public let steps: Int?
    public let calories: Double?
    public let activeCalories: Int?
    public let moderateMinutes: Int?
    public let vigorousMinutes: Int?
    public let distance: Double?
    public let ascent: Double?
    public let descent: Double?
    public let activeTime: Double?

    public init(
        timestamp: Date,
        activityType: Int? = nil,
        steps: Int? = nil,
        calories: Double? = nil,
        activeCalories: Int? = nil,
        moderateMinutes: Int? = nil,
        vigorousMinutes: Int? = nil,
        distance: Double? = nil,
        ascent: Double? = nil,
        descent: Double? = nil,
        activeTime: Double? = nil
    ) {
        self.timestamp = timestamp
        self.activityType = activityType
        self.steps = steps
        self.calories = calories
        self.activeCalories = activeCalories
        self.moderateMinutes = moderateMinutes
        self.vigorousMinutes = vigorousMinutes
        self.distance = distance
        self.ascent = ascent
        self.descent = descent
        self.activeTime = activeTime
    }
}
