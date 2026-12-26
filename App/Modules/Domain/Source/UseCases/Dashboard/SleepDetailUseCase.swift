import Foundation

// sourcery: AutoMockable
public protocol SleepDetailUseCaseProtocol: Sendable {
    func recentSleepSessions(deviceId: String, since: Date) async -> [MyDayStatsSnapshot.SleepSession]
    func latestSleepAssessment(deviceId: String) async -> MyDayStatsSnapshot.SleepAssessment?
    func sleepStageEvents(
        deviceId: String,
        session: MyDayStatsSnapshot.SleepSession
    ) async -> [MyDayStatsSnapshot.SleepStageEvent]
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
}
