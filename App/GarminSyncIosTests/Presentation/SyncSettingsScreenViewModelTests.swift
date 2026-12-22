import Combine
import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct SyncSettingsScreenViewModelTests {
    @Test
    func pipelineProgressUpdatesFromSyncPipeline() {
        let (sut, _, _, progressSubject, _, _, _) = makeViewModel()
        let progress = PipelineProgress(
            stage: .downloadingFiles(total: 5, current: nil, completed: 0),
            stageFraction: 0.5,
            overallFraction: 0.4
        )

        progressSubject.send(progress)

        #expect(sut.pipelineProgress == progress)
    }

    @Test
    func discoveredFilesUpdatesFromStateUseCase() {
        let (sut, _, _, _, _, discoveredFilesSubject, _) = makeViewModel()
        let files = [GarminSyncFile(name: "Monitoring")]

        discoveredFilesSubject.send(files)

        #expect(sut.discoveredFiles == files)
    }

    @Test
    func lastSyncDateUpdatesFromStateUseCase() {
        let (sut, _, _, _, _, _, lastSyncDateSubject) = makeViewModel()
        let date = Date()

        lastSyncDateSubject.send(date)

        #expect(sut.lastSyncDate == date)
    }

    @Test
    func lastSyncTextIsNeverWithoutDate() {
        let (sut, _, _, _, _, _, _) = makeViewModel()

        #expect(sut.lastSyncText == String(localized: "Never"))
    }

    @Test
    func syncForwardsToSyncPipeline() {
        let (sut, syncPipeline, _, _, _, _, _) = makeViewModel()

        sut.sync()

        #expect(syncPipeline.executeVoidCallsCount == 1)
    }

    @Test
    func stopSyncForwardsToSyncPipeline() {
        let (sut, syncPipeline, _, _, _, _, _) = makeViewModel()

        sut.stopSync()

        #expect(syncPipeline.stopSyncVoidCallsCount == 1)
    }

    @Test
    func resetSyncedFlagsForwardsToUseCase() {
        let (sut, _, resetSyncedFlagsUseCase, _, _, _, _) = makeViewModel()

        sut.resetSyncedFlags()

        #expect(resetSyncedFlagsUseCase.executeVoidCallsCount == 1)
    }

    @Test
    func isSyncBusyReturnsTrueWhenPipelineActive() {
        let (sut, _, _, progressSubject, _, _, _) = makeViewModel()
        let progress = PipelineProgress(
            stage: .downloadingFiles(total: 5, current: nil, completed: 0),
            stageFraction: 0.5,
            overallFraction: 0.4
        )

        progressSubject.send(progress)

        #expect(sut.isSyncBusy == true)
    }

    @Test
    func isSyncBusyReturnsFalseWhenPipelineIdle() {
        let (sut, _, _, _, _, _, _) = makeViewModel()

        #expect(sut.isSyncBusy == false)
    }

    @Test
    func stopDisabledOnlyWhileSyncIsNotBusy() {
        let (sut, _, _, progressSubject, _, _, _) = makeViewModel()

        progressSubject.send(PipelineProgress(stage: .idle, stageFraction: 0, overallFraction: 0))
        #expect(sut.stopDisabled)

        progressSubject.send(PipelineProgress(
            stage: .downloadingFiles(total: 5, current: nil, completed: 0),
            stageFraction: 0.5,
            overallFraction: 0.4
        ))
        #expect(!sut.stopDisabled)

        progressSubject.send(PipelineProgress(stage: .completed, stageFraction: 1, overallFraction: 1))
        #expect(sut.stopDisabled)
    }

    @Test
    func syncDisabledWhenDisconnectedOrBusy() {
        let (sut, _, _, progressSubject, connectionStateSubject, _, _) = makeViewModel()

        connectionStateSubject.send(.disconnected)
        progressSubject.send(PipelineProgress(stage: .idle, stageFraction: 0, overallFraction: 0))
        #expect(sut.syncDisabled)

        connectionStateSubject.send(.connected)
        progressSubject.send(PipelineProgress(stage: .idle, stageFraction: 0, overallFraction: 0))
        #expect(!sut.syncDisabled)

        connectionStateSubject.send(.connected)
        progressSubject.send(PipelineProgress(
            stage: .downloadingFiles(total: 5, current: nil, completed: 0),
            stageFraction: 0.5,
            overallFraction: 0.4
        ))
        #expect(sut.syncDisabled)
    }

    @Test
    func stepStateMapsPipelineStageToStepper() {
        let (sut, _, _, progressSubject, _, _, _) = makeViewModel()

        progressSubject.send(PipelineProgress(stage: .idle, stageFraction: 0, overallFraction: 0))
        #expect(sut.currentStepIndex == -1)
        #expect(sut.stepState(for: 0) == .pending)

        progressSubject.send(PipelineProgress(stage: .connecting, stageFraction: 0.5, overallFraction: 0.1))
        #expect(sut.currentStepIndex == 0)
        #expect(sut.stepState(for: 0) == .active)
        #expect(sut.stepState(for: 1) == .pending)

        progressSubject.send(PipelineProgress(
            stage: .downloadingFiles(total: 5, current: nil, completed: 0),
            stageFraction: 0.5,
            overallFraction: 0.4
        ))
        #expect(sut.currentStepIndex == 1)
        #expect(sut.stepState(for: 0) == .completed)
        #expect(sut.stepState(for: 1) == .active)

        progressSubject.send(PipelineProgress(stage: .completed, stageFraction: 1, overallFraction: 1))
        #expect(sut.currentStepIndex == 4)
        #expect(sut.stepState(for: 3) == .completed)

        progressSubject.send(PipelineProgress(
            stage: .failed(.connectionFailed(deviceName: "Test Device")),
            stageFraction: 0,
            overallFraction: 0.5
        ))
        #expect(sut.currentStepIndex == -1)
        #expect(sut.stepState(for: 0) == .pending)
    }

    @Test
    func pipelineStatusTextMapsStages() {
        let (sut, _, _, progressSubject, _, _, _) = makeViewModel()

        progressSubject.send(PipelineProgress(stage: .idle, stageFraction: 0, overallFraction: 0))
        #expect(sut.pipelineStatusText == String(localized: "Idle"))

        progressSubject.send(PipelineProgress(stage: .connecting, stageFraction: 0.5, overallFraction: 0.1))
        #expect(sut.pipelineStatusText == String(localized: "Connecting…"))

        progressSubject.send(PipelineProgress(stage: .completed, stageFraction: 1, overallFraction: 1))
        #expect(sut.pipelineStatusText == String(localized: "Sync completed"))

        progressSubject.send(PipelineProgress(
            stage: .failed(.connectionFailed(deviceName: "Test Device")),
            stageFraction: 0,
            overallFraction: 0.5
        ))
        #expect(sut.pipelineStatusText == "Failed: Failed to connect to Test Device")
    }

    private func makeViewModel() -> (
        SyncSettingsScreenViewModel,
        SyncPipelineUseCaseProtocolMock,
        ResetSyncedFlagsUseCaseProtocolMock,
        PassthroughSubject<PipelineProgress, Never>,
        PassthroughSubject<GarminConnectionState, Never>,
        PassthroughSubject<[GarminSyncFile], Never>,
        PassthroughSubject<Date?, Never>
    ) {
        let connectionStateSubject = PassthroughSubject<GarminConnectionState, Never>()
        let connectedDeviceSubject = PassthroughSubject<GarminDevice?, Never>()
        let errorSubject = PassthroughSubject<GarminSyncError?, Never>()
        let syncStateSubject = PassthroughSubject<GarminSyncState, Never>()
        let discoveredFilesSubject = PassthroughSubject<[GarminSyncFile], Never>()
        let downloadProgressSubject = PassthroughSubject<DownloadProgress?, Never>()
        let batteryLevelSubject = PassthroughSubject<Int?, Never>()
        let lastSyncDateSubject = PassthroughSubject<Date?, Never>()
        let stateUseCase = DashboardStateUseCaseProtocolMock()
        stateUseCase.executeDashboardStateSnapshotReturnValue = DashboardStateSnapshot(
            connectionState: connectionStateSubject.eraseToAnyPublisher(),
            connectedDevice: connectedDeviceSubject.eraseToAnyPublisher(),
            bluetoothState: PassthroughSubject<BluetoothState, Never>().eraseToAnyPublisher(),
            dataDeviceId: PassthroughSubject<String?, Never>().eraseToAnyPublisher(),
            error: errorSubject.eraseToAnyPublisher(),
            syncState: syncStateSubject.eraseToAnyPublisher(),
            discoveredFiles: discoveredFilesSubject.eraseToAnyPublisher(),
            downloadProgress: downloadProgressSubject.eraseToAnyPublisher(),
            batteryLevel: batteryLevelSubject.eraseToAnyPublisher(),
            lastSyncDate: lastSyncDateSubject.eraseToAnyPublisher()
        )
        let progressSubject = PassthroughSubject<PipelineProgress, Never>()
        let syncPipeline = SyncPipelineUseCaseProtocolMock()
        syncPipeline.underlyingProgress = progressSubject.eraseToAnyPublisher()
        let resetSyncedFlagsUseCase = ResetSyncedFlagsUseCaseProtocolMock()
        let sut = SyncSettingsScreenViewModel(
            stateUseCase: stateUseCase,
            syncPipeline: syncPipeline,
            resetSyncedFlagsUseCase: resetSyncedFlagsUseCase
        )
        return (
            sut, syncPipeline, resetSyncedFlagsUseCase, progressSubject,
            connectionStateSubject, discoveredFilesSubject, lastSyncDateSubject
        )
    }
}
