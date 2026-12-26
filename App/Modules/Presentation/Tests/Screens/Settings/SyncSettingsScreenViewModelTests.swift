import Foundation
import Testing
@testable import Domain
@testable import Presentation

@MainActor
struct SyncSettingsScreenViewModelTests {
    private struct Fixture {
        let sut: SyncSettingsScreenViewModel
        let syncPipeline: SyncPipelineUseCaseProtocolMock
        let resetSyncedFlagsUseCase: ResetSyncedFlagsUseCaseProtocolMock
        let progress: TestStreamSource<PipelineProgress>
        let resetProgress: TestStreamSource<SyncedFlagsResetProgress>
        let connectionState: TestStreamSource<GarminConnectionState>
        let discoveredFiles: TestStreamSource<[GarminSyncFile]>
        let lastSyncDate: TestStreamSource<Date?>
    }

    @Test
    func pipelineProgressUpdatesFromSyncPipeline() async {
        let fixture = await makeViewModel()
        let progress = PipelineProgress(
            stage: .downloadingFiles(total: 5, current: nil, completed: 0),
            stageFraction: 0.5,
            overallFraction: 0.4
        )

        fixture.progress.yield(progress)

        #expect(await waitUntil { fixture.sut.pipelineProgress == progress })
    }

    @Test
    func discoveredFilesUpdatesFromStateUseCase() async {
        let fixture = await makeViewModel()
        let files = [GarminSyncFile(type: .monitor)]

        fixture.discoveredFiles.yield(files)

        #expect(await waitUntil { fixture.sut.discoveredFiles == files })
    }

    @Test
    func lastSyncDateUpdatesFromStateUseCase() async {
        let fixture = await makeViewModel()
        let date = Date()

        fixture.lastSyncDate.yield(date)

        #expect(await waitUntil { fixture.sut.lastSyncDate == date })
    }

    @Test
    func lastSyncTextIsNeverWithoutDate() async {
        let fixture = await makeViewModel()

        #expect(fixture.sut.lastSyncText == String(localized: "Never"))
    }

    @Test
    func syncForwardsToSyncPipeline() async {
        let fixture = await makeViewModel()

        fixture.sut.sync()

        #expect(await waitUntil { fixture.syncPipeline.executeVoidCallsCount == 1 })
    }

    @Test
    func stopSyncForwardsToSyncPipeline() async {
        let fixture = await makeViewModel()

        fixture.sut.stopSync()

        #expect(await waitUntil { fixture.syncPipeline.stopSyncVoidCallsCount == 1 })
    }

    @Test
    func resetSyncedFlagsForwardsToUseCase() async {
        let fixture = await makeViewModel()

        fixture.sut.resetSyncedFlags()

        #expect(await waitUntil { fixture.resetSyncedFlagsUseCase.executeVoidCallsCount == 1 })
    }

