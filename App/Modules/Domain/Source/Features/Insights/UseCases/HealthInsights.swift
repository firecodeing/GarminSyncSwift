import Foundation

// sourcery: AutoMockable
public protocol HealthInsightsUseCaseProtocol: Sendable {
    func execute(deviceId: String, now: Date) async -> InsightsSnapshot
}

/// Not Main-actor-isolated: the 30-day aggregation and the
/// sleep/activity/readiness computers run on the caller's executor —
/// presentation invokes `execute` from a `Task { @concurrent }` scope so
/// opening the Insights tab never aggregates a month of samples on the
/// Main actor.
///
/// With a cache injected, the snapshot of one (device, day) key is
/// returned until persisted data changes (the shared ``DataVersionStore``
/// bumps on every write), so re-opening the Insights tab between syncs
/// costs no database work. The four queries run as one parallel group.
public struct HealthInsights: HealthInsightsUseCaseProtocol {
    private let repository: any HealthStatsRepository
    private let cache: SnapshotCache<InsightsSnapshot>?

    public init(repository: any HealthStatsRepository, cache: SnapshotCache<InsightsSnapshot>? = nil) {
        self.repository = repository
        self.cache = cache
    }

    public func execute(deviceId: String, now: Date) async -> InsightsSnapshot {
        guard let cache else {
            return await Self.compute(repository: repository, deviceId: deviceId, now: now)
        }
        let day = Calendar.current.startOfDay(for: now).timeIntervalSince1970
        return await cache.value(forKey: "\(deviceId)|\(Int(day))") {
            await Self.compute(repository: repository, deviceId: deviceId, now: now)
        }
    }

    private static func compute(
        repository: any HealthStatsRepository,
        deviceId: String,
        now: Date
    ) async -> InsightsSnapshot {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        // 30-day baseline window plus the 7-day comparison window.
        let fetchSince = calendar.date(
            byAdding: .day, value: -InsightData.fetchDaysBack, to: today
        ) ?? today

        async let loadedSessions = repository.sleepSessionTotals(deviceId: deviceId, since: fetchSince)
        async let loadedHrvSummaries = repository.hrvSummaryEntries(deviceId: deviceId, since: fetchSince)
        async let loadedRestingHeartRates = repository.restingHeartRateEntries(
            deviceId: deviceId, since: fetchSince
        )
        async let loadedActivity = repository.dailyActivityTotals(deviceId: deviceId, since: fetchSince)
        let (sessionTotals, hrvSummaryTotals, restingHeartRateTotals, activityTotals) = await (
            loadedSessions, loadedHrvSummaries, loadedRestingHeartRates, loadedActivity
        )

        let sessions = sessionTotals
            .filter { $0.startDate >= fetchSince }
            .sorted { $0.startDate < $1.startDate }
        let watchHrvSummaries = hrvSummaryTotals
            .filter { $0.date >= fetchSince }
            .sorted { $0.date < $1.date }
        let watchRestingHeartRates = restingHeartRateTotals
            .filter { $0.date >= fetchSince }
            .sorted { $0.date < $1.date }
        let activity = activityTotals
            .filter { $0.date >= fetchSince }
            .sorted { $0.date < $1.date }

        let data = InsightData(
            calendar: calendar,
            today: today,
            sessions: sessions,
            watchHrvSummaries: watchHrvSummaries,
            watchRestingHeartRates: watchRestingHeartRates,
            activity: activity
        )
        let sleep = SleepInsightComputer(data: data)
        let activityInsights = ActivityInsightComputer(data: data)
        let readiness = ReadinessComputer(data: data)

        let baselineDays = data.baselineDaysWithData
        let baselineComplete = baselineDays >= InsightData.baselineCompleteDays
        let trainingLoad = activityInsights.trainingLoad()
        return InsightsSnapshot(
            readiness: readiness.readiness(
                baselineComplete: baselineComplete, trainingLoad: trainingLoad
            ),
            baselineDays: baselineDays,
            baselineTargetDays: InsightData.baselineCompleteDays,
            baselineComplete: baselineComplete,
            deepSleepDebt: sleep.deepSleepDebt(),
            sleepPerformance: sleep.sleepPerformance(),
            remTrend: sleep.remTrend(),
            sleepRegularity: sleep.sleepRegularity(),
            trainingLoad: trainingLoad,
            intensityDistribution: activityInsights.intensityDistribution(),
            recoveryGap: activityInsights.recoveryGap(),
            consistency: activityInsights.consistency(),
            weeklyStructure: activityInsights.weeklyStructure(),
            deepSleepNights: sleep.deepSleepNights,
            remNights: sleep.remNights,
            workloadDays: activityInsights.workloadDays,
            intensityDays: activityInsights.intensityDays,
            nocturnalHrv: activityInsights.nocturnalHrv
        )
    }
}
