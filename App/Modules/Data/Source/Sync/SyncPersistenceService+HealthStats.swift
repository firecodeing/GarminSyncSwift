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
}
