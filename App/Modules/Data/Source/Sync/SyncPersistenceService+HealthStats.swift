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

    public func heartRateHistory(deviceId: String, since: Date) async -> [HeartRatePoint] {
        guard let uuid = await deviceUUID(deviceId: deviceId) else { return [] }
        return fetchRows(
            ActivitySample
                .where { $0.deviceID.eq(uuid) && $0.timestamp >= since }
                .order { $0.timestamp.asc() }
        ).compactMap { sample in
            guard let heartRate = sample.heartRate else { return nil }
            return HeartRatePoint(timestamp: sample.timestamp, heartRate: heartRate)
        }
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
