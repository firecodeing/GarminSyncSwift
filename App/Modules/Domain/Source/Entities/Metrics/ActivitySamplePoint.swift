import Foundation

/// One DERIVED cumulative activity point: the per-timestamp cross-bucket
/// sum of the raw monitoring counters (Garmin FIT monitoring records
/// carry cumulative per-day per-activity-bucket counters; the derivation
/// keeps each bucket's latest value and sums across buckets at every
/// timestamp). A derived value of 0 is no-data and is mapped to nil, so
/// zero-cycle records are never plotted or counted as data points.
///
/// Produced by ``MonitoringDerivation``; consumed by the health-stats
/// repositories (app and widget) through
/// ``HealthStatsRepository/activitySampleHistory(deviceId:since:)``.
public struct ActivitySamplePoint: Equatable, Sendable {
    public let timestamp: Date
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

    /// Whether the point carries any cumulative value at all.
    public var hasValues: Bool {
        steps != nil || calories != nil || activeCalories != nil
            || moderateMinutes != nil || vigorousMinutes != nil
            || distance != nil || ascent != nil || descent != nil || activeTime != nil
    }
}
