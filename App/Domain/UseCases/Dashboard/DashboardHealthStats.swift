import Foundation

public struct DashboardHealthStatsSnapshot: Equatable, Sendable {
    public let lastHeartRate: HeartRatePoint?
    public let heartRateHistory: [HeartRatePoint]
    public let dailyActivity: [DailyActivityTotal]
}

// sourcery: AutoMockable
public protocol DashboardHealthStatsUseCaseProtocol: Sendable {
    func execute(deviceId: String, now: Date) async -> DashboardHealthStatsSnapshot
}

/// Not Main-actor-isolated: the aggregation runs on the caller's executor —
/// presentation invokes it from a `Task { @concurrent }` scope so a month of
/// samples is never aggregated on the Main actor.
public struct DashboardHealthStats: DashboardHealthStatsUseCaseProtocol {
    private let repository: any HealthStatsRepository

    public init(repository: any HealthStatsRepository) {
        self.repository = repository
    }

    public func execute(deviceId: String, now: Date) async -> DashboardHealthStatsSnapshot {
        let calendar = Calendar.current
        let historySince = now.addingTimeInterval(-24 * 60 * 60)
        let today = calendar.startOfDay(for: now)
        let weekStart = calendar.date(byAdding: .day, value: -6, to: today) ?? today
        let lastHeartRate = await repository.latestHeartRate(deviceId: deviceId)
        let history = await repository.heartRateHistory(deviceId: deviceId, since: historySince)
            .filter { $0.timestamp >= historySince }
            .sorted { $0.timestamp < $1.timestamp }
        let daily = await repository.dailyActivityTotals(deviceId: deviceId, since: weekStart)
            .filter { $0.date >= weekStart }
            .sorted { $0.date < $1.date }
        return DashboardHealthStatsSnapshot(
            lastHeartRate: lastHeartRate,
            heartRateHistory: history,
            dailyActivity: daily
        )
    }
}
