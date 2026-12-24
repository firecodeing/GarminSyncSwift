import Foundation

// sourcery: AutoMockable
public protocol RestingHeartRateUseCaseProtocol: Sendable {
    func execute(deviceId: String, now: Date) async -> RestingHeartRateSnapshot
}

/// Derived resting heart rate (plan section 4.1, assumption A4): per
/// calendar day, resting bpm = mean of HR samples inside that night's
/// sleep-session window when one exists, else the day's minimum
/// hourly-bucket mean. Days with no samples yield no point — never a
/// fabricated value.
///
/// Not Main-actor-isolated: the aggregation runs on the caller's
/// executor — presentation invokes it from a `Task { @concurrent }`
/// scope so the 30-day series is never aggregated on the Main actor,
/// the same pattern as `DashboardHealthStats`.
public struct RestingHeartRateStats: RestingHeartRateUseCaseProtocol {
    private let healthStatsRepository: any HealthStatsRepository
    private let myDayStatsRepository: any MyDayStatsRepository

    public init(
        healthStatsRepository: any HealthStatsRepository,
        myDayStatsRepository: any MyDayStatsRepository
    ) {
        self.healthStatsRepository = healthStatsRepository
        self.myDayStatsRepository = myDayStatsRepository
    }

    public func execute(deviceId: String, now: Date) async -> RestingHeartRateSnapshot {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        // The 30-day series covers today-29 ... today; the night session
        // of the first day started the evening before, so both
        // repositories are queried from today-30.
        let fetchStart = calendar.date(byAdding: .day, value: -30, to: today) ?? today
        let heartRates = await healthStatsRepository.heartRateHistory(deviceId: deviceId, since: fetchStart)
            .filter { $0.timestamp >= fetchStart }
        let sessions = await myDayStatsRepository.recentSleepSessions(deviceId: deviceId, since: fetchStart)

        var days: [ChartPoint] = []
        for offset in (0..<30).reversed() {
            guard
                let day = calendar.date(byAdding: .day, value: -offset, to: today),
                let bpm = restingBpm(
                    forDay: day,
                    heartRates: heartRates,
                    sessions: sessions,
                    calendar: calendar,
                    now: now
                ) else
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

    /// The derived resting bpm of one calendar day, or nil when the day
    /// has no heart-rate samples.
    private func restingBpm(
        forDay day: Date,
        heartRates: [HeartRatePoint],
        sessions: [MyDayStatsSnapshot.SleepSession],
        calendar: Calendar,
        now: Date
    ) -> Int? {
        // The night session of the day: the session in progress at the
        // day's midnight (started the previous evening).
        let nightSession = sessions
            .filter { $0.startDate < day && ($0.endDate == nil || ($0.endDate ?? now) > day) }
            .max { $0.startDate < $1.startDate }
        if let session = nightSession {
            let windowEnd = session.endDate ?? now
            let windowSamples = heartRates.filter {
                $0.timestamp >= session.startDate && $0.timestamp <= windowEnd
            }
            if !windowSamples.isEmpty {
                let mean = windowSamples.reduce(0) { $0 + Double($1.heartRate) }
                    / Double(windowSamples.count)
                return Int(mean.rounded())
            }
        }
        // Fallback: the day's minimum hourly-bucket mean.
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: day) ?? day
        let daySamples = heartRates.filter { $0.timestamp >= day && $0.timestamp < dayEnd }
        guard !daySamples.isEmpty else {
            return nil
        }
        var bucketSums: [Int: (sum: Int, count: Int)] = [:]
        for sample in daySamples {
            let hour = calendar.component(.hour, from: sample.timestamp)
            var bucket = bucketSums[hour] ?? (0, 0)
            bucket.sum += sample.heartRate
            bucket.count += 1
            bucketSums[hour] = bucket
        }
        let minimumMean = bucketSums.values.map { Double($0.sum) / Double($0.count) }.min() ?? 0
        return Int(minimumMean.rounded())
    }
}
