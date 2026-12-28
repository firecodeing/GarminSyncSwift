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
        // Identical union to the app repository: monitoring samples
        // (`activity_samples`) and per-second workout records
        // (`activity_records`), each contributing its newest reading; the
        // newer of the two winners is the latest heart rate.
        let samplePoint = fetchPoint(
            ActivitySample
                .where { $0.deviceID.eq(uuid) && #sql("\($0.heartRate) IS NOT NULL") }
                .order { $0.timestamp.desc() }
                .limit(1)
                .select { ($0.timestamp, $0.heartRate) }
        )
        let recordPoint = fetchPoint(
            ActivityRecord
                .where { $0.deviceID.eq(uuid) && #sql("\($0.heartRate) IS NOT NULL") }
                .order { $0.timestamp.desc() }
                .limit(1)
                .select { ($0.timestamp, $0.heartRate) }
        )
        guard
            let newest = [samplePoint, recordPoint].compactMap({ $0 }).max(by: { $0.0 < $1.0 }),
            let heartRate = newest.1 else { return nil }
        return HeartRatePoint(timestamp: newest.0, heartRate: heartRate)
    }

    func heartRateHistory(deviceId: String, since: Date) async -> [HeartRatePoint] {
        guard let uuid = deviceUUID(deviceId: deviceId) else { return [] }
        // Identical union to the app repository: monitoring samples
        // (`activity_samples`) and per-second workout records
        // (`activity_records`). Both are per-interval quantities, so they
        // compose into one time-ordered series; the `since` filter applies
        // per source on its own `timestamp` column.
        let samplePoints = fetchPoints(
            ActivitySample
                .where {
                    $0.deviceID.eq(uuid) && $0.timestamp >= since
                        && #sql("\($0.heartRate) IS NOT NULL")
                }
                .select { ($0.timestamp, $0.heartRate) }
        )
        let recordPoints = fetchPoints(
            ActivityRecord
                .where {
                    $0.deviceID.eq(uuid) && $0.timestamp >= since
                        && #sql("\($0.heartRate) IS NOT NULL")
                }
                .select { ($0.timestamp, $0.heartRate) }
        )
        return (samplePoints + recordPoints)
            .compactMap { timestamp, heartRate in
                guard let heartRate else { return nil }
                return HeartRatePoint(timestamp: timestamp, heartRate: heartRate)
            }
            .sorted { $0.timestamp < $1.timestamp }
    }

    func dailyActivityTotals(deviceId: String, since: Date) async -> [DailyActivityTotal] {
        guard let uuid = deviceUUID(deviceId: deviceId) else { return [] }
        // Identical derivation to the app repository: the raw cumulative
        // rows go through the ONE shared Domain derivation (max of the
        // day's derived values per metric), so widget and app can never
        // diverge.
        let records = rawSamples(
            fetchRows(
                ActivitySample.where { $0.deviceID.eq(uuid) && $0.timestamp >= since }
                    .order { $0.timestamp.asc() }
            )
        )
        return MonitoringDerivation.dailyTotals(from: records)
    }

    func activitySampleHistory(deviceId: String, since: Date) async -> [ActivitySamplePoint] {
        guard let uuid = deviceUUID(deviceId: deviceId) else { return [] }
        let records = rawSamples(
            fetchRows(
                ActivitySample.where { $0.deviceID.eq(uuid) && $0.timestamp >= since }
                    .order { $0.timestamp.asc() }
            )
        )
        return MonitoringDerivation.derivePoints(from: records)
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

    func hrvSummaryEntries(deviceId: String, since: Date) async -> [HrvSummaryPoint] {
        guard let uuid = deviceUUID(deviceId: deviceId) else { return [] }
        return fetchRows(
            HrvSummaryEntry.where { $0.deviceID.eq(uuid) && $0.date >= since }
                .order { $0.date.asc() }
        ).map { entry in
            HrvSummaryPoint(date: entry.date, lastNightAverage: entry.lastNightAverage)
        }
    }

    func restingHeartRateEntries(deviceId: String, since: Date) async -> [MyDayStatsSnapshot.RestingHeartRateEntry] {
        guard let uuid = deviceUUID(deviceId: deviceId) else { return [] }
        return fetchRows(
            RestingHeartRateEntry
                .where { $0.deviceID.eq(uuid) && $0.date >= since }
                .order { $0.date.asc() }
        ).map {
            MyDayStatsSnapshot.RestingHeartRateEntry(
                date: $0.date,
                restingHeartRate: $0.restingHeartRate,
                currentDayRestingHeartRate: $0.currentDayRestingHeartRate
            )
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

    /// The UUID of the device row with the given `deviceId`, resolved with a
    /// single typed lookup: `devices.deviceId` is UNIQUE (D3), so at most
    /// one row matches. Mirrors the app repository's helper.
    private func deviceUUID(deviceId: String) -> Device.ID? {
        (try? queue.read { db in
            try Device.where { $0.deviceId.eq(deviceId) }.limit(1).fetchOne(db)?.id
        }) ?? nil
    }

    /// Mirrors the app repository's raw-row mapping to the Domain raw-record
    /// type the shared derivation consumes.
    private func rawSamples(_ samples: [ActivitySample]) -> [MonitoringRawSample] {
        samples.map { sample in
            MonitoringRawSample(
                timestamp: sample.timestamp,
                activityType: sample.activityType,
                steps: sample.steps,
                calories: sample.calories,
                activeCalories: sample.activeCalories,
                moderateMinutes: sample.moderateActivityMinutes,
                vigorousMinutes: sample.vigorousActivityMinutes,
                distance: sample.distance,
                ascent: sample.ascent,
                descent: sample.descent,
                activeTime: sample.activeTime
            )
        }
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

    /// Mirrors the app repository's pack-constrained fetch of a
    /// column-projected query: `(timestamp, heartRate)` pairs, or an empty
    /// list when the fetch fails.
    private func fetchPoints<Q: SelectStatement, each V: QueryRepresentable>(
        _ query: Q
    ) -> [(repeat (each V).QueryOutput)] where Q.QueryValue == (repeat each V), Q.Joins == () {
        (try? queue.read { db in try query.fetchAll(db) }) ?? []
    }

    /// Mirrors the app repository's pack-constrained fetch of the first
    /// row of a column-projected query, or nil when the fetch fails or no
    /// row matches.
    private func fetchPoint<Q: SelectStatement, each V: QueryRepresentable>(
        _ query: Q
    ) -> (repeat (each V).QueryOutput)? where Q.QueryValue == (repeat each V), Q.Joins == () {
        (try? queue.read { db in try query.fetchOne(db) }) ?? nil
    }
}
