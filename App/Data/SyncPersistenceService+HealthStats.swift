import Domain
import Foundation

#if canImport(SwiftData)
import Persistence
import SwiftData

/// Actor-isolated health-stats queries; the remaining `HealthStatsRepository`
/// requirements (`sleepSessionTotals`, `hrvPoints`) are provided by the
/// `+Insights` extension.
extension SyncPersistenceService: HealthStatsRepository {
    public func latestHeartRate(deviceId: String) async -> HeartRatePoint? {
        let samples = fetchSamples(deviceId: deviceId).filter { $0.heartRate != nil }
        guard let latest = samples.max(by: { $0.timestamp < $1.timestamp }) else { return nil }
        guard let heartRate = latest.heartRate else { return nil }
        return HeartRatePoint(timestamp: latest.timestamp, heartRate: heartRate)
    }

    public func heartRateHistory(deviceId: String, since: Date) async -> [HeartRatePoint] {
        fetchSamples(deviceId: deviceId)
            .filter { $0.timestamp >= since }
            .sorted { $0.timestamp < $1.timestamp }
            .compactMap { sample in
                guard let heartRate = sample.heartRate else { return nil }
                return HeartRatePoint(timestamp: sample.timestamp, heartRate: heartRate)
            }
    }

    public func dailyActivityTotals(deviceId: String, since: Date) async -> [DailyActivityTotal] {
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

    /// All persisted samples for the device, or an empty list when the
    /// fetch fails so the UI can show its placeholder rows.
    private func fetchSamples(deviceId: String) -> [ActivitySample] {
        guard let samples = try? modelContext.fetch(FetchDescriptor<ActivitySample>()) else { return [] }
        return samples.filter { $0.device?.deviceId == deviceId }
    }
}
#endif
