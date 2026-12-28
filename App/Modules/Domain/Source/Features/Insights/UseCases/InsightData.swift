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
    /// Watch-reported HRV summary entries, ascending by date.
    public let watchHrvSummaries: [HrvSummaryPoint]
    /// Watch-reported resting heart-rate entries, ascending by date.
    public let watchRestingHeartRates: [MyDayStatsSnapshot.RestingHeartRateEntry]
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

    /// The night (keyed by the calendar day of the session's start) a
    /// watch entry dated on calendar day D belongs to: the latest-starting
    /// sleep session that started before the entry timestamp and whose
    /// window reaches into day D (endDate at or after the start of day D,
    /// computed through Calendar so DST stays safe). Watch entries are
    /// dated by their morning FIT timestamp, which can fall after the
    /// recorded wake time — the mapping is therefore day-level, not
    /// timestamp coverage. Sessions without an end date never qualify.
    /// Nil when no session qualifies.
    public func nightForWatchEntry(_ entryDate: Date) -> Date? {
        let entryDay = calendar.startOfDay(for: entryDate)
        var latest: SleepSessionTotal?
        for session in sessions {
            guard let end = session.endDate else { continue }
            guard session.startDate < entryDate, end >= entryDay else { continue }
            if let current = latest, current.startDate >= session.startDate { continue }
            latest = session
        }
        guard let session = latest else { return nil }
        return calendar.startOfDay(for: session.startDate)
    }

    /// Watch-reported nightly HRV per night, keyed by the session-start
    /// day: the `lastNightAverage` of the latest summary entry attributed
    /// to each night (inputs ascend by date, so later entries overwrite
    /// earlier ones). Nights without an attributable summary carry no
    /// value.
    public var nightlyHrv: [Date: Double] {
        var result: [Date: Double] = [:]
        for summary in watchHrvSummaries {
            guard let value = summary.lastNightAverage else { continue }
            guard let night = nightForWatchEntry(summary.date) else { continue }
            result[night] = value
        }
        return result
    }

    /// Watch-reported nightly resting heart rate per night, keyed by the
    /// session-start day: the `restingHeartRate` of the latest entry
    /// attributed to each night. `currentDayRestingHeartRate` never
    /// contributes. Nights without an attributable entry carry no value.
    public var nightlyRhr: [Date: Double] {
        var result: [Date: Double] = [:]
        for entry in watchRestingHeartRates {
            guard let value = entry.restingHeartRate else { continue }
            guard let night = nightForWatchEntry(entry.date) else { continue }
            result[night] = Double(value)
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

    /// Suppressed nights in the trailing 7 days: watch-reported nightly
    /// HRV more than 10% below the 30-night baseline median, falling 24–48h
    /// (one to two calendar days) after a hard-training day.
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
