import Foundation
import SQLiteData

@Table("activity_samples")
public struct ActivitySample: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var timestamp: Date
    /// The record's activity bucket (the parser's computed activity
    /// type); nil = the NOT_MEASURED bucket. Monitoring counters are
    /// cumulative per day per bucket, so the dedupe key is
    /// (timestamp, activityType) and the read-time derivation groups
    /// records by this bucket.
    public var activityType: Int?
    public var heartRate: Int?
    public var calories: Double?
    public var activeCalories: Int?
    public var steps: Int?
    public var distance: Double?
    public var activeTime: Double?
    public var cycles: Double?
    public var ascent: Double?
    public var descent: Double?
    public var moderateActivityMinutes: Int?
    public var vigorousActivityMinutes: Int?
    public var deviceID: Device.ID?

    public init(
        timestamp: Date,
        activityType: Int? = nil,
        heartRate: Int? = nil,
        calories: Double? = nil,
        activeCalories: Int? = nil,
        steps: Int? = nil,
        distance: Double? = nil,
        activeTime: Double? = nil,
        cycles: Double? = nil,
        ascent: Double? = nil,
        descent: Double? = nil,
        moderateActivityMinutes: Int? = nil,
        vigorousActivityMinutes: Int? = nil,
        deviceID: Device.ID? = nil
    ) {
        id = UUID()
        self.timestamp = timestamp
        self.activityType = activityType
        self.heartRate = heartRate
        self.calories = calories
        self.activeCalories = activeCalories
        self.steps = steps
        self.distance = distance
        self.activeTime = activeTime
        self.cycles = cycles
        self.ascent = ascent
        self.descent = descent
        self.moderateActivityMinutes = moderateActivityMinutes
        self.vigorousActivityMinutes = vigorousActivityMinutes
        self.deviceID = deviceID
    }
}
