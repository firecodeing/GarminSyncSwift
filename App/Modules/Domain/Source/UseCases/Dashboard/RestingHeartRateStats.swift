import Foundation

// sourcery: AutoMockable
public protocol RestingHeartRateUseCaseProtocol: Sendable {
    func execute(deviceId: String, now: Date) async -> RestingHeartRateSnapshot
}

/// Watch-reported resting heart rate: per calendar day, the value the
/// watch reported for that day — the nightly resting value of the day's
/// latest entry carrying one, else the live current-day value of the
/// day's latest entry carrying one. Days without a watch-reported entry
/// yield no point — never a locally derived or fabricated value.
///
/// Not Main-actor-isolated: the aggregation runs on the caller's
/// executor — presentation invokes it from a `Task { @concurrent }`
/// scope so the 30-day series is never aggregated on the Main actor,
/// the same pattern as `DashboardHealthStats`.
public struct RestingHeartRateStats: RestingHeartRateUseCaseProtocol {
    private let myDayStatsRepository: any MyDayStatsRepository

    public init(myDayStatsRepository: any MyDayStatsRepository) {
        self.myDayStatsRepository = myDayStatsRepository
    }

    public func execute(deviceId: String, now: Date) async -> RestingHeartRateSnapshot {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        // The 30-day series covers today-29 ... today; entries are
        // dated by their calendar day, so the fetch starts at the
        // start of the oldest day in the window.
        let fetchStart = calendar.date(byAdding: .day, value: -29, to: today) ?? today
        let entries = await myDayStatsRepository.restingHeartRateEntries(
            deviceId: deviceId,
            since: fetchStart
        )

        var days: [ChartPoint] = []
        for offset in (0..<30).reversed() {
            guard
                let day = calendar.date(byAdding: .day, value: -offset, to: today),
                let bpm = restingBpm(forDay: day, entries: entries, calendar: calendar) else
            {
                continue
            }
            days.append(ChartPoint(date: day, value: Double(bpm)))
        }

        let latest = days.last.map {
            RestingHeartRatePoint(date: $0.date, bpm: Int($0.value.rounded()))
        }
        let thirtyDayAverage: Int?
        if days.isEmpty {
            thirtyDayAverage = nil
        } else {
            let mean = days.reduce(0) { $0 + $1.value } / Double(days.count)
            thirtyDayAverage = Int(mean.rounded())
        }
        return RestingHeartRateSnapshot(
            latest: latest,
            thirtyDayAverage: thirtyDayAverage,
            days: days
        )
    }

    /// The watch-reported resting bpm of one calendar day, or nil when
    /// the day has no watch-reported entry carrying a value.
    private func restingBpm(
        forDay day: Date,
        entries: [MyDayStatsSnapshot.RestingHeartRateEntry],
        calendar: Calendar
    ) -> Int? {
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: day) ?? day
        let dayEntries = entries.filter { $0.date >= day && $0.date < dayEnd }
        // The nightly resting value of the day's latest entry carrying
        // one; entries arrive ascending by date.
        if let nightly = dayEntries.last(where: { $0.restingHeartRate != nil }) {
            return nightly.restingHeartRate
        }
        // Fallback: the live current-day value of the day's latest
        // entry carrying one.
        if let live = dayEntries.last(where: { $0.currentDayRestingHeartRate != nil }) {
            return live.currentDayRestingHeartRate
        }
        return nil
    }
}
