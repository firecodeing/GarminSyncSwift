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
        guard let uuid = deviceUUID(deviceId: deviceId) else { return nil }
        guard
            let sample = fetchRows(
                ActivitySample
                    .where { $0.deviceID.eq(uuid) && #sql("\($0.heartRate) IS NOT NULL") }
                    .order { $0.timestamp.desc() }
                    .limit(1)
            ).first else { return nil }
        guard let heartRate = sample.heartRate else { return nil }
        return HeartRatePoint(timestamp: sample.timestamp, heartRate: heartRate)
    }

    func heartRateHistory(deviceId: String, since: Date) async -> [HeartRatePoint] {
        guard let uuid = deviceUUID(deviceId: deviceId) else { return [] }
        return fetchRows(
            ActivitySample
                .where { $0.deviceID.eq(uuid) && $0.timestamp >= since }
                .order { $0.timestamp.asc() }
        ).compactMap { sample in
            guard let heartRate = sample.heartRate else { return nil }
            return HeartRatePoint(timestamp: sample.timestamp, heartRate: heartRate)
        }
    }

    func activitySampleHistory(deviceId: String, since: Date) async -> [ActivitySamplePoint] {
        guard let uuid = deviceUUID(deviceId: deviceId) else { return [] }
        let rows = fetchRows(
            ActivitySample
                .where { $0.deviceID.eq(uuid) && $0.timestamp >= since }
                .order { $0.timestamp.asc() }
        )
        // Mirrors the app repository's read-time GB-style construction:
        // same-timestamp rows are merged by summing the additive fields.
        var rowsByTimestamp: [Date: [ActivitySample]] = [:]
        for row in rows {
            rowsByTimestamp[row.timestamp, default: []].append(row)
        }
        return rowsByTimestamp.keys.sorted().map { timestamp in
            let group = rowsByTimestamp[timestamp] ?? []
            return ActivitySamplePoint(
                timestamp: timestamp,
                steps: sumValues(group.compactMap(\.steps)),
                calories: sumValues(group.compactMap(\.calories)),
                activeCalories: sumValues(group.compactMap(\.activeCalories)),
                moderateMinutes: sumValues(group.compactMap(\.moderateActivityMinutes)),
                vigorousMinutes: sumValues(group.compactMap(\.vigorousActivityMinutes)),
                distance: sumValues(group.compactMap(\.distance)),
                ascent: sumValues(group.compactMap(\.ascent))
            )
        }
    }

    func dailyActivityTotals(deviceId: String, since: Date) async -> [DailyActivityTotal] {
        guard let uuid = deviceUUID(deviceId: deviceId) else { return [] }
        let calendar = Calendar.current
        var samplesByDay: [Date: [ActivitySample]] = [:]
        for sample in fetchRows(
            ActivitySample.where { $0.deviceID.eq(uuid) && $0.timestamp >= since }
        ) {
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
        guard let uuid = deviceUUID(deviceId: deviceId) else { return [] }
        return fetchRows(
            SleepSession.where { $0.deviceID.eq(uuid) && $0.startDate >= since }
                .order { $0.startDate.asc() }
        ).map { session in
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
        guard let uuid = deviceUUID(deviceId: deviceId) else { return [] }
        return fetchRows(
            HrvSample.where { $0.deviceID.eq(uuid) && $0.timestamp >= since }
                .order { $0.timestamp.asc() }
        ).map { sample in
            HrvPoint(timestamp: sample.timestamp, value: sample.value)
        }
    }

    /// The user's synced daily goals from the watch's goals file, or nil
    /// when none are persisted (mirrors the app's MyDayStatsRepository).
    func latestGoals(deviceId: String) async -> MyDayStatsSnapshot.Goals? {
        guard let uuid = deviceUUID(deviceId: deviceId) else { return nil }
        // Enabled daily goals only: a disabled or weekly goal never drives
        // the dashboard's daily gauges.
        let goals = fetchRows(GoalEntry.where { $0.deviceID.eq(uuid) })
            .filter {
                ($0.enabled ?? false)
                    && ($0.recurrence ?? GoalEntry.dailyRecurrenceRawValue) == GoalEntry.dailyRecurrenceRawValue
            }
        let stepsGoal = goals
            .first { $0.type == .steps }?.value.map { Int($0) }
        let activeEnergyGoal = goals
            .first { $0.type == .calories }?.value.map { Int($0) }
        guard stepsGoal != nil || activeEnergyGoal != nil else { return nil }
        return MyDayStatsSnapshot.Goals(stepsGoal: stepsGoal, activeEnergyGoal: activeEnergyGoal)
    }

    /// Sums per-interval values, yielding `nil` when the timestamp group
    /// has no value for the field.
    private func sumValues<T: Numeric>(_ values: [T]) -> T? {
        values.isEmpty ? nil : values.reduce(.zero, +)
    }

    /// The UUID of the device row with the given `deviceId`, resolved with a
    /// single typed lookup: `devices.deviceId` is UNIQUE (D3), so at most
    /// one row matches. Mirrors the app repository's helper.
    private func deviceUUID(deviceId: String) -> Device.ID? {
        (try? queue.read { db in
            try Device.where { $0.deviceId.eq(deviceId) }.limit(1).fetchOne(db)?.id
        }) ?? nil
    }

    /// Mirrors the app repository's typed fetch: every row of the query, or
    /// an empty list when the fetch fails so the widget renders its
    /// placeholder rows. The query carries its filters in SQL, so only
    /// matching rows are decoded.
    private func fetchRows<Q: SelectStatement>(_ query: Q) -> [Q.From.QueryOutput]
        where Q.QueryValue == (), Q.Joins == ()
    {
        (try? queue.read { db in try query.fetchAll(db) }) ?? []
    }
}
