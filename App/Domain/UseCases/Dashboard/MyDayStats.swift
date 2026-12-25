import Foundation

// sourcery: AutoMockable
public protocol MyDayStatsUseCaseProtocol: Sendable {
    func execute(deviceId: String, now: Date) async -> MyDayStatsSnapshot
}

/// Not Main-actor-isolated: the mapping runs on the caller's executor —
/// presentation invokes it from a `Task { @concurrent }` scope so the My Day
/// mapping never runs on the Main actor.
public struct MyDayStats: MyDayStatsUseCaseProtocol {
    private let repository: any MyDayStatsRepository

    public init(repository: any MyDayStatsRepository) {
        self.repository = repository
    }

    public func execute(deviceId: String, now: Date) async -> MyDayStatsSnapshot {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        // Date-navigation range for the Stress detail and the HRV trend.
        let navigationStart = calendar.date(byAdding: .day, value: -29, to: today) ?? today
        // History range for the Sleep WEEK/MONTH/6M stacked bars.
        let historyStart = calendar.date(byAdding: .month, value: -6, to: today) ?? today

        let lastSyncDate = await repository.lastSyncDate(deviceId: deviceId)
        let session = await repository.latestSleepSession(deviceId: deviceId)
        let assessment = await repository.latestSleepAssessment(deviceId: deviceId)
        var stageEvents: [MyDayStatsSnapshot.SleepStageEvent] = []
        if let session {
            stageEvents = await repository.sleepStageEvents(deviceId: deviceId, session: session)
        }
        let recentSessions = await repository.recentSleepSessions(deviceId: deviceId, since: historyStart)
        // S4 sleep regularity (plan section 4.2), reusing the
        // SleepInsightComputer computation over the loaded sessions.
        let sleepRegularity = SleepInsightComputer.regularity(
            sessionStartDates: recentSessions.map(\.startDate),
            calendar: calendar,
            today: today
        )
        let bodyBatterySamples = await repository.bodyBatterySamples(deviceId: deviceId, since: today)
        let stressSamples = await repository.stressSamples(deviceId: deviceId, from: navigationStart, to: now)
        let markers = await repository.activityMarkers(deviceId: deviceId, from: navigationStart, to: now)
        let hrvSummary = await repository.latestHrvSummary(deviceId: deviceId)
        let hrvSamples = await repository.hrvSamples(deviceId: deviceId, since: navigationStart)
        let goals = await repository.latestGoals(deviceId: deviceId)

        return MyDayStatsSnapshot(
            lastSyncDate: lastSyncDate,
            sleep: MyDayStatsSnapshot.SleepStats(
                session: session,
                assessment: assessment,
                stageEvents: stageEvents,
                recentSessions: recentSessions,
                sleepRegularity: sleepRegularity
            ),
            bodyBattery: MyDayStatsSnapshot.BodyBatteryStats(
                currentLevel: bodyBatterySamples.last?.level,
                samples: bodyBatterySamples
            ),
            stress: MyDayStatsSnapshot.StressStats(
                averageScore: averageScore(of: stressSamples, since: today),
                samples: stressSamples,
                markers: markers
            ),
            hrv: MyDayStatsSnapshot.HrvStats(summary: hrvSummary, samples: hrvSamples),
            goals: goals
        )
    }

    /// Average of the stress samples at or after `since`, rounded, or nil
    /// when there are none.
    private func averageScore(
        of samples: [MyDayStatsSnapshot.StressPoint],
        since: Date
    ) -> Int? {
        let todaySamples = samples.filter { $0.timestamp >= since }
        guard !todaySamples.isEmpty else { return nil }
        let sum = todaySamples.reduce(0) { $0 + $1.value }
        return Int((Double(sum) / Double(todaySamples.count)).rounded())
    }
}
