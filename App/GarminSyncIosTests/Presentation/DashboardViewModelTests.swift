import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct DashboardViewModelTests {
    @Test
    func disconnectForwardsToUseCase() {
        let (sut, _, disconnectUseCase, _) = makeViewModel()

        sut.disconnect()

        #expect(disconnectUseCase.executeCallCount == 1)
    }

    @Test
    func connectionStateUpdatesFromStateUseCase() {
        let (sut, stateUseCase, _, _) = makeViewModel()

        stateUseCase.connectionStateSubject.send(.reconnecting)

        #expect(sut.connectionState == .reconnecting)
    }

    @Test
    func connectedDeviceUpdatesFromStateUseCase() {
        let (sut, stateUseCase, _, _) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "vívoactive 5")

        stateUseCase.connectedDeviceSubject.send(device)

        #expect(sut.connectedDevice == device)
    }

    @Test
    func pipelineProgressUpdatesFromSyncPipeline() {
        let (sut, _, _, syncPipeline) = makeViewModel()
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
        let (sut, stateUseCase, _, _) = makeViewModel()
        let files = [GarminSyncFile(name: "Monitoring")]

        stateUseCase.discoveredFilesSubject.send(files)

        #expect(sut.discoveredFiles == files)
    }

    @Test
    func batteryLevelUpdatesFromStateUseCase() {
        let (sut, stateUseCase, _, _) = makeViewModel()

        stateUseCase.batteryLevelSubject.send(85)

        #expect(sut.batteryLevel == 85)
    }

    @Test
    func lastSyncDateUpdatesFromStateUseCase() {
        let (sut, stateUseCase, _, _) = makeViewModel()
        let date = Date()

        stateUseCase.lastSyncDateSubject.send(date)

        #expect(sut.lastSyncDate == date)
    }

    @Test
    func syncForwardsToSyncPipeline() {
        let (sut, _, _, syncPipeline) = makeViewModel()

        sut.sync()

        #expect(syncPipeline.executeCallCount == 1)
    }

    @Test
    func isSyncBusyReturnsTrueWhenPipelineActive() {
        let (sut, _, _, syncPipeline) = makeViewModel()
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
        let (sut, _, _, _) = makeViewModel()

        #expect(sut.isSyncBusy == false)
    }

    private func makeViewModel() -> (
        DashboardViewModel, StubDashboardStateUseCase,
        StubDisconnectGarminDeviceUseCase, StubSyncPipeline
    ) {
        let stateUseCase = StubDashboardStateUseCase()
        let disconnectUseCase = StubDisconnectGarminDeviceUseCase()
        let syncPipeline = StubSyncPipeline()
        let sut = DashboardViewModel(
            stateUseCase: stateUseCase,
            disconnectUseCase: disconnectUseCase,
            syncPipeline: syncPipeline
        )
        return (sut, stateUseCase, disconnectUseCase, syncPipeline)
    }
}
