import Foundation

/// A persisted sleep session mapped to domain minutes, paralleling
/// `DailyActivityTotal` for activity data. The session's start date
/// attributes it to a night for the insights computations.
public struct SleepSessionTotal: Equatable, Sendable {
    public let startDate: Date
    public let endDate: Date?
    /// Deep sleep minutes (persisted seconds converted to minutes).
    public let deepMinutes: Double
    public let lightMinutes: Double
    public let remMinutes: Double
    public let awakeMinutes: Double
    public let overallScore: Int?

    public init(
        startDate: Date,
        endDate: Date? = nil,
        deepMinutes: Double = 0,
        lightMinutes: Double = 0,
        remMinutes: Double = 0,
        awakeMinutes: Double = 0,
        overallScore: Int? = nil
    ) {
        self.startDate = startDate
        self.endDate = endDate
        self.deepMinutes = deepMinutes
        self.lightMinutes = lightMinutes
        self.remMinutes = remMinutes
        self.awakeMinutes = awakeMinutes
        self.overallScore = overallScore
    }

    /// Total asleep minutes (deep + light + REM).
    public var totalMinutes: Double {
        deepMinutes + lightMinutes + remMinutes
    }

    /// REM share of asleep time in percent, or nil when no time was asleep.
    public var remPercent: Double? {
        guard totalMinutes > 0 else { return nil }
        return remMinutes / totalMinutes * 100
    }
}
