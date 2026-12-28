import Foundation

/// Pure dashboard metric rules: the body-battery charge/drain trend and
/// overnight-high drop, the stress peak of the day, and the HRV balance
/// zone against the persisted baseline. Domain returns enums and values
/// only — Presentation maps them to localized strings and badges.
public enum DashboardMetricComputer {
    /// The body-battery trend of the day from its first vs last sample.
    public enum BodyBatteryTrend: Equatable, Sendable {
        case charging
        case draining
        case flat
    }

    /// The body-battery trend of `today` from the day's first vs last
    /// sample; nil with fewer than two samples of the day.
    public static func bodyBatteryTrend(
        samples: [MyDayStatsSnapshot.BodyBatteryPoint],
        calendar: Calendar = .current,
        today: Date = Date()
    ) -> BodyBatteryTrend? {
        let todays = samples.filter { calendar.isDate($0.timestamp, inSameDayAs: today) }
        guard todays.count >= 2, let first = todays.first, let last = todays.last else { return nil }
        if last.level > first.level {
            return .charging
        }
        if last.level < first.level {
            return .draining
        }
        return .flat
    }

    /// The overnight high vs the current level when the day is draining:
    /// the day's highest level and its last level, nil when the day has
    /// fewer than two samples or the current level is not below the
    /// high — never a fabricated comparison.
    public static func bodyBatteryOvernightDrop(
        samples: [MyDayStatsSnapshot.BodyBatteryPoint],
        calendar: Calendar = .current,
        today: Date = Date()
    ) -> (high: Int, current: Int)? {
        let todays = samples.filter { calendar.isDate($0.timestamp, inSameDayAs: today) }
        guard
            todays.count >= 2,
            let high = todays.map(\.level).max(),
            let current = todays.last?.level,
            current < high else
        {
            return nil
        }
        return (high: high, current: current)
    }

    /// The stress peak sample of `today` — the largest spike's sample;
    /// nil when there are no samples of the day.
    public static func stressPeak(
        samples: [MyDayStatsSnapshot.StressPoint],
        calendar: Calendar = .current,
        today: Date = Date()
    ) -> MyDayStatsSnapshot.StressPoint? {
        let todays = samples.filter { calendar.isDate($0.timestamp, inSameDayAs: today) }
        return todays.max(by: { $0.value < $1.value })
    }

    /// The HRV balance zone of the last-night average against the
    /// persisted baseline.
    public static func hrvBalanceZone(
        lastNight: Double,
        baseline: (lower: Double, upper: Double)
    ) -> HrvBalanceZone {
        HrvBalanceZone.containing(lastNight, baseline: baseline)
    }
}
