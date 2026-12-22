import Foundation

@MainActor
struct NullHealthStatsRepository: HealthStatsRepository {
    func latestHeartRate(deviceId: String) async -> HeartRatePoint? {
        nil
    }

    func heartRateHistory(deviceId: String, since: Date) async -> [HeartRatePoint] {
        []
    }

    func dailyActivityTotals(deviceId: String, since: Date) async -> [DailyActivityTotal] {
        []
    }

    func sleepSessionTotals(deviceId: String, since: Date) async -> [SleepSessionTotal] {
        []
    }

    func hrvPoints(deviceId: String, since: Date) async -> [HrvPoint] {
        []
    }
}
