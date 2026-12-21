import Foundation

struct DashboardHealthStatsSnapshot: Equatable {
    let lastHeartRate: HeartRatePoint?
    let heartRateHistory: [HeartRatePoint]
    let dailyActivity: [DailyActivityTotal]
}

// sourcery: AutoMockable
@MainActor
protocol DashboardHealthStatsUseCaseProtocol {
    func execute(deviceId: String, now: Date) async -> DashboardHealthStatsSnapshot
}

@MainActor
struct DashboardHealthStats: DashboardHealthStatsUseCaseProtocol {
    private let repository: any HealthStatsRepository

    init(repository: any HealthStatsRepository) {
        self.repository = repository
    }

    func execute(deviceId: String, now: Date) async -> DashboardHealthStatsSnapshot {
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
