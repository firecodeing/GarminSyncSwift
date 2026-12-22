import Combine
import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct DashboardScreenViewModelTests {
    @Test
    func connectionStateUpdatesFromStateUseCase() {
        let (sut, _, _, _, connectionStateSubject, _, _, _) = makeViewModel()

        connectionStateSubject.send(.reconnecting)

        #expect(sut.connectionState == .reconnecting)
    }

    @Test
    func connectedDeviceUpdatesFromStateUseCase() {
        let (sut, _, _, _, _, connectedDeviceSubject, _, _) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device")

        connectedDeviceSubject.send(device)

        #expect(sut.connectedDevice == device)
    }

    @Test
    func errorMessageUpdatesFromStateUseCaseAndDismissClears() {
        let (sut, _, _, _, _, _, errorSubject, _) = makeViewModel()

        errorSubject.send(.connectionFailed(deviceName: "Test Device"))
        #expect(sut.errorMessage == "Failed to connect to Test Device")

        sut.dismissError()
        #expect(sut.errorMessage == nil)
    }

    @Test
    func pipelineProgressUpdatesFromSyncPipeline() {
        let (sut, _, _, _, _, _, _, progressSubject) = makeViewModel()
        let progress = PipelineProgress(
            stage: .downloadingFiles(total: 5, current: nil, completed: 0),
            stageFraction: 0.5,
            overallFraction: 0.4
        )

        progressSubject.send(progress)

        #expect(sut.pipelineProgress == progress)
    }

    @Test
    func errorMessageSetWhenPipelineFails() {
        let (sut, _, _, _, _, _, _, progressSubject) = makeViewModel()

        progressSubject.send(PipelineProgress(
            stage: .failed(.connectionFailed(deviceName: "Test Device")),
            stageFraction: 0,
            overallFraction: 0.5
        ))

        #expect(sut.errorMessage == "Failed to connect to Test Device")
    }

    @Test
    func syncForwardsToSyncPipeline() {
        let (sut, syncPipeline, _, _, _, _, _, _) = makeViewModel()

        sut.sync()

        #expect(syncPipeline.executeVoidCallsCount == 1)
    }

    @Test
    func isSyncBusyReturnsTrueWhenPipelineActive() {
        let (sut, _, _, _, _, _, _, progressSubject) = makeViewModel()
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
        let (sut, _, _, _, _, _, _, _) = makeViewModel()

        #expect(sut.isSyncBusy == false)
    }

    @Test
    func syncDisabledWhenDisconnectedOrBusy() {
        let (sut, _, _, _, connectionStateSubject, _, _, progressSubject) = makeViewModel()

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
    func statsLoadWhenDeviceConnects() async {
        let (sut, _, healthStatsUseCase, _, _, connectedDeviceSubject, _, _) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device")
        let point = HeartRatePoint(timestamp: Date(), heartRate: 132)
        let snapshot = DashboardHealthStatsSnapshot(
            lastHeartRate: point,
            heartRateHistory: [point],
            dailyActivity: [DailyActivityTotal(
                date: Date(), steps: 100, calories: 50, activeCalories: 30,
                moderateMinutes: 10, vigorousMinutes: 2, distance: 800, ascent: 25
            )]
        )
        healthStatsUseCase.executeDeviceIdStringNowDateDashboardHealthStatsSnapshotReturnValue = snapshot

        connectedDeviceSubject.send(device)
        await waitUntil { sut.lastHeartRate == point }

        #expect(sut.lastHeartRate == point)
        #expect(sut.dailyActivity.count == 1)
        let calls = healthStatsUseCase.executeDeviceIdStringNowDateDashboardHealthStatsSnapshotReceivedInvocations
        #expect(calls.map { $0.deviceId } == [device.id.uuidString])
    }

    @Test
    func statsStayEmptyWhenUseCaseReturnsEmptySnapshot() async {
        let (sut, _, _, _, _, connectedDeviceSubject, _, _) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device")

        connectedDeviceSubject.send(device)
        await waitUntil { sut.connectedDevice != nil }

        #expect(sut.lastHeartRate == nil)
        #expect(sut.dailyActivity.isEmpty)
    }

    @Test
    func statsClearedWhenDeviceDisconnects() async {
        let (sut, _, healthStatsUseCase, _, _, connectedDeviceSubject, _, _) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device")
        let point = HeartRatePoint(timestamp: Date(), heartRate: 132)
        let snapshot = DashboardHealthStatsSnapshot(
            lastHeartRate: point,
            heartRateHistory: [point],
            dailyActivity: []
        )
        healthStatsUseCase.executeDeviceIdStringNowDateDashboardHealthStatsSnapshotReturnValue = snapshot
        connectedDeviceSubject.send(device)
        await waitUntil { sut.lastHeartRate == point }

        connectedDeviceSubject.send(nil)

        #expect(sut.lastHeartRate == nil)
        #expect(sut.dailyActivity.isEmpty)
    }

    @Test
    func statsReloadWhenSyncPipelineCompletes() async {
        let (
            sut, _, healthStatsUseCase, _, _, connectedDeviceSubject, _, progressSubject
        ) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device")
        connectedDeviceSubject.send(device)
        await waitUntil { healthStatsUseCase.executeDeviceIdStringNowDateDashboardHealthStatsSnapshotCallsCount == 1 }

        progressSubject.send(PipelineProgress(
            stage: .completed,
            stageFraction: 1,
            overallFraction: 1
        ))

        await waitUntil { healthStatsUseCase.executeDeviceIdStringNowDateDashboardHealthStatsSnapshotCallsCount == 2 }
        #expect(healthStatsUseCase.executeDeviceIdStringNowDateDashboardHealthStatsSnapshotCallsCount == 2)
    }

    @Test
    func statsLoadOnDemand() async {
        let (sut, _, healthStatsUseCase, _, _, connectedDeviceSubject, _, _) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device")
        connectedDeviceSubject.send(device)
        await waitUntil { healthStatsUseCase.executeDeviceIdStringNowDateDashboardHealthStatsSnapshotCallsCount == 1 }

        sut.loadHealthStats()

        await waitUntil { healthStatsUseCase.executeDeviceIdStringNowDateDashboardHealthStatsSnapshotCallsCount == 2 }
        #expect(healthStatsUseCase.executeDeviceIdStringNowDateDashboardHealthStatsSnapshotCallsCount == 2)
    }

    @Test
    func myDayStatsLoadWhenDeviceConnects() async {
        let (sut, _, _, myDayStatsUseCase, _, connectedDeviceSubject, _, _) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device")
        let snapshot = MyDayStatsSnapshot(
            lastSyncDate: Date(),
            sleep: MyDayStatsSnapshot.SleepStats(
                session: MyDayStatsSnapshot.SleepSession(
                    startDate: Date(),
                    endDate: nil,
                    deepDuration: 3_600,
                    lightDuration: 7_200,
                    remDuration: 5_400,
                    awakeDuration: 600,
                    overallScore: 84
                )
            )
        )
        myDayStatsUseCase.executeDeviceIdStringNowDateMyDayStatsSnapshotReturnValue = snapshot

        connectedDeviceSubject.send(device)
        await waitUntil { sut.myDayStats == snapshot }

        #expect(sut.myDayStats == snapshot)
        let calls = myDayStatsUseCase.executeDeviceIdStringNowDateMyDayStatsSnapshotReceivedInvocations
        #expect(calls.map { $0.deviceId } == [device.id.uuidString])
    }

    @Test
    func myDayStatsClearedWhenDeviceDisconnects() async {
        let (sut, _, _, myDayStatsUseCase, _, connectedDeviceSubject, _, _) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device")
        let snapshot = MyDayStatsSnapshot(lastSyncDate: Date())
        myDayStatsUseCase.executeDeviceIdStringNowDateMyDayStatsSnapshotReturnValue = snapshot
        connectedDeviceSubject.send(device)
        await waitUntil { sut.myDayStats == snapshot }

        connectedDeviceSubject.send(nil)

        #expect(sut.myDayStats == MyDayStatsSnapshot())
    }

    @Test
    func latestActivityTotalReturnsLatestDayWithSyncedData() {
        let (sut, _, _, _, _, _, _, _) = makeViewModel()
        let older = DailyActivityTotal(date: Date(), steps: nil, calories: nil)
        let latest = DailyActivityTotal(date: Date(), steps: 100, calories: 50)

        sut.dailyActivity = [older, latest]

        #expect(sut.latestActivityTotal == latest)
    }

    @Test
    func latestActivityTotalIsNilWithoutSyncedData() {
        let (sut, _, _, _, _, _, _, _) = makeViewModel()

        #expect(sut.latestActivityTotal == nil)
    }

    @Test
    func stageSummaryFormatsCompactDurations() {
        let (sut, _, _, _, _, _, _, _) = makeViewModel()
        let session = MyDayStatsSnapshot.SleepSession(
            startDate: Date(),
            endDate: nil,
            deepDuration: 3_600,
            lightDuration: 14_700,
            remDuration: 5_880,
            awakeDuration: 600,
            overallScore: nil
        )

        #expect(sut.stageSummary(for: session) == "deep 1h00m · light 4h05m · rem 1h38m")
    }

    private func waitUntil(_ condition: () -> Bool) async {
        var remaining = 200
        while remaining > 0 && !condition() {
            try? await Task.sleep(for: .milliseconds(10))
            remaining -= 1
        }
    }

    private func makeViewModel() -> (
        DashboardScreenViewModel,
        SyncPipelineUseCaseProtocolMock,
        DashboardHealthStatsUseCaseProtocolMock,
        MyDayStatsUseCaseProtocolMock,
        PassthroughSubject<GarminConnectionState, Never>,
        PassthroughSubject<GarminDevice?, Never>,
        PassthroughSubject<GarminSyncError?, Never>,
        PassthroughSubject<PipelineProgress, Never>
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
        let healthStatsUseCase = DashboardHealthStatsUseCaseProtocolMock()
        healthStatsUseCase
            .executeDeviceIdStringNowDateDashboardHealthStatsSnapshotReturnValue = DashboardHealthStatsSnapshot(
                lastHeartRate: nil,
                heartRateHistory: [],
                dailyActivity: []
            )
        let myDayStatsUseCase = MyDayStatsUseCaseProtocolMock()
        myDayStatsUseCase.executeDeviceIdStringNowDateMyDayStatsSnapshotReturnValue = MyDayStatsSnapshot()
        let sut = DashboardScreenViewModel(
            stateUseCase: stateUseCase,
            syncPipeline: syncPipeline,
            healthStatsUseCase: healthStatsUseCase,
            myDayStatsUseCase: myDayStatsUseCase
        )
        return (
            sut, syncPipeline, healthStatsUseCase, myDayStatsUseCase,
            connectionStateSubject, connectedDeviceSubject, errorSubject, progressSubject
        )
    }
}
