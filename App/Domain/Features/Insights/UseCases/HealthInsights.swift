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
public struct HealthInsights: HealthInsightsUseCaseProtocol {
    private let repository: any HealthStatsRepository

    public init(repository: any HealthStatsRepository) {
        self.repository = repository
    }

    public func execute(deviceId: String, now: Date) async -> InsightsSnapshot {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        // 30-day baseline window plus the 7-day comparison window.
        let fetchSince = calendar.date(
            byAdding: .day, value: -InsightData.fetchDaysBack, to: today
        ) ?? today

        let sessions = await repository.sleepSessionTotals(deviceId: deviceId, since: fetchSince)
            .filter { $0.startDate >= fetchSince }
            .sorted { $0.startDate < $1.startDate }
        let hrvPoints = await repository.hrvPoints(deviceId: deviceId, since: fetchSince)
            .filter { $0.timestamp >= fetchSince }
            .sorted { $0.timestamp < $1.timestamp }
        let heartRates = await repository.heartRateHistory(deviceId: deviceId, since: fetchSince)
            .filter { $0.timestamp >= fetchSince }
            .sorted { $0.timestamp < $1.timestamp }
        let activity = await repository.dailyActivityTotals(deviceId: deviceId, since: fetchSince)
            .filter { $0.date >= fetchSince }
            .sorted { $0.date < $1.date }

        let data = InsightData(
            calendar: calendar,
            today: today,
            sessions: sessions,
            hrvPoints: hrvPoints,
            heartRates: heartRates,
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
