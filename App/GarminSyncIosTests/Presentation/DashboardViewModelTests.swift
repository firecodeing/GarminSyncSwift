import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct DashboardViewModelTests {
    @Test
    func disconnectForwardsToUseCase() {
        let (sut, _, disconnectUseCase, _, _) = makeViewModel()

        sut.disconnect()

        #expect(disconnectUseCase.executeCallCount == 1)
    }

    @Test
    func connectionStateUpdatesFromStateUseCase() {
        let (sut, stateUseCase, _, _, _) = makeViewModel()

        stateUseCase.connectionStateSubject.send(.reconnecting)

        #expect(sut.connectionState == .reconnecting)
    }

    @Test
    func connectedDeviceUpdatesFromStateUseCase() {
        let (sut, stateUseCase, _, _, _) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "vívoactive 5")

        stateUseCase.connectedDeviceSubject.send(device)

        #expect(sut.connectedDevice == device)
    }

    @Test
    func pipelineProgressUpdatesFromSyncPipeline() {
        let (sut, _, _, syncPipeline, _) = makeViewModel()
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
        let (sut, stateUseCase, _, _, _) = makeViewModel()
        let files = [GarminSyncFile(name: "Monitoring")]

        stateUseCase.discoveredFilesSubject.send(files)

        #expect(sut.discoveredFiles == files)
    }

    @Test
    func batteryLevelUpdatesFromStateUseCase() {
        let (sut, stateUseCase, _, _, _) = makeViewModel()

        stateUseCase.batteryLevelSubject.send(85)

        #expect(sut.batteryLevel == 85)
    }

    @Test
    func lastSyncDateUpdatesFromStateUseCase() {
        let (sut, stateUseCase, _, _, _) = makeViewModel()
        let date = Date()

        stateUseCase.lastSyncDateSubject.send(date)

        #expect(sut.lastSyncDate == date)
    }

    @Test
    func syncForwardsToSyncPipeline() {
        let (sut, _, _, syncPipeline, _) = makeViewModel()

        sut.sync()

        #expect(syncPipeline.executeCallCount == 1)
    }

    @Test
    func isSyncBusyReturnsTrueWhenPipelineActive() {
        let (sut, _, _, syncPipeline, _) = makeViewModel()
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
        let (sut, _, _, _, _) = makeViewModel()

        #expect(sut.isSyncBusy == false)
    }

    @Test
    func startLiveMetricsForwardsToUseCase() {
        let (sut, _, _, _, liveSessionUseCase) = makeViewModel()

        sut.startLiveMetrics()

        #expect(liveSessionUseCase.startCallCount == 1)
    }

    @Test
    func stopLiveMetricsForwardsToUseCase() {
        let (sut, _, _, _, liveSessionUseCase) = makeViewModel()

        sut.stopLiveMetrics()

        #expect(liveSessionUseCase.stopCallCount == 1)
    }

    @Test
    func isLiveMetricsActiveUpdatesFromUseCase() {
        let (sut, _, _, _, liveSessionUseCase) = makeViewModel()

        liveSessionUseCase.isActiveSubject.send(true)

        #expect(sut.isLiveMetricsActive == true)
    }

    private func makeViewModel() -> (
        DashboardViewModel, StubDashboardStateUseCase,
        StubDisconnectGarminDeviceUseCase, StubSyncPipeline, StubLiveSessionUseCase
    ) {
        let stateUseCase = StubDashboardStateUseCase()
        let disconnectUseCase = StubDisconnectGarminDeviceUseCase()
        let syncPipeline = StubSyncPipeline()
        let liveSessionUseCase = StubLiveSessionUseCase()
        let sut = DashboardViewModel(
            stateUseCase: stateUseCase,
            disconnectUseCase: disconnectUseCase,
            syncPipeline: syncPipeline,
            liveSessionUseCase: liveSessionUseCase
        )
        return (sut, stateUseCase, disconnectUseCase, syncPipeline, liveSessionUseCase)
    }
}
