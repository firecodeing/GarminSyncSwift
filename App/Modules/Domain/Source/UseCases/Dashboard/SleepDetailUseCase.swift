import Foundation

// sourcery: AutoMockable
public protocol SleepDetailUseCaseProtocol: Sendable {
    func recentSleepSessions(deviceId: String, since: Date) async -> [MyDayStatsSnapshot.SleepSession]
    func latestSleepAssessment(deviceId: String) async -> MyDayStatsSnapshot.SleepAssessment?
    func sleepStageEvents(
        deviceId: String,
        session: MyDayStatsSnapshot.SleepSession
    ) async -> [MyDayStatsSnapshot.SleepStageEvent]
    /// The night of `day`: the session in progress at the day's midnight
    /// (started the previous evening); the latest-starting session
    /// wins. No spanning session means no night — never a fabricated
    /// one.
    func selectNight(
        at day: Date,
        in sessions: [MyDayStatsSnapshot.SleepSession]
    ) -> MyDayStatsSnapshot.SleepSession?
    /// S4 sleep regularity over the loaded sessions (plan section 4.2):
    /// population std dev of sleep start times over the trailing 14
    /// nights ending `today`, requiring at least 10 nights and a
    /// spread of at least 90 minutes.
    func sleepRegularity(
        sessionStartDates: [Date],
        calendar: Calendar,
        today: Date
    ) -> SleepRegularityResult?
}

// sourcery: AutoMockable
/// Thin use case over the sleep history queries of the sleep detail page:
/// the presentation layer never references a repository protocol directly.
public struct SleepDetailUseCase: SleepDetailUseCaseProtocol {
    private let repository: any MyDayStatsRepository

    public init(repository: any MyDayStatsRepository) {
        self.repository = repository
    }

    public func recentSleepSessions(deviceId: String, since: Date) async -> [MyDayStatsSnapshot.SleepSession] {
        await repository.recentSleepSessions(deviceId: deviceId, since: since)
    }

    public func latestSleepAssessment(deviceId: String) async -> MyDayStatsSnapshot.SleepAssessment? {
        await repository.latestSleepAssessment(deviceId: deviceId)
    }

    public func sleepStageEvents(
        deviceId: String,
        session: MyDayStatsSnapshot.SleepSession
    ) async -> [MyDayStatsSnapshot.SleepStageEvent] {
        await repository.sleepStageEvents(deviceId: deviceId, session: session)
    }

    public func selectNight(
        at day: Date,
        in sessions: [MyDayStatsSnapshot.SleepSession]
    ) -> MyDayStatsSnapshot.SleepSession? {
        sessions.filter { session in
            session.startDate < day && (session.endDate == nil || (session.endDate ?? Date()) > day)
        }.max { $0.startDate < $1.startDate }
    }

    public func sleepRegularity(
        sessionStartDates: [Date],
        calendar: Calendar,
        today: Date
    ) -> SleepRegularityResult? {
        SleepInsightComputer.regularity(
            sessionStartDates: sessionStartDates,
            calendar: calendar,
            today: today
        )
    }
}
