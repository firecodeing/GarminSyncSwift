import Foundation

// sourcery: AutoMockable
public protocol ActivityDetailUseCaseProtocol: Sendable {
    func dailyActivityTotals(deviceId: String, since: Date) async -> [DailyActivityTotal]
}

// sourcery: AutoMockable
/// Thin use case over the activity totals query of the activity detail
/// page: the presentation layer never references a repository protocol
/// directly.
public struct ActivityDetailUseCase: ActivityDetailUseCaseProtocol {
    private let repository: any HealthStatsRepository

    public init(repository: any HealthStatsRepository) {
        self.repository = repository
    }

    public func dailyActivityTotals(deviceId: String, since: Date) async -> [DailyActivityTotal] {
        await repository.dailyActivityTotals(deviceId: deviceId, since: since)
    }
}
