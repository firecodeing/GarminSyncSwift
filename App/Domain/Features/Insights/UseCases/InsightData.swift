import Foundation

/// Fetched on-device data plus derived night/day attribution, calendar
/// windows, and shared quantities used by the insight computers.
/// Pure data holder — no insight rules live here.
public struct InsightData {
    /// Days fetched back from today: the 30-night baseline plus the
    /// 7-night comparison window.
    public static let fetchDaysBack = 36
    /// Days with both a sleep session and an activity total required for a
    /// complete baseline (and thus for the readiness score).
    public static let baselineCompleteDays = 14

    public let calendar: Calendar
    public let today: Date
    public let sessions: [SleepSessionTotal]
    public let hrvPoints: [HrvPoint]
    public let heartRates: [HeartRatePoint]
    public let activity: [DailyActivityTotal]

    // MARK: - Night and day attribution

    /// Nights keyed by the calendar day of the session start; when several
    /// sessions share a night, the latest-starting one wins.
    public var nights: [Date: SleepSessionTotal] {
        var result: [Date: SleepSessionTotal] = [:]
        for session in sessions {
            result[calendar.startOfDay(for: session.startDate)] = session
        }
        return result
    }

    /// Activity totals keyed by calendar day.
    public var activityByDay: [Date: DailyActivityTotal] {
        var result: [Date: DailyActivityTotal] = [:]
        for total in activity {
            result[calendar.startOfDay(for: total.date)] = total
        }
        return result
    }

    /// The night (keyed by the calendar day of the session's start) whose
    /// session covers `timestamp`: from the recorded time-to-bed to the
    /// recorded wake time, both taken from the data — never a fixed clock
    /// window (user amendment: "sleep math should be done from time to
    /// bed to the next morning, get both from the data"). Nil when no
    /// session covers the timestamp.
    public func nightCovering(_ timestamp: Date) -> Date? {
        for session in sessions {
            guard
                let end = session.endDate,
                session.startDate <= timestamp, timestamp <= end else
            {
                continue
            }
            return calendar.startOfDay(for: session.startDate)
        }
        return nil
    }

    /// Median nocturnal HRV per night, over the samples inside each
    /// night's session window (time-to-bed to wake time).
    public var nightlyHrv: [Date: Double] {
        var samplesByNight: [Date: [Double]] = [:]
        for point in hrvPoints {
            guard let night = nightCovering(point.timestamp) else { continue }
            samplesByNight[night, default: []].append(point.value)
        }
        return samplesByNight.mapValues { InsightStatistics.median($0) ?? 0 }
    }

    /// Lowest 30-minute rolling average of overnight heart rate per
    /// night, over the samples inside each night's session window.
    /// Requires at least two samples in the window.
    public var nightlyRhr: [Date: Double] {
        var samplesByNight: [Date: [HeartRatePoint]] = [:]
        for point in heartRates {
            guard let night = nightCovering(point.timestamp) else { continue }
            samplesByNight[night, default: []].append(point)
        }
        var result: [Date: Double] = [:]
        for (night, samples) in samplesByNight where samples.count >= 2 {
            let sorted = samples.sorted { $0.timestamp < $1.timestamp }
            var lowest = Double.infinity
            for index in sorted.indices {
                let start = sorted[index].timestamp
                let windowEnd = start.addingTimeInterval(30 * 60)
                let window = sorted[index...].prefix { $0.timestamp < windowEnd }
                let average = window.reduce(0) { $0 + Double($1.heartRate) } / Double(window.count)
                lowest = min(lowest, average)
            }
            result[night] = lowest
        }
        return result
    }

    // MARK: - Windows

    /// The `count` trailing calendar days ending today, oldest first.
    public func trailingDays(_ count: Int) -> [Date] {
        (0..<count).map { offset in
            calendar.date(byAdding: .day, value: offset - (count - 1), to: today) ?? today
        }
    }

    /// The `count` calendar days preceding `day`.
    public func precedingDays(_ count: Int, before day: Date) -> [Date] {
        (1...count).map { offset in
            calendar.date(byAdding: .day, value: -offset, to: day) ?? day
        }
    }

    /// The 30-day baseline window preceding the 7-day comparison window.
    public var baselineWindow: [Date] {
        Array(trailingDays(Self.fetchDaysBack + 1).dropLast(7))
    }

    // MARK: - Shared quantities

    /// Workload of a day: moderate minutes plus twice the vigorous minutes.
    /// Nil when the day has no minute data at all.
    public func workload(of total: DailyActivityTotal) -> Double? {
        guard total.moderateMinutes != nil || total.vigorousMinutes != nil else { return nil }
        return Double(total.moderateMinutes ?? 0) + 2 * Double(total.vigorousMinutes ?? 0)
    }

    /// Hard-training day: vigorous minutes above 30 or active calories
    /// above 500.
    public func isHardDay(_ total: DailyActivityTotal) -> Bool {
        (total.vigorousMinutes ?? 0) > 30 || (total.activeCalories ?? 0) > 500
    }

    /// Trailing days (max 30) having both a sleep session and an activity
    /// total; the baseline progress numerator.
    public var baselineDaysWithData: Int {
        trailingDays(30).filter { day in
            nights[day] != nil && activityByDay[day] != nil
        }.count
    }

    /// Suppressed nights in the trailing 7 days: nocturnal HRV median more
    /// than 10% below the 30-night baseline median, falling 24–48h (one to
    /// two calendar days) after a hard-training day.
    public func suppressedNights(baselineHrv: Double) -> [Date] {
        trailingDays(7).filter { night in
            guard let hrv = nightlyHrv[night], hrv < baselineHrv * 0.9 else { return false }
            for offset in 1...2 {
                guard
                    let hardDay = calendar.date(byAdding: .day, value: -offset, to: night),
                    let total = activityByDay[hardDay], isHardDay(total) else { continue }
                return true
            }
            return false
        }
    }
}
