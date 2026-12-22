import Combine
import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct DeviceViewModelTests {
    @Test
    func disconnectForwardsToUseCase() {
        let (sut, disconnectUseCase, _, _, _, _, _, _, _, _, _, _, _, _) = makeViewModel()

        sut.disconnect()

        #expect(disconnectUseCase.executeVoidCallsCount == 1)
    }

    @Test
    func connectionStateUpdatesFromStateUseCase() {
        let (sut, _, _, _, _, connectionStateSubject, _, _, _, _, _, _, _, _) = makeViewModel()

        connectionStateSubject.send(.reconnecting)

        #expect(sut.connectionState == .reconnecting)
    }

    @Test
    func connectedDeviceUpdatesFromStateUseCase() {
        let (sut, _, _, _, _, _, connectedDeviceSubject, _, _, _, _, _, _, _) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device")

        connectedDeviceSubject.send(device)

        #expect(sut.connectedDevice == device)
    }

    @Test
    func pipelineProgressUpdatesFromSyncPipeline() {
        let (sut, _, _, _, _, _, _, _, _, _, progressSubject, _, _, _) = makeViewModel()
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
        let (sut, _, _, _, _, _, _, discoveredFilesSubject, _, _, _, _, _, _) = makeViewModel()
        let files = [GarminSyncFile(name: "Monitoring")]

        discoveredFilesSubject.send(files)

        #expect(sut.discoveredFiles == files)
    }

    @Test
    func batteryLevelUpdatesFromStateUseCase() {
        let (sut, _, _, _, _, _, _, _, batteryLevelSubject, _, _, _, _, _) = makeViewModel()

        batteryLevelSubject.send(85)

        #expect(sut.batteryLevel == 85)
    }

    @Test
    func lastSyncDateUpdatesFromStateUseCase() {
        let (sut, _, _, _, _, _, _, _, _, lastSyncDateSubject, _, _, _, _) = makeViewModel()
        let date = Date()

        lastSyncDateSubject.send(date)

        #expect(sut.lastSyncDate == date)
    }

    @Test
    func syncForwardsToSyncPipeline() {
        let (sut, _, syncPipeline, _, _, _, _, _, _, _, _, _, _, _) = makeViewModel()

        sut.sync()

        #expect(syncPipeline.executeVoidCallsCount == 1)
    }

    @Test
    func stopSyncForwardsToSyncPipeline() {
        let (sut, _, syncPipeline, _, _, _, _, _, _, _, _, _, _, _) = makeViewModel()

        sut.stopSync()

        #expect(syncPipeline.stopSyncVoidCallsCount == 1)
    }

    @Test
    func isSyncBusyReturnsTrueWhenPipelineActive() {
        let (sut, _, _, _, _, _, _, _, _, _, progressSubject, _, _, _) = makeViewModel()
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
        let (sut, _, _, _, _, _, _, _, _, _, _, _, _, _) = makeViewModel()

        #expect(sut.isSyncBusy == false)
    }

    @Test
    func startLiveMetricsForwardsToUseCase() {
        let (sut, _, _, liveSessionUseCase, _, _, _, _, _, _, _, _, _, _) = makeViewModel()

        sut.startLiveMetrics()

        #expect(liveSessionUseCase.startVoidCallsCount == 1)
    }

    @Test
    func stopLiveMetricsForwardsToUseCase() {
        let (sut, _, _, liveSessionUseCase, _, _, _, _, _, _, _, _, _, _) = makeViewModel()

        sut.stopLiveMetrics()

        #expect(liveSessionUseCase.stopVoidCallsCount == 1)
    }

    @Test
    func isLiveMetricsActiveUpdatesFromUseCase() {
        let (sut, _, _, _, _, _, _, _, _, _, _, isActiveSubject, _, _) = makeViewModel()

        isActiveSubject.send(true)

        #expect(sut.isLiveMetricsActive == true)
    }

    @Test
    func statsLoadWhenDeviceConnects() async {
        let (sut, _, _, _, healthStatsUseCase, _, connectedDeviceSubject, _, _, _, _, _, _, _) = makeViewModel()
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
        let (sut, _, _, _, _, _, connectedDeviceSubject, _, _, _, _, _, _, _) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device")

        connectedDeviceSubject.send(device)
        await waitUntil { sut.connectedDevice != nil }

        #expect(sut.lastHeartRate == nil)
        #expect(sut.heartRateHistory.isEmpty)
        #expect(sut.dailyActivity.isEmpty)
    }

    @Test
    func statsClearedWhenDeviceDisconnects() async {
        let (sut, _, _, _, healthStatsUseCase, _, connectedDeviceSubject, _, _, _, _, _, _, _) = makeViewModel()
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
        let (sut, _, _, _, healthStatsUseCase, _, connectedDeviceSubject, _, _, _, _, _, _, _) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device")
        connectedDeviceSubject.send(device)
        await waitUntil { healthStatsUseCase.executeDeviceIdStringNowDateDashboardHealthStatsSnapshotCallsCount == 1 }

        sut.loadHealthStats()

        await waitUntil { healthStatsUseCase.executeDeviceIdStringNowDateDashboardHealthStatsSnapshotCallsCount == 2 }
        #expect(healthStatsUseCase.executeDeviceIdStringNowDateDashboardHealthStatsSnapshotCallsCount == 2)
    }

    @Test
    func myDayStatsLoadWhenDeviceConnects() async {
        let (sut, _, _, _, _, _, connectedDeviceSubject, _, _, _, _, _, myDayStatsUseCase, _) = makeViewModel()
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
        let (sut, _, _, _, _, _, connectedDeviceSubject, _, _, _, _, _, myDayStatsUseCase, _) = makeViewModel()
        let device = GarminDevice(id: UUID(), name: "Test Device")
        let snapshot = MyDayStatsSnapshot(lastSyncDate: Date())
        myDayStatsUseCase.executeDeviceIdStringNowDateMyDayStatsSnapshotReturnValue = snapshot
        connectedDeviceSubject.send(device)
        await waitUntil { sut.myDayStats == snapshot }

        connectedDeviceSubject.send(nil)

        #expect(sut.myDayStats == MyDayStatsSnapshot())
    }

    @Test
    func loadGraphSeriesReturnsNilWhenNoDeviceConnected() async {
        let (sut, _, _) = makeViewModelWithGraphSeries()

        let result = await sut.loadGraphSeries(metric: .heartRate, range: .day, now: Date())

        #expect(result == nil)
    }

    @Test
    func loadGraphSeriesForwardsToUseCaseForConnectedDevice() async throws {
        let (sut, graphSeriesUseCase, connectedDeviceSubject) = makeViewModelWithGraphSeries()
        let device = GarminDevice(id: UUID(), name: "Test Device")
        let snapshot = GraphSeriesSnapshot(
            metric: .hrv,
            range: .week,
            points: [GraphSeriesSnapshot.Point(date: Date(), value: 42)]
        )
        graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReturnValue =
            snapshot
        connectedDeviceSubject.send(device)
        let now = Date()

        let result = await sut.loadGraphSeries(metric: .hrv, range: .week, now: now)

        #expect(result == snapshot)
        let request = try #require(graphSeriesUseCase.lastGraphSeriesRequest)
        #expect(request.deviceId == device.id.uuidString)
        #expect(request.metric == .hrv)
        #expect(request.range == .week)
        #expect(request.now == now)
    }

    private func waitUntil(_ condition: () -> Bool) async {
        var remaining = 200
        while remaining > 0 && !condition() {
            try? await Task.sleep(for: .milliseconds(10))
            remaining -= 1
        }
    }

    @Test
    func resetSyncedFlagsForwardsToUseCase() {
        let (sut, _, _, _, _, _, _, _, _, _, _, _, _, resetSyncedFlagsUseCase) = makeViewModel()

        sut.resetSyncedFlags()

        #expect(resetSyncedFlagsUseCase.executeVoidCallsCount == 1)
    }

    @Test
    func stopDisabledOnlyWhileSyncIsNotBusy() {
        let (sut, _, _, _, _, _, _, _, _, _, progressSubject, _, _, _) = makeViewModel()

        progressSubject.send(
            PipelineProgress(stage: .idle, stageFraction: 0, overallFraction: 0)
        )
        #expect(sut.stopDisabled)

        progressSubject.send(
            PipelineProgress(
                stage: .downloadingFiles(total: 5, current: nil, completed: 0),
                stageFraction: 0.5,
                overallFraction: 0.4
            )
        )
        #expect(!sut.stopDisabled)

        progressSubject.send(
            PipelineProgress(stage: .completed, stageFraction: 1, overallFraction: 1)
        )
        #expect(sut.stopDisabled)
    }

    @Test
    func syncDisabledWhenDisconnectedOrBusy() {
        let (sut, _, _, _, _, connectionStateSubject, _, _, _, _, progressSubject, _, _, _) =
            makeViewModel()

        connectionStateSubject.send(.disconnected)
        progressSubject.send(
            PipelineProgress(stage: .idle, stageFraction: 0, overallFraction: 0)
        )
        #expect(sut.syncDisabled)

        connectionStateSubject.send(.connected)
        progressSubject.send(
            PipelineProgress(stage: .idle, stageFraction: 0, overallFraction: 0)
        )
        #expect(!sut.syncDisabled)

        connectionStateSubject.send(.connected)
        progressSubject.send(
            PipelineProgress(
                stage: .downloadingFiles(total: 5, current: nil, completed: 0),
                stageFraction: 0.5,
                overallFraction: 0.4
            )
        )
        #expect(sut.syncDisabled)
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
        MyDayStatsUseCaseProtocolMock,
        ResetSyncedFlagsUseCaseProtocolMock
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
        let graphSeriesUseCase = GraphSeriesUseCaseProtocolMock()
        graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReturnValue =
            GraphSeriesSnapshot(
                metric: .heartRate,
                range: .day
            )
        let resetSyncedFlagsUseCase = ResetSyncedFlagsUseCaseProtocolMock()
        let sut = DeviceViewModel(
            stateUseCase: stateUseCase,
            disconnectUseCase: disconnectUseCase,
            syncPipeline: syncPipeline,
            resetSyncedFlagsUseCase: resetSyncedFlagsUseCase,
            liveSessionUseCase: liveSessionUseCase,
            healthStatsUseCase: healthStatsUseCase,
            myDayStatsUseCase: myDayStatsUseCase,
            graphSeriesUseCase: graphSeriesUseCase
        )
        return (
            sut, disconnectUseCase, syncPipeline, liveSessionUseCase, healthStatsUseCase,
            connectionStateSubject, connectedDeviceSubject, discoveredFilesSubject,
            batteryLevelSubject, lastSyncDateSubject, progressSubject, isActiveSubject,
            myDayStatsUseCase,
            resetSyncedFlagsUseCase
        )
    }

    /// Variant of ``makeViewModel()`` that also exposes the graph series
    /// use case mock and the connected-device subject, for the range-loader
    /// tests.
    private func makeViewModelWithGraphSeries() -> (
        DeviceViewModel,
        GraphSeriesUseCaseProtocolMock,
        PassthroughSubject<GarminDevice?, Never>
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
        healthStatsUseCase
            .executeDeviceIdStringNowDateDashboardHealthStatsSnapshotReturnValue = DashboardHealthStatsSnapshot(
                lastHeartRate: nil,
                heartRateHistory: [],
                dailyActivity: []
            )
        let myDayStatsUseCase = MyDayStatsUseCaseProtocolMock()
        myDayStatsUseCase.executeDeviceIdStringNowDateMyDayStatsSnapshotReturnValue = MyDayStatsSnapshot()
        let graphSeriesUseCase = GraphSeriesUseCaseProtocolMock()
        graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReturnValue =
            GraphSeriesSnapshot(
                metric: .heartRate,
                range: .day
            )
        let resetSyncedFlagsUseCase = ResetSyncedFlagsUseCaseProtocolMock()
        let sut = DeviceViewModel(
            stateUseCase: stateUseCase,
            disconnectUseCase: disconnectUseCase,
            syncPipeline: syncPipeline,
            resetSyncedFlagsUseCase: resetSyncedFlagsUseCase,
            liveSessionUseCase: liveSessionUseCase,
            healthStatsUseCase: healthStatsUseCase,
            myDayStatsUseCase: myDayStatsUseCase,
            graphSeriesUseCase: graphSeriesUseCase
        )
        return (sut, graphSeriesUseCase, connectedDeviceSubject)
    }
}

extension GraphSeriesUseCaseProtocolMock {
    /// Short-name accessor for the generated last-request arguments, whose
    /// Sourcery property name exceeds the line-length limit.
    fileprivate var lastGraphSeriesRequest: (
        deviceId: String,
        metric: GraphSeriesSnapshot.Metric,
        range: GraphRange,
        now: Date
    )? {
        executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReceivedArguments
    }
}
