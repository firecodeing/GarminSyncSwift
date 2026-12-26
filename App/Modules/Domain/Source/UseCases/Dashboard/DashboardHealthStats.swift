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
///
/// With a cache injected, the snapshot of one (device, day) key is returned
/// until persisted data changes (the shared ``DataVersionStore`` bumps on
/// every write), so repeated screen appearances between syncs cost no
/// database work. The three queries run as one parallel group.
public struct DashboardHealthStats: DashboardHealthStatsUseCaseProtocol {
    private let repository: any HealthStatsRepository
    private let cache: SnapshotCache<DashboardHealthStatsSnapshot>?

    public init(
        repository: any HealthStatsRepository,
        cache: SnapshotCache<DashboardHealthStatsSnapshot>? = nil
    ) {
        self.repository = repository
        self.cache = cache
    }

    public func execute(deviceId: String, now: Date) async -> DashboardHealthStatsSnapshot {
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
    ) async -> DashboardHealthStatsSnapshot {
        let calendar = Calendar.current
        let historySince = now.addingTimeInterval(-24 * 60 * 60)
        let today = calendar.startOfDay(for: now)
        let weekStart = calendar.date(byAdding: .day, value: -6, to: today) ?? today
        async let lastHeartRate = repository.latestHeartRate(deviceId: deviceId)
        async let loadedHistory = repository.heartRateHistory(deviceId: deviceId, since: historySince)
        async let loadedDaily = repository.dailyActivityTotals(deviceId: deviceId, since: weekStart)
        let (latest, history, daily) = await (lastHeartRate, loadedHistory, loadedDaily)
        return DashboardHealthStatsSnapshot(
            lastHeartRate: latest,
            heartRateHistory: history
                .filter { $0.timestamp >= historySince }
                .sorted { $0.timestamp < $1.timestamp },
            dailyActivity: daily
                .filter { $0.date >= weekStart }
                .sorted { $0.date < $1.date }
        )
    }
}
