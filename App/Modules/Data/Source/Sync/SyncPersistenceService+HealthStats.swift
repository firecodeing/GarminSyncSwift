import Domain
import Foundation

import Persistence
import SQLiteData

/// Actor-isolated health-stats queries; the remaining `HealthStatsRepository`
/// requirements (`sleepSessionTotals`, `hrvPoints`) are provided by the
/// `+Insights` extension.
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

    public func activitySampleHistory(deviceId: String, since: Date) async -> [ActivitySamplePoint] {
        guard let uuid = await deviceUUID(deviceId: deviceId) else { return [] }
        let rows = fetchRows(
            ActivitySample
                .where { $0.deviceID.eq(uuid) && $0.timestamp >= since }
                .order { $0.timestamp.asc() }
        )
        // Read-time GB-style construction: the schema permits duplicate
        // timestamps (no UNIQUE on (deviceID, timestamp)), and
        // Gadgetbridge merges same-timestamp records by summing the
        // additive fields. Group by exact timestamp and sum each
        // additive field across the group; a single-row timestamp
        // passes through unchanged.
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

    public func dailyActivityTotals(deviceId: String, since: Date) async -> [DailyActivityTotal] {
        guard let uuid = await deviceUUID(deviceId: deviceId) else { return [] }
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
            // Monitoring samples carry per-interval values (the FIT profile marks
            // MonitoringMesg fields as not accumulated), so the day's total is the
            // sum of the day's samples, not the largest value.
            return DailyActivityTotal(
                date: day,
                steps: sumValues(samples.compactMap(\.steps)),
                calories: sumValues(samples.compactMap(\.calories)),
                activeCalories: sumValues(samples.compactMap(\.activeCalories)).map { Double($0) },
                moderateMinutes: sumValues(samples.compactMap(\.moderateActivityMinutes)),
                vigorousMinutes: sumValues(samples.compactMap(\.vigorousActivityMinutes)),
                distance: sumValues(samples.compactMap(\.distance)),
                ascent: sumValues(samples.compactMap(\.ascent))
            )
        }
    }
}

/// Sums per-interval values, yielding `nil` when the day has no value for the field.
private func sumValues<T: Numeric>(_ values: [T]) -> T? {
    values.isEmpty ? nil : values.reduce(.zero, +)
}
