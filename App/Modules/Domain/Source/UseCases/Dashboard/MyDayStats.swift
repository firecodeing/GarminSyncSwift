import Foundation

// sourcery: AutoMockable
public protocol MyDayStatsUseCaseProtocol: Sendable {
    func execute(deviceId: String, now: Date) async -> MyDayStatsSnapshot
}

/// Not Main-actor-isolated: the mapping runs on the caller's executor —
/// presentation invokes it from a `Task { @concurrent }` scope so the My Day
/// mapping never runs on the Main actor.
///
/// With a cache injected, the snapshot of one (device, day) key is returned
/// until persisted data changes (the shared ``DataVersionStore`` bumps on
/// every write), so repeated screen appearances between syncs cost no
/// database work. The independent repository fetches run as one parallel
/// group instead of twelve sequential round-trips.
public struct MyDayStats: MyDayStatsUseCaseProtocol {
    private let repository: any MyDayStatsRepository
    private let cache: SnapshotCache<MyDayStatsSnapshot>?

    public init(
        repository: any MyDayStatsRepository,
        cache: SnapshotCache<MyDayStatsSnapshot>? = nil
    ) {
        self.repository = repository
        self.cache = cache
    }

    public func execute(deviceId: String, now: Date) async -> MyDayStatsSnapshot {
        guard let cache else {
            return await Self.compute(repository: repository, deviceId: deviceId, now: now)
        }
        let day = Calendar.current.startOfDay(for: now).timeIntervalSince1970
        return await cache.value(forKey: "\(deviceId)|\(Int(day))") {
            await Self.compute(repository: repository, deviceId: deviceId, now: now)
        }
    }

    /// The snapshot computation: the independent queries run as one
    /// parallel group, the stage events follow their session.
    private static func compute(
        repository: any MyDayStatsRepository,
        deviceId: String,
        now: Date
    ) async -> MyDayStatsSnapshot {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        // Date-navigation range for the Stress detail and the HRV trend.
        let navigationStart = calendar.date(byAdding: .day, value: -29, to: today) ?? today
        // History range for the Sleep WEEK/MONTH/6M stacked bars.
        let historyStart = calendar.date(byAdding: .month, value: -6, to: today) ?? today

        async let lastSyncDate = repository.lastSyncDate(deviceId: deviceId)
        async let session = repository.latestSleepSession(deviceId: deviceId)
        async let assessment = repository.latestSleepAssessment(deviceId: deviceId)
        async let recentSessions = repository.recentSleepSessions(deviceId: deviceId, since: historyStart)
        async let bodyBatterySamples = repository.bodyBatterySamples(deviceId: deviceId, since: today)
        async let stressSamples = repository.stressSamples(deviceId: deviceId, from: navigationStart, to: now)
        async let markers = repository.activityMarkers(deviceId: deviceId, from: navigationStart, to: now)
        async let hrvSummary = repository.latestHrvSummary(deviceId: deviceId)
        async let hrvSamples = repository.hrvSamples(deviceId: deviceId, since: navigationStart)
        async let goals = repository.latestGoals(deviceId: deviceId)
        async let vo2Max = repository.latestVo2Max(deviceId: deviceId)

        let (
            syncDate,
            sleepSession,
            sleepAssessment,
            sessions,
            batterySamples,
            samples,
            activityMarkers,
            summary,
            hrvSampleValues,
            userGoals,
            vo2MaxEntry
        ) = await (
            lastSyncDate, session, assessment, recentSessions, bodyBatterySamples,
            stressSamples, markers, hrvSummary, hrvSamples, goals, vo2Max
        )
        var stageEvents: [MyDayStatsSnapshot.SleepStageEvent] = []
        if let sleepSession {
            stageEvents = await repository.sleepStageEvents(deviceId: deviceId, session: sleepSession)
        }
        // S4 sleep regularity (plan section 4.2), reusing the
        // SleepInsightComputer computation over the loaded sessions.
        let sleepRegularity = SleepInsightComputer.regularity(
            sessionStartDates: sessions.map(\.startDate),
            calendar: calendar,
            today: today
        )

        return MyDayStatsSnapshot(
            lastSyncDate: syncDate,
            sleep: MyDayStatsSnapshot.SleepStats(
                session: sleepSession,
                assessment: sleepAssessment,
                stageEvents: stageEvents,
                recentSessions: sessions,
                sleepRegularity: sleepRegularity
            ),
            bodyBattery: MyDayStatsSnapshot.BodyBatteryStats(
                currentLevel: batterySamples.last?.level,
                samples: batterySamples
            ),
            stress: MyDayStatsSnapshot.StressStats(
                averageScore: averageScore(of: samples, since: today),
                samples: samples,
                markers: activityMarkers
            ),
            hrv: MyDayStatsSnapshot.HrvStats(summary: summary, samples: hrvSampleValues),
            vo2Max: vo2MaxEntry,
            goals: userGoals
        )
    }

    /// Average of the stress samples at or after `since`, rounded, or nil
    /// when there are none.
    private static func averageScore(
        of samples: [MyDayStatsSnapshot.StressPoint],
        since: Date
    ) -> Int? {
        let todaySamples = samples.filter { $0.timestamp >= since }
        guard !todaySamples.isEmpty else { return nil }
        let sum = todaySamples.reduce(0) { $0 + $1.value }
        return Int((Double(sum) / Double(todaySamples.count)).rounded())
    }
}
