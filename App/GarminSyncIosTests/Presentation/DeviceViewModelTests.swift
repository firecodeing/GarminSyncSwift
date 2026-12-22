import Combine
import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct DeviceViewModelTests {
    @Test
    func disconnectForwardsToUseCase() {
        let (sut, disconnectUseCase, _, _, _, _, _, _, _, _, _, _, _) = makeViewModel()

        sut.disconnect()

        #expect(disconnectUseCase.executeVoidCallsCount == 1)
    }

    @Test
    func connectionStateUpdatesFromStateUseCase() {
        let (sut, _, _, _, _, connectionStateSubject, _, _, _, _, _, _, _) = makeViewModel()

        connectionStateSubject.send(.reconnecting)

        #expect(sut.connectionState == .reconnecting)
    }

    @Test
    func connectedDeviceUpdatesFromStateUseCase() {
        let (sut, _, _, _, _, _, connectedDeviceSubject, _, _, _, _, _, _) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device")

        connectedDeviceSubject.send(device)

        #expect(sut.connectedDevice == device)
    }

    @Test
    func pipelineProgressUpdatesFromSyncPipeline() {
        let (sut, _, _, _, _, _, _, _, _, _, progressSubject, _, _) = makeViewModel()
        let progress = PipelineProgress(
            stage: .downloadingFiles(total: 5),
            stageFraction: 0.5,
            overallFraction: 0.4
        )

        progressSubject.send(progress)

        #expect(sut.pipelineProgress == progress)
    }

    @Test
    func discoveredFilesUpdatesFromStateUseCase() {
        let (sut, _, _, _, _, _, _, discoveredFilesSubject, _, _, _, _, _) = makeViewModel()
        let files = [GarminSyncFile(name: "Monitoring")]

        discoveredFilesSubject.send(files)

        #expect(sut.discoveredFiles == files)
    }

    @Test
    func batteryLevelUpdatesFromStateUseCase() {
        let (sut, _, _, _, _, _, _, _, batteryLevelSubject, _, _, _, _) = makeViewModel()

        batteryLevelSubject.send(85)

        #expect(sut.batteryLevel == 85)
    }

    @Test
    func lastSyncDateUpdatesFromStateUseCase() {
        let (sut, _, _, _, _, _, _, _, _, lastSyncDateSubject, _, _, _) = makeViewModel()
        let date = Date()

        lastSyncDateSubject.send(date)

        #expect(sut.lastSyncDate == date)
    }

    @Test
    func syncForwardsToSyncPipeline() {
        let (sut, _, syncPipeline, _, _, _, _, _, _, _, _, _, _) = makeViewModel()

        sut.sync()

        #expect(syncPipeline.executeVoidCallsCount == 1)
    }

    @Test
    func isSyncBusyReturnsTrueWhenPipelineActive() {
        let (sut, _, _, _, _, _, _, _, _, _, progressSubject, _, _) = makeViewModel()
        let progress = PipelineProgress(
            stage: .downloadingFiles(total: 5),
            stageFraction: 0.5,
            overallFraction: 0.4
        )

        progressSubject.send(progress)

        #expect(sut.isSyncBusy == true)
    }

    @Test
    func isSyncBusyReturnsFalseWhenPipelineIdle() {
        let (sut, _, _, _, _, _, _, _, _, _, _, _, _) = makeViewModel()

        #expect(sut.isSyncBusy == false)
    }

    @Test
    func startLiveMetricsForwardsToUseCase() {
        let (sut, _, _, liveSessionUseCase, _, _, _, _, _, _, _, _, _) = makeViewModel()

        sut.startLiveMetrics()

        #expect(liveSessionUseCase.startVoidCallsCount == 1)
    }

    @Test
    func stopLiveMetricsForwardsToUseCase() {
        let (sut, _, _, liveSessionUseCase, _, _, _, _, _, _, _, _, _) = makeViewModel()

        sut.stopLiveMetrics()

        #expect(liveSessionUseCase.stopVoidCallsCount == 1)
    }

    @Test
    func isLiveMetricsActiveUpdatesFromUseCase() {
        let (sut, _, _, _, _, _, _, _, _, _, _, isActiveSubject, _) = makeViewModel()

        isActiveSubject.send(true)

        #expect(sut.isLiveMetricsActive == true)
    }

    @Test
    func statsLoadWhenDeviceConnects() async {
        let (sut, _, _, _, healthStatsUseCase, _, connectedDeviceSubject, _, _, _, _, _, _) = makeViewModel()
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
        #expect(sut.heartRateHistory == [point])
        #expect(sut.dailyActivity.count == 1)
        let calls = healthStatsUseCase.executeDeviceIdStringNowDateDashboardHealthStatsSnapshotReceivedInvocations
        #expect(calls.map { $0.deviceId } == [device.id.uuidString])
    }

    @Test
    func statsStayEmptyWhenUseCaseReturnsEmptySnapshot() async {
        let (sut, _, _, _, _, _, connectedDeviceSubject, _, _, _, _, _, _) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device")

        connectedDeviceSubject.send(device)
        await waitUntil { sut.connectedDevice != nil }

        #expect(sut.lastHeartRate == nil)
        #expect(sut.heartRateHistory.isEmpty)
        #expect(sut.dailyActivity.isEmpty)
    }

    @Test
    func statsClearedWhenDeviceDisconnects() async {
        let (sut, _, _, _, healthStatsUseCase, _, connectedDeviceSubject, _, _, _, _, _, _) = makeViewModel()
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
        #expect(sut.heartRateHistory.isEmpty)
        #expect(sut.dailyActivity.isEmpty)
    }

    @Test
    func statsReloadWhenSyncPipelineCompletes() async {
        let (
            sut,
            _,
            _,
            _,
            healthStatsUseCase,
            _,
            connectedDeviceSubject,
            _,
            _,
            _,
            progressSubject,
            _,
            _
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
        let (sut, _, _, _, healthStatsUseCase, _, connectedDeviceSubject, _, _, _, _, _, _) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device")
        connectedDeviceSubject.send(device)
        await waitUntil { healthStatsUseCase.executeDeviceIdStringNowDateDashboardHealthStatsSnapshotCallsCount == 1 }

        sut.loadHealthStats()

        await waitUntil { healthStatsUseCase.executeDeviceIdStringNowDateDashboardHealthStatsSnapshotCallsCount == 2 }
        #expect(healthStatsUseCase.executeDeviceIdStringNowDateDashboardHealthStatsSnapshotCallsCount == 2)
    }

    @Test
    func myDayStatsLoadWhenDeviceConnects() async {
        let (sut, _, _, _, _, _, connectedDeviceSubject, _, _, _, _, _, myDayStatsUseCase) = makeViewModel()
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
        let (sut, _, _, _, _, _, connectedDeviceSubject, _, _, _, _, _, myDayStatsUseCase) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device")
        let snapshot = MyDayStatsSnapshot(lastSyncDate: Date())
        myDayStatsUseCase.executeDeviceIdStringNowDateMyDayStatsSnapshotReturnValue = snapshot
        connectedDeviceSubject.send(device)
        await waitUntil { sut.myDayStats == snapshot }

        connectedDeviceSubject.send(nil)

        #expect(sut.myDayStats == MyDayStatsSnapshot())
    }

    private func waitUntil(_ condition: () -> Bool) async {
        var remaining = 200
        while remaining > 0 && !condition() {
            try? await Task.sleep(for: .milliseconds(10))
            remaining -= 1
        }
    }

    private func makeViewModel() -> (
        DeviceViewModel,
        DisconnectGarminDeviceUseCaseProtocolMock,
        SyncPipelineUseCaseProtocolMock,
        LiveSessionUseCaseProtocolMock,
        DashboardHealthStatsUseCaseProtocolMock,
        PassthroughSubject<GarminConnectionState, Never>,
        PassthroughSubject<GarminDevice?, Never>,
        PassthroughSubject<[GarminSyncFile], Never>,
        PassthroughSubject<Int?, Never>,
        PassthroughSubject<Date?, Never>,
        PassthroughSubject<PipelineProgress, Never>,
        CurrentValueSubject<Bool, Never>,
        MyDayStatsUseCaseProtocolMock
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
        let disconnectUseCase = DisconnectGarminDeviceUseCaseProtocolMock()
        let progressSubject = PassthroughSubject<PipelineProgress, Never>()
        let syncPipeline = SyncPipelineUseCaseProtocolMock()
        syncPipeline.underlyingProgress = progressSubject.eraseToAnyPublisher()
        let isActiveSubject = CurrentValueSubject<Bool, Never>(false)
        let liveSessionUseCase = LiveSessionUseCaseProtocolMock()
        liveSessionUseCase.underlyingIsActive = isActiveSubject.eraseToAnyPublisher()
        let healthStatsUseCase = DashboardHealthStatsUseCaseProtocolMock()
        let emptySnapshot = DashboardHealthStatsSnapshot(
            lastHeartRate: nil,
            heartRateHistory: [],
            dailyActivity: []
        )
        healthStatsUseCase.executeDeviceIdStringNowDateDashboardHealthStatsSnapshotReturnValue = emptySnapshot
        let myDayStatsUseCase = MyDayStatsUseCaseProtocolMock()
        myDayStatsUseCase.executeDeviceIdStringNowDateMyDayStatsSnapshotReturnValue = MyDayStatsSnapshot()
        let sut = DeviceViewModel(
            stateUseCase: stateUseCase,
            disconnectUseCase: disconnectUseCase,
            syncPipeline: syncPipeline,
            liveSessionUseCase: liveSessionUseCase,
            healthStatsUseCase: healthStatsUseCase,
            myDayStatsUseCase: myDayStatsUseCase
        )
        return (
            sut, disconnectUseCase, syncPipeline, liveSessionUseCase, healthStatsUseCase,
            connectionStateSubject, connectedDeviceSubject, discoveredFilesSubject,
            batteryLevelSubject, lastSyncDateSubject, progressSubject, isActiveSubject,
            myDayStatsUseCase
        )
    }
}
