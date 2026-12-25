import FITSwiftSDK
import Foundation

/// One goal from the watch's GOALS FIT file: the goal the user configured
/// in Garmin Connect (daily steps, active minutes, and so on), synced by
/// the watch.
public struct FitGoalSample: Equatable, Sendable {
    public let type: Goal?
    public let value: UInt32?
    public let targetValue: UInt32?
    public let recurrence: GoalRecurrence?
    public let enabled: Bool?
    public let startDate: Date?
    public let endDate: Date?
    public let sport: Sport?
    public let subSport: SubSport?

    public init(
        type: Goal?,
        value: UInt32?,
        targetValue: UInt32?,
        recurrence: GoalRecurrence?,
        enabled: Bool?,
        startDate: Date?,
        endDate: Date?,
        sport: Sport?,
        subSport: SubSport?
    ) {
        self.type = type
        self.value = value
        self.targetValue = targetValue
        self.recurrence = recurrence
        self.enabled = enabled
        self.startDate = startDate
        self.endDate = endDate
        self.sport = sport
        self.subSport = subSport
    }
}