    @Test
    func resetProgressDisablesButtonsAndReportsMarkedCount() async {
        let fixture = await makeViewModel()
        fixture.connectionState.yield(.connected)
        #expect(await waitUntil { fixture.sut.connectionState == .connected })
        let inFlight = SyncedFlagsResetProgress(inFlight: true, marked: 1, total: 4)

        fixture.resetProgress.yield(inFlight)
        #expect(await waitUntil { fixture.sut.resetProgress == inFlight })

        #expect(fixture.sut.syncDisabled)
        #expect(
            fixture.sut.resetProgressText
                == String(format: NSLocalizedString("Marking %d of %d files…", comment: ""), 1, 4)
        )
    }

    @Test
    func resetProgressBeforeTheFileListHasNoTotal() async {
        let fixture = await makeViewModel()
        let inFlight = SyncedFlagsResetProgress(inFlight: true, marked: 0, total: 0)

        fixture.resetProgress.yield(inFlight)
        #expect(await waitUntil { fixture.sut.resetProgress == inFlight })

        #expect(fixture.sut.resetProgressText == String(localized: "Marking files…"))
    }

    @Test
    func completedResetProgressHidesTheLabelAndKeepsButtonsUsable() async {
        let fixture = await makeViewModel()
        fixture.connectionState.yield(.connected)
        #expect(await waitUntil { fixture.sut.connectionState == .connected })
        let inFlight = SyncedFlagsResetProgress(inFlight: true, marked: 4, total: 4)
        fixture.resetProgress.yield(inFlight)
        #expect(await waitUntil { fixture.sut.resetProgress == inFlight })

        let done = SyncedFlagsResetProgress(inFlight: false, marked: 4, total: 4)
        fixture.resetProgress.yield(done)
        #expect(await waitUntil { fixture.sut.resetProgress == done })

        #expect(fixture.sut.resetProgressText == nil)
        #expect(!fixture.sut.syncDisabled)
    }

    @Test
    func isSyncBusyReturnsTrueWhenPipelineActive() async {
        let fixture = await makeViewModel()
        let progress = PipelineProgress(
            stage: .downloadingFiles(total: 5, current: nil, completed: 0),
            stageFraction: 0.5,
            overallFraction: 0.4
        )

        fixture.progress.yield(progress)
        #expect(await waitUntil { fixture.sut.pipelineProgress == progress })

        #expect(fixture.sut.isSyncBusy == true)
    }

    @Test
    func isSyncBusyReturnsFalseWhenPipelineIdle() async {
        let fixture = await makeViewModel()

        #expect(fixture.sut.isSyncBusy == false)
    }

    @Test
    func stopDisabledOnlyWhileSyncIsNotBusy() async {
        let fixture = await makeViewModel()

        let idle = PipelineProgress(stage: .idle, stageFraction: 0, overallFraction: 0)
        fixture.progress.yield(idle)
        #expect(await waitUntil { fixture.sut.pipelineProgress == idle })
        #expect(fixture.sut.stopDisabled)

        let downloading = PipelineProgress(
            stage: .downloadingFiles(total: 5, current: nil, completed: 0),
            stageFraction: 0.5,
            overallFraction: 0.4
        )
        fixture.progress.yield(downloading)
        #expect(await waitUntil { fixture.sut.pipelineProgress == downloading })
        #expect(!fixture.sut.stopDisabled)

        let completed = PipelineProgress(stage: .completed, stageFraction: 1, overallFraction: 1)
        fixture.progress.yield(completed)
        #expect(await waitUntil { fixture.sut.pipelineProgress == completed })
        #expect(fixture.sut.stopDisabled)
    }

    @Test
    func syncDisabledWhenDisconnectedOrBusy() async {
        let fixture = await makeViewModel()

        let idle = PipelineProgress(stage: .idle, stageFraction: 0, overallFraction: 0)
        fixture.connectionState.yield(.disconnected)
        fixture.progress.yield(idle)
        #expect(await waitUntil { fixture.sut.connectionState == .disconnected })
        #expect(await waitUntil { fixture.sut.pipelineProgress == idle })
        #expect(fixture.sut.syncDisabled)

        fixture.connectionState.yield(.connected)
        #expect(await waitUntil { fixture.sut.connectionState == .connected })
        #expect(!fixture.sut.syncDisabled)

        let downloading = PipelineProgress(
            stage: .downloadingFiles(total: 5, current: nil, completed: 0),
            stageFraction: 0.5,
            overallFraction: 0.4
        )
        fixture.progress.yield(downloading)
        #expect(await waitUntil { fixture.sut.pipelineProgress == downloading })
        #expect(fixture.sut.syncDisabled)
    }

    @Test
    func stepStateMapsPipelineStageToStepper() async {
        let fixture = await makeViewModel()

        let idle = PipelineProgress(stage: .idle, stageFraction: 0, overallFraction: 0)
        fixture.progress.yield(idle)
        #expect(await waitUntil { fixture.sut.pipelineProgress == idle })
        #expect(fixture.sut.currentStepIndex == -1)
        #expect(fixture.sut.stepState(for: 0) == .pending)

        let connecting = PipelineProgress(stage: .connecting, stageFraction: 0.5, overallFraction: 0.1)
        fixture.progress.yield(connecting)
        #expect(await waitUntil { fixture.sut.pipelineProgress == connecting })
        #expect(fixture.sut.currentStepIndex == 0)
        #expect(fixture.sut.stepState(for: 0) == .active)
        #expect(fixture.sut.stepState(for: 1) == .pending)

        let downloading = PipelineProgress(
            stage: .downloadingFiles(total: 5, current: nil, completed: 0),
            stageFraction: 0.5,
            overallFraction: 0.4
        )
        fixture.progress.yield(downloading)
        #expect(await waitUntil { fixture.sut.pipelineProgress == downloading })
        #expect(fixture.sut.currentStepIndex == 1)
        #expect(fixture.sut.stepState(for: 0) == .completed)
        #expect(fixture.sut.stepState(for: 1) == .active)

        let completed = PipelineProgress(stage: .completed, stageFraction: 1, overallFraction: 1)
        fixture.progress.yield(completed)
        #expect(await waitUntil { fixture.sut.pipelineProgress == completed })
        #expect(fixture.sut.currentStepIndex == 4)
        #expect(fixture.sut.stepState(for: 3) == .completed)

        let failed = PipelineProgress(
            stage: .failed(.connectionFailed(deviceName: "Test Device")),
            stageFraction: 0,
            overallFraction: 0.5
        )
        fixture.progress.yield(failed)
        #expect(await waitUntil { fixture.sut.pipelineProgress == failed })
        #expect(fixture.sut.currentStepIndex == -1)
        #expect(fixture.sut.stepState(for: 0) == .pending)
    }

    @Test
    func pipelineStatusTextMapsStages() async {
        let fixture = await makeViewModel()

        let idle = PipelineProgress(stage: .idle, stageFraction: 0, overallFraction: 0)
        fixture.progress.yield(idle)
        #expect(await waitUntil { fixture.sut.pipelineProgress == idle })
        #expect(fixture.sut.pipelineStatusText == String(localized: "Idle"))

        let connecting = PipelineProgress(stage: .connecting, stageFraction: 0.5, overallFraction: 0.1)
        fixture.progress.yield(connecting)
        #expect(await waitUntil { fixture.sut.pipelineProgress == connecting })
        #expect(fixture.sut.pipelineStatusText == String(localized: "Connecting…"))

        let completed = PipelineProgress(stage: .completed, stageFraction: 1, overallFraction: 1)
        fixture.progress.yield(completed)
        #expect(await waitUntil { fixture.sut.pipelineProgress == completed })
        #expect(fixture.sut.pipelineStatusText == String(localized: "Sync completed"))

        let failed = PipelineProgress(
            stage: .failed(.connectionFailed(deviceName: "Test Device")),
            stageFraction: 0,
            overallFraction: 0.5
        )
        fixture.progress.yield(failed)
        #expect(await waitUntil { fixture.sut.pipelineProgress == failed })
        #expect(fixture.sut.pipelineStatusText == "Failed: Failed to connect to Test Device")
    }

    private func makeViewModel() async -> Fixture {
        let connectionState = TestStreamSource<GarminConnectionState>()
        let discoveredFiles = TestStreamSource<[GarminSyncFile]>()
        let lastSyncDate = TestStreamSource<Date?>()
        let progress = TestStreamSource<PipelineProgress>()
        let stateUseCase = DashboardStateUseCaseProtocolMock()
        stateUseCase.executeDashboardStateSnapshotReturnValue = DashboardStateSnapshot(
            connectionState: connectionState.stream,
            connectedDevice: AsyncStream { _ in },
            bluetoothState: AsyncStream { _ in },
            dataDeviceId: AsyncStream { _ in },
            error: AsyncStream { _ in },
            syncState: AsyncStream { _ in },
            discoveredFiles: discoveredFiles.stream,
            downloadProgress: AsyncStream { _ in },
            batteryLevel: AsyncStream { _ in },
            lastSyncDate: lastSyncDate.stream
        )
        let syncPipeline = SyncPipelineUseCaseProtocolMock()
        syncPipeline.underlyingProgress = progress.stream
        let resetProgress = TestStreamSource<SyncedFlagsResetProgress>()
        let resetSyncedFlagsUseCase = ResetSyncedFlagsUseCaseProtocolMock()
        resetSyncedFlagsUseCase.underlyingProgress = resetProgress.stream
        let sut = SyncSettingsScreenViewModel(
            stateUseCase: stateUseCase,
            syncPipeline: syncPipeline,
            resetSyncedFlagsUseCase: resetSyncedFlagsUseCase
        )
        #expect(await connectionState.waitForSubscription())
        #expect(await discoveredFiles.waitForSubscription())
        #expect(await lastSyncDate.waitForSubscription())
        #expect(await progress.waitForSubscription())
        #expect(await resetProgress.waitForSubscription())
        return Fixture(
            sut: sut,
            syncPipeline: syncPipeline,
            resetSyncedFlagsUseCase: resetSyncedFlagsUseCase,
            progress: progress,
            resetProgress: resetProgress,
            connectionState: connectionState,
            discoveredFiles: discoveredFiles,
            lastSyncDate: lastSyncDate
        )
    }
}
