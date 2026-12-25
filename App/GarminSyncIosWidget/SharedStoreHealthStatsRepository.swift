import Domain
import Foundation
import Persistence
import SQLiteData

/// Widget-local `HealthStatsRepository` over the shared App Group database
/// (A3). Mirrors the query logic of `SyncPersistenceService+HealthStats` and
/// `+Insights` so the widget recomputes readiness through the shared Domain
/// pipeline (`HealthInsights` → `ReadinessComputer`); the R3.3 equivalence
/// test runs both repository implementations against identical fixtures to
/// guard divergence.
///
/// The `DatabaseQueue` is injected so tests can use an in-memory one. The
/// widget only reads: every query runs in a `read` closure and `@Table` rows
/// never leave it.
struct SharedStoreHealthStatsRepository: HealthStatsRepository {
    private let queue: DatabaseQueue

    init(queue: DatabaseQueue) {
        self.queue = queue
    }

    /// The `deviceId` of the device row with the most recent `lastSyncDate`,
    /// or nil when no device row exists (A11 placeholder condition).
    func latestDeviceId() async -> String? {
        (try? await queue.read { db -> String? in
            guard
                let device = try Device.all.fetchAll(db).max(
                    by: { ($0.lastSyncDate ?? .distantPast) < ($1.lastSyncDate ?? .distantPast) }
                ) else { return nil }
            return device.deviceId
        }) ?? nil
    }

    func latestHeartRate(deviceId: String) async -> HeartRatePoint? {
        let samples = fetchSamples(deviceId: deviceId).filter { $0.heartRate != nil }
        guard let latest = samples.max(by: { $0.timestamp < $1.timestamp }) else { return nil }
        guard let heartRate = latest.heartRate else { return nil }
        return HeartRatePoint(timestamp: latest.timestamp, heartRate: heartRate)
    }

    func heartRateHistory(deviceId: String, since: Date) async -> [HeartRatePoint] {
        fetchSamples(deviceId: deviceId)
            .filter { $0.timestamp >= since }
            .sorted { $0.timestamp < $1.timestamp }
            .compactMap { sample in
                guard let heartRate = sample.heartRate else { return nil }
                return HeartRatePoint(timestamp: sample.timestamp, heartRate: heartRate)
            }
    }

    func dailyActivityTotals(deviceId: String, since: Date) async -> [DailyActivityTotal] {
        let calendar = Calendar.current
        var samplesByDay: [Date: [ActivitySample]] = [:]
        for sample in fetchSamples(deviceId: deviceId) where sample.timestamp >= since {
            let day = calendar.startOfDay(for: sample.timestamp)
            samplesByDay[day, default: []].append(sample)
        }
        return samplesByDay.keys.sorted().map { day in
            let samples = samplesByDay[day] ?? []
            // Monitoring samples carry cumulative daily counters, so the day's
            // total is the largest value of the day, not a sum.
            return DailyActivityTotal(
                date: day,
                steps: samples.compactMap(\.steps).max(),
                calories: samples.compactMap(\.calories).max(),
                activeCalories: samples.compactMap(\.activeCalories).max().map { Double($0) },
                moderateMinutes: samples.compactMap(\.moderateActivityMinutes).max(),
                vigorousMinutes: samples.compactMap(\.vigorousActivityMinutes).max(),
                distance: samples.compactMap(\.distance).max(),
                ascent: samples.compactMap(\.ascent).max()
            )
        }
    }

    func sleepSessionTotals(deviceId: String, since: Date) async -> [SleepSessionTotal] {
        fetchRows(SleepSession.self, deviceId: deviceId, deviceIDKeyPath: \.deviceID)
            .filter { $0.startDate >= since }
            .sorted { $0.startDate < $1.startDate }
            .map { session in
                SleepSessionTotal(
                    startDate: session.startDate,
                    endDate: session.endDate,
                    deepMinutes: session.deepDuration / 60,
                    lightMinutes: session.lightDuration / 60,
                    remMinutes: session.remDuration / 60,
                    awakeMinutes: session.awakeDuration / 60,
                    overallScore: session.overallScore
                )
            }
    }

    func hrvPoints(deviceId: String, since: Date) async -> [HrvPoint] {
        fetchRows(HrvSample.self, deviceId: deviceId, deviceIDKeyPath: \.deviceID)
            .filter { $0.timestamp >= since && $0.value != nil }
            .sorted { $0.timestamp < $1.timestamp }
            .compactMap { sample in
                guard let value = sample.value else { return nil }
                return HrvPoint(timestamp: sample.timestamp, value: value)
            }
    }

    /// All persisted samples for the device, or an empty list when the fetch
    /// fails so the widget renders its placeholder rows.
    private func fetchSamples(deviceId: String) -> [ActivitySample] {
        fetchRows(ActivitySample.self, deviceId: deviceId, deviceIDKeyPath: \.deviceID)
    }

    /// Mirrors `SyncPersistenceService.fetchRows`: every row of `type` linked
    /// to the device with the given `deviceId`.
    /// The user's synced daily goals from the watch's goals file, or nil
    /// when none are persisted (mirrors the app's MyDayStatsRepository).
    func latestGoals(deviceId: String) async -> MyDayStatsSnapshot.Goals? {
        let goals = fetchRows(GoalEntry.self, deviceId: deviceId, deviceIDKeyPath: \.deviceID)
            .filter {
                ($0.enabled ?? false)
                    && ($0.recurrence ?? GoalEntry.dailyRecurrenceRawValue) == GoalEntry.dailyRecurrenceRawValue
            }
        let stepsGoal = goals
            .first { $0.type == GoalEntry.stepsTypeRawValue }?.value.map { Int($0) }
        let activeEnergyGoal = goals
            .first { $0.type == GoalEntry.caloriesTypeRawValue }?.value.map { Int($0) }
        guard stepsGoal != nil || activeEnergyGoal != nil else { return nil }
        return MyDayStatsSnapshot.Goals(stepsGoal: stepsGoal, activeEnergyGoal: activeEnergyGoal)
    }

    private func fetchRows<M: Table>(
        _ type: M.Type,
        deviceId: String,
        deviceIDKeyPath: KeyPath<M, Device.ID?>
    ) -> [M] where M.QueryOutput == M {
        (try? queue.read { db in
            guard let rows = try? type.all.fetchAll(db) else { return [] }
            let deviceIDs = (try? Device.all.fetchAll(db))?
                .filter { $0.deviceId == deviceId }
                .map(\.id) ?? []
            return rows.filter { row in
                guard let id = row[keyPath: deviceIDKeyPath] else { return false }
                return deviceIDs.contains(id)
            }
        }) ?? []
    }
}
