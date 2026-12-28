import Domain
import Foundation

import Persistence
import SQLiteData

/// Actor-isolated health-stats queries; the remaining `HealthStatsRepository`
/// requirements (`sleepSessionTotals`, `hrvPoints`, `hrvSummaryEntries`) are
/// provided by the `+Insights` extension and `restingHeartRateEntries` by the
/// `+MyDayStats` extension.
extension SyncPersistenceService: HealthStatsRepository {
    public func latestHeartRate(deviceId: String) async -> HeartRatePoint? {
        guard let uuid = await deviceUUID(deviceId: deviceId) else { return nil }
        // Union of the two HR-bearing sources: monitoring samples
        // (`activity_samples`) and per-second workout records
        // (`activity_records`). Each source contributes its newest reading;
        // the newer of the two winners is the latest heart rate.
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

    public func heartRateHistory(deviceId: String, since: Date) async -> [HeartRatePoint] {
        guard let uuid = await deviceUUID(deviceId: deviceId) else { return [] }
        // Union of the two HR-bearing sources: monitoring samples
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

    public func dailyActivityTotals(deviceId: String, since: Date) async -> [DailyActivityTotal] {
        guard let uuid = await deviceUUID(deviceId: deviceId) else { return [] }
        // Garmin FIT monitoring rows carry CUMULATIVE per-day per-activity-
        // bucket counters; the day's total is derived at read time by the
        // ONE shared derivation (max of the day's derived values per
        // metric), never a sum of the day's raw records.
        let records = rawSamples(
            fetchRows(
                ActivitySample.where { $0.deviceID.eq(uuid) && $0.timestamp >= since }
                    .order { $0.timestamp.asc() }
            )
        )
        return MonitoringDerivation.dailyTotals(from: records)
    }

    public func activitySampleHistory(deviceId: String, since: Date) async -> [ActivitySamplePoint] {
        guard let uuid = await deviceUUID(deviceId: deviceId) else { return [] }
        let records = rawSamples(
            fetchRows(
                ActivitySample.where { $0.deviceID.eq(uuid) && $0.timestamp >= since }
                    .order { $0.timestamp.asc() }
            )
        )
        return MonitoringDerivation.derivePoints(from: records)
    }

    /// Fetches `(timestamp, heartRate)` pairs from a column-projected query,
    /// or an empty list when the fetch fails so the UI can show its
    /// placeholder rows. The pack-constrained twin of `fetchRows` for
    /// projected selects, whose `QueryValue` is the column tuple rather
    /// than `()`.
    private func fetchPoints<Q: SelectStatement, each V: QueryRepresentable>(
        _ query: Q
    ) -> [(repeat (each V).QueryOutput)] where Q.QueryValue == (repeat each V), Q.Joins == () {
        (try? read { db in try query.fetchAll(db) }) ?? []
    }

    /// Fetches the first `(timestamp, heartRate)` pair of a column-projected
    /// query, or nil when the fetch fails or no row matches.
    private func fetchPoint<Q: SelectStatement, each V: QueryRepresentable>(
        _ query: Q
    ) -> (repeat (each V).QueryOutput)? where Q.QueryValue == (repeat each V), Q.Joins == () {
        (try? read { db in try query.fetchOne(db) }) ?? nil
    }

    /// The stored rows mapped to the Domain raw-record type the shared
    /// derivation consumes.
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
}
