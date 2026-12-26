import Foundation

/// One calendar day's derived resting heart rate (plan section 4.1,
/// assumption A4).
public struct RestingHeartRatePoint: Equatable, Sendable {
    public let date: Date
    public let bpm: Int

    public init(date: Date, bpm: Int) {
        self.date = date
        self.bpm = bpm
    }
}

/// Derived resting heart rate for the Heart Rate detail page (plan
/// section 4.1): the latest value, the 30-day average, and the 30-day
/// series. Days with no heart-rate samples yield no point — values are
/// never fabricated.
public struct RestingHeartRateSnapshot: Equatable, Sendable {
    /// The most recent day's derived value, nil when no day has samples.
    public let latest: RestingHeartRatePoint?
    /// Mean of the 30-day series, rounded; nil when the series is empty.
    public let thirtyDayAverage: Int?
    /// The 30-day series ascending by date; days with no samples yield
    /// no point.
    public let days: [ChartPoint]

    public init(latest: RestingHeartRatePoint?, thirtyDayAverage: Int?, days: [ChartPoint]) {
        self.latest = latest
        self.thirtyDayAverage = thirtyDayAverage
        self.days = days
    }

    /// Delta of the latest value vs the previous calendar day's derived
    /// value, nil when either day has no derived value — never a
    /// fabricated comparison.
    public var deltaFromPreviousDay: Int? {
        guard let latest else {
            return nil
        }
        let calendar = Calendar.current
        guard
            let previousDay = calendar.date(byAdding: .day, value: -1, to: latest.date),
            let previous = days.first(where: { calendar.isDate($0.date, inSameDayAs: previousDay) }) else
        {
            return nil
        }
        return latest.bpm - Int(previous.value.rounded())
    }
}
