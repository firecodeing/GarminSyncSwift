import Foundation
@testable import GarminSyncIos

@MainActor
final class StubHealthStatsRepository: HealthStatsRepository {
    var latestHeartRateResult: HeartRatePoint?
    var heartRateHistoryResult: [HeartRatePoint] = []
    var dailyActivityTotalsResult: [DailyActivityTotal] = []
    private(set) var requestedDeviceIds: [String] = []
    private(set) var historyRequests: [(deviceId: String, since: Date)] = []
    private(set) var dailyRequests: [(deviceId: String, since: Date)] = []

    func latestHeartRate(deviceId: String) async -> HeartRatePoint? {
        requestedDeviceIds.append(deviceId)
        return latestHeartRateResult
    }

    func heartRateHistory(deviceId: String, since: Date) async -> [HeartRatePoint] {
        historyRequests.append((deviceId, since))
        return heartRateHistoryResult
    }

    func dailyActivityTotals(deviceId: String, since: Date) async -> [DailyActivityTotal] {
        dailyRequests.append((deviceId, since))
        return dailyActivityTotalsResult
    }
}
