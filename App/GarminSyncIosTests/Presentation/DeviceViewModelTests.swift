import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct DeviceViewModelTests {
    @Test
    func disconnectForwardsToUseCase() {
        let (sut, _, disconnectUseCase, _, _, _) = makeViewModel()

        sut.disconnect()

        #expect(disconnectUseCase.executeCallCount == 1)
    }

    @Test
    func connectionStateUpdatesFromStateUseCase() {
        let (sut, stateUseCase, _, _, _, _) = makeViewModel()

        stateUseCase.connectionStateSubject.send(.reconnecting)

        #expect(sut.connectionState == .reconnecting)
    }

    @Test
    func connectedDeviceUpdatesFromStateUseCase() {
        let (sut, stateUseCase, _, _, _, _) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device")

        stateUseCase.connectedDeviceSubject.send(device)

        #expect(sut.connectedDevice == device)
    }

    @Test
    func pipelineProgressUpdatesFromSyncPipeline() {
        let (sut, _, _, syncPipeline, _, _) = makeViewModel()
        let progress = PipelineProgress(
            stage: .downloadingFiles(total: 5),
            stageFraction: 0.5,
            overallFraction: 0.4
        )

        syncPipeline.progressSubject.send(progress)

        #expect(sut.pipelineProgress == progress)
    }

    @Test
    func discoveredFilesUpdatesFromStateUseCase() {
        let (sut, stateUseCase, _, _, _, _) = makeViewModel()
        let files = [GarminSyncFile(name: "Monitoring")]

        stateUseCase.discoveredFilesSubject.send(files)

        #expect(sut.discoveredFiles == files)
    }

    @Test
    func batteryLevelUpdatesFromStateUseCase() {
        let (sut, stateUseCase, _, _, _, _) = makeViewModel()

        stateUseCase.batteryLevelSubject.send(85)

        #expect(sut.batteryLevel == 85)
    }

    @Test
    func lastSyncDateUpdatesFromStateUseCase() {
        let (sut, stateUseCase, _, _, _, _) = makeViewModel()
        let date = Date()

        stateUseCase.lastSyncDateSubject.send(date)

        #expect(sut.lastSyncDate == date)
    }

    @Test
    func syncForwardsToSyncPipeline() {
        let (sut, _, _, syncPipeline, _, _) = makeViewModel()

        sut.sync()

        #expect(syncPipeline.executeCallCount == 1)
    }

    @Test
    func isSyncBusyReturnsTrueWhenPipelineActive() {
        let (sut, _, _, syncPipeline, _, _) = makeViewModel()
        let progress = PipelineProgress(
            stage: .downloadingFiles(total: 5),
            stageFraction: 0.5,
            overallFraction: 0.4
        )

        syncPipeline.progressSubject.send(progress)

        #expect(sut.isSyncBusy == true)
    }

    @Test
    func isSyncBusyReturnsFalseWhenPipelineIdle() {
        let (sut, _, _, _, _, _) = makeViewModel()

        #expect(sut.isSyncBusy == false)
    }

    @Test
    func startLiveMetricsForwardsToUseCase() {
        let (sut, _, _, _, liveSessionUseCase, _) = makeViewModel()

        sut.startLiveMetrics()

        #expect(liveSessionUseCase.startCallCount == 1)
    }

    @Test
    func stopLiveMetricsForwardsToUseCase() {
        let (sut, _, _, _, liveSessionUseCase, _) = makeViewModel()

        sut.stopLiveMetrics()

        #expect(liveSessionUseCase.stopCallCount == 1)
    }

    @Test
    func isLiveMetricsActiveUpdatesFromUseCase() {
        let (sut, _, _, _, liveSessionUseCase, _) = makeViewModel()

        liveSessionUseCase.isActiveSubject.send(true)

        #expect(sut.isLiveMetricsActive == true)
    }

    @Test
    func statsLoadWhenDeviceConnects() async {
        let (sut, stateUseCase, _, _, _, healthStatsUseCase) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device")
        let point = HeartRatePoint(timestamp: Date(), heartRate: 132)
        healthStatsUseCase.snapshot = DashboardHealthStatsSnapshot(
            lastHeartRate: point,
            heartRateHistory: [point],
            dailyActivity: [DailyActivityTotal(
                date: Date(), steps: 100, calories: 50, activeCalories: 30,
                moderateMinutes: 10, vigorousMinutes: 2, distance: 800, ascent: 25
            )]
        )

        stateUseCase.connectedDeviceSubject.send(device)
        await waitUntil { sut.lastHeartRate == point }

        #expect(sut.lastHeartRate == point)
        #expect(sut.heartRateHistory == [point])
        #expect(sut.dailyActivity.count == 1)
        #expect(healthStatsUseCase.requestedDeviceIds == [device.id.uuidString])
    }

    @Test
    func statsStayEmptyWhenUseCaseReturnsEmptySnapshot() async {
        let (sut, stateUseCase, _, _, _, _) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device")

        stateUseCase.connectedDeviceSubject.send(device)
        await waitUntil { sut.connectedDevice != nil }

        #expect(sut.lastHeartRate == nil)
        #expect(sut.heartRateHistory.isEmpty)
        #expect(sut.dailyActivity.isEmpty)
    }

    @Test
    func statsClearedWhenDeviceDisconnects() async {
        let (sut, stateUseCase, _, _, _, healthStatsUseCase) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device")
        let point = HeartRatePoint(timestamp: Date(), heartRate: 132)
        healthStatsUseCase.snapshot = DashboardHealthStatsSnapshot(
            lastHeartRate: point,
            heartRateHistory: [point],
            dailyActivity: []
        )
        stateUseCase.connectedDeviceSubject.send(device)
        await waitUntil { sut.lastHeartRate == point }

        stateUseCase.connectedDeviceSubject.send(nil)

        #expect(sut.lastHeartRate == nil)
        #expect(sut.heartRateHistory.isEmpty)
        #expect(sut.dailyActivity.isEmpty)
    }

    @Test
    func statsReloadWhenSyncPipelineCompletes() async {
        let (sut, stateUseCase, _, syncPipeline, _, healthStatsUseCase) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device")
        stateUseCase.connectedDeviceSubject.send(device)
        await waitUntil { healthStatsUseCase.executeCallCount == 1 }

        syncPipeline.progressSubject.send(PipelineProgress(
            stage: .completed,
            stageFraction: 1,
            overallFraction: 1
        ))

        await waitUntil { healthStatsUseCase.executeCallCount == 2 }
        #expect(healthStatsUseCase.executeCallCount == 2)
    }

    @Test
    func statsLoadOnDemand() async {
        let (sut, stateUseCase, _, _, _, healthStatsUseCase) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device")
        stateUseCase.connectedDeviceSubject.send(device)
        await waitUntil { healthStatsUseCase.executeCallCount == 1 }

        sut.loadHealthStats()

        await waitUntil { healthStatsUseCase.executeCallCount == 2 }
        #expect(healthStatsUseCase.executeCallCount == 2)
    }

    private func waitUntil(_ condition: () -> Bool) async {
        var remaining = 200
        while remaining > 0 && !condition() {
            try? await Task.sleep(for: .milliseconds(10))
            remaining -= 1
        }
    }

    private func makeViewModel() -> (
        DeviceViewModel, StubDashboardStateUseCase,
        StubDisconnectGarminDeviceUseCase, StubSyncPipeline, StubLiveSessionUseCase,
        StubDashboardHealthStatsUseCase
    ) {
        let stateUseCase = StubDashboardStateUseCase()
        let disconnectUseCase = StubDisconnectGarminDeviceUseCase()
        let syncPipeline = StubSyncPipeline()
        let liveSessionUseCase = StubLiveSessionUseCase()
        let healthStatsUseCase = StubDashboardHealthStatsUseCase()
        let sut = DeviceViewModel(
            stateUseCase: stateUseCase,
            disconnectUseCase: disconnectUseCase,
            syncPipeline: syncPipeline,
            liveSessionUseCase: liveSessionUseCase,
            healthStatsUseCase: healthStatsUseCase
        )
        return (sut, stateUseCase, disconnectUseCase, syncPipeline, liveSessionUseCase, healthStatsUseCase)
    }
}
