import Foundation
import SQLiteData

/// One goal the user configured in Garmin Connect and the watch synced in
/// its GOALS file. Replaced wholesale on every goals sync — goals are the
/// user's current targets, not history.
@Table("goal_entries")
public struct GoalEntry: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var type: Int
    public var value: Double?
    public var targetValue: Double?
    public var recurrence: Int?
    public var enabled: Bool?
    public var startDate: Date?
    public var endDate: Date?
    public var sport: String?
    public var deviceID: Device.ID?

    public init(
        type: Int,
        value: Double? = nil,
        targetValue: Double? = nil,
        recurrence: Int? = nil,
        enabled: Bool? = nil,
        startDate: Date? = nil,
        endDate: Date? = nil,
        sport: String? = nil,
        deviceID: Device.ID? = nil
    ) {
        id = UUID()
        self.type = type
        self.value = value
        self.targetValue = targetValue
        self.recurrence = recurrence
        self.enabled = enabled
        self.startDate = startDate
        self.endDate = endDate
        self.sport = sport
        self.deviceID = deviceID
    }

    /// GarminCore `Goal.steps` — the FIT goal type of a daily step goal.
    public static let stepsTypeRawValue = 4
    /// GarminCore `Goal.calories` — the FIT goal type of a daily calorie
    /// goal, rendered against the active-energy gauge.
    public static let caloriesTypeRawValue = 2
    /// GarminCore `GoalRecurrence.daily`.
    public static let dailyRecurrenceRawValue = 1
}
