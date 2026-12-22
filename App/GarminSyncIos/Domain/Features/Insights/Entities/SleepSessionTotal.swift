import Foundation

/// A persisted sleep session mapped to domain minutes, paralleling
/// `DailyActivityTotal` for activity data. The session's start date
/// attributes it to a night for the insights computations.
struct SleepSessionTotal: Equatable, Sendable {
    let startDate: Date
    let endDate: Date?
    /// Deep sleep minutes (persisted seconds converted to minutes).
    let deepMinutes: Double
    let lightMinutes: Double
    let remMinutes: Double
    let awakeMinutes: Double
    let overallScore: Int?

    init(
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
    var totalMinutes: Double {
        deepMinutes + lightMinutes + remMinutes
    }

    /// REM share of asleep time in percent, or nil when no time was asleep.
    var remPercent: Double? {
        guard totalMinutes > 0 else { return nil }
        return remMinutes / totalMinutes * 100
    }
}
