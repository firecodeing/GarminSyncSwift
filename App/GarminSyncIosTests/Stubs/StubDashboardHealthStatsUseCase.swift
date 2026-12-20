import Foundation
@testable import GarminSyncIos

@MainActor
final class StubDashboardHealthStatsUseCase: DashboardHealthStatsUseCaseProtocol {
    var snapshot = DashboardHealthStatsSnapshot(
        lastHeartRate: nil,
        heartRateHistory: [],
        dailyActivity: []
    )
    private(set) var executeCallCount = 0
    private(set) var requestedDeviceIds: [String] = []

    func execute(deviceId: String, now: Date) async -> DashboardHealthStatsSnapshot {
        executeCallCount += 1
        requestedDeviceIds.append(deviceId)
        return snapshot
    }
}
