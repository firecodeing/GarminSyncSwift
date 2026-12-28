import Foundation

/// Pure heart-rate trend rules of the Heart Rate detail page: the
/// resting value and delta vs the previous day, the ±2 bpm thresholds
/// of the resting-vs-average takeaway and the 30-day slope, the insight
/// gate, and the peak zone classification. Domain returns enums and
/// values only — Presentation maps them to localized strings and
/// status badges.
public enum HeartRateTrendComputer {
    /// The resting value of `date` from the watch-reported 30-day series, or
    /// nil when the day has no watch-reported resting point.
    public static func restingValue(
        snapshot: RestingHeartRateSnapshot,
        on date: Date,
        calendar: Calendar = .current
    ) -> Int? {
        guard let point = snapshot.days.first(where: { calendar.isDate($0.date, inSameDayAs: date) }) else {
            return nil
        }
        return Int(point.value.rounded())
    }

    /// The resting delta vs the previous calendar day, nil when either
    /// day has no watch-reported resting point — never a fabricated comparison.
    public static func restingDelta(
        snapshot: RestingHeartRateSnapshot,
        on date: Date,
        calendar: Calendar = .current
    ) -> Int? {
        guard
            let current = restingValue(snapshot: snapshot, on: date, calendar: calendar),
            let previousDay = calendar.date(byAdding: .day, value: -1, to: date),
            let previous = restingValue(snapshot: snapshot, on: previousDay, calendar: calendar) else
        {
            return nil
        }
        return current - previous
    }

    /// The resting-vs-average direction with the ±2 bpm threshold.
    public enum AverageDirection: Equatable, Sendable {
        case lower
        case inLine
        case higher
    }

    /// The direction of `value` against the 30-day `average`: lower when
    /// at least 2 bpm below, higher when at least 2 bpm above, in line
    /// otherwise.
    public static func averageDirection(value: Int, average: Int) -> AverageDirection {
        let delta = value - average
        if delta <= -2 {
            return .lower
        }
        if delta >= 2 {
            return .higher
        }
        return .inLine
    }

    /// The 30-day slope direction with the ±2 bpm threshold.
    public enum SlopeDirection: Equatable, Sendable {
        case down
        case up
        case flat
    }

    /// The direction of the resting trend over the window: the last
    /// point minus the first, down when at least 2 bpm lower, up when at
    /// least 2 bpm higher, flat otherwise. Nil when the window has
    /// fewer than two points.
    public static func slopeDirection(points: [ChartPoint]) -> SlopeDirection? {
        guard points.count >= 2 else { return nil }
        let slope = points[points.count - 1].value - points[0].value
        if slope <= -2 {
            return .down
        }
        if slope >= 2 {
            return .up
        }
        return .flat
    }

    /// The insight-gated slope direction: the trend direction only when
    /// the window has at least 7 days and the slope is at least 2 bpm
    /// in either direction; nil when the insight stays hidden.
    public static func insightSlopeDirection(points: [ChartPoint]) -> SlopeDirection? {
        guard points.count >= 7 else { return nil }
        let slope = points[points.count - 1].value - points[0].value
        guard abs(slope) >= 2 else { return nil }
        return slope < 0 ? .down : .up
    }

    /// The zone of the day's peak value under the given boundaries —
    /// the peak zone naming rule; Presentation maps the zone to its
    /// localized name.
    public static func peakZone(value: Double, boundaries: HeartRateZone.Boundaries) -> HeartRateZone.Zone {
        HeartRateZone.Zone.containing(value, boundaries: boundaries)
    }
}
