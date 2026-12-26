import Foundation

/// One goal from the watch's GOALS FIT file: the goal the user configured
/// in Garmin Connect (daily steps, active minutes, and so on), synced by
/// the watch.
public struct FitGoalSample: Equatable, Sendable {
    public let type: FitGoal?
    public let value: UInt32?
    public let targetValue: UInt32?
    public let recurrence: FitGoalRecurrence?
    public let enabled: Bool?
    public let startDate: Date?
    public let endDate: Date?
    public let sport: FitSport?
    public let subSport: FitSubSport?

    public init(
        type: FitGoal?,
        value: UInt32?,
        targetValue: UInt32?,
        recurrence: FitGoalRecurrence?,
        enabled: Bool?,
        startDate: Date?,
        endDate: Date?,
        sport: FitSport?,
        subSport: FitSubSport?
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
