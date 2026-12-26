import Foundation
import SQLiteData

/// One goal the user configured in Garmin Connect and the watch synced in
/// its GOALS file. Replaced wholesale on every goals sync — goals are the
/// user's current targets, not history.
@Table("goal_entries")
public struct GoalEntry: Equatable, Identifiable, Sendable {
    /// The FIT goal type, mirroring the seven valid FITSwiftSDK `Goal`
    /// cases. `Goal.invalid` (0xFF) never reaches persistence: the SDK
    /// getter returns nil and the persist loop skips nil types. The column
    /// stays INTEGER.
    public enum GoalType: Int, Sendable {
        case time = 0
        case distance = 1
        case calories = 2
        case frequency = 3
        case steps = 4
        case ascent = 5
        case activeMinutes = 6
    }

    public let id: UUID
    public var type: GoalType
    public var value: Double?
    public var targetValue: Double?
    public var recurrence: Int?
    public var enabled: Bool?
    public var startDate: Date?
    public var endDate: Date?
    public var sport: String?
    public var deviceID: Device.ID?

    public init(
        type: GoalType,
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

    /// GarminCore `GoalRecurrence.daily`. `recurrence` stays an Int (out of
    /// scope for the enum conversion).
    public static let dailyRecurrenceRawValue = 1
}

extension GoalEntry.GoalType: QueryBindable {}
