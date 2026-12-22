import Combine
import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct ActivityDetailScreenViewModelTests {
    @Test
    func loadPopulatesDataForDataDeviceWithoutConnection() async {
        let (sut, healthStatsUseCase, graphSeriesUseCase, dataDeviceIdSubject) = makeViewModel()
        let deviceId = UUID().uuidString
        let total = DailyActivityTotal(date: Date(), steps: 100, calories: 50)
        healthStatsUseCase.executeDeviceIdStringNowDateDashboardHealthStatsSnapshotReturnValue =
            DashboardHealthStatsSnapshot(lastHeartRate: nil, heartRateHistory: [], dailyActivity: [total])
        graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReturnValue =
            GraphSeriesSnapshot(metric: .steps, range: .day)

        // No device is ever connected: the fallback data device id drives
        // the load while disconnected.
        dataDeviceIdSubject.send(deviceId)
        await sut.load()

        #expect(sut.dailyActivity == [total])
        #expect(sut.series.count == 4)
        let requests = graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReceivedInvocations
        #expect(requests.count == 4)
        #expect(requests.map { $0.deviceId } == Array(repeating: deviceId, count: 4))
    }

    @Test
    func loadWithoutDataDeviceClearsData() async {
        let (sut, _, _, _) = makeViewModel()
        sut.dailyActivity = [DailyActivityTotal(date: Date(), steps: 100, calories: 50)]
        sut.series = [.steps: GraphSeriesSnapshot(metric: .steps, range: .day)]

        await sut.load()

        #expect(sut.dailyActivity.isEmpty)
        #expect(sut.series.isEmpty)
    }

    private func makeViewModel() -> (
        ActivityDetailScreenViewModel,
        DashboardHealthStatsUseCaseProtocolMock,
        GraphSeriesUseCaseProtocolMock,
        PassthroughSubject<String?, Never>
    ) {
        let dataDeviceIdSubject = PassthroughSubject<String?, Never>()
        let stateUseCase = DashboardStateUseCaseProtocolMock()
        stateUseCase.executeDashboardStateSnapshotReturnValue = DashboardStateSnapshot(
            connectionState: PassthroughSubject<GarminConnectionState, Never>().eraseToAnyPublisher(),
            connectedDevice: PassthroughSubject<GarminDevice?, Never>().eraseToAnyPublisher(),
            bluetoothState: PassthroughSubject<BluetoothState, Never>().eraseToAnyPublisher(),
            dataDeviceId: dataDeviceIdSubject.eraseToAnyPublisher(),
            error: PassthroughSubject<GarminSyncError?, Never>().eraseToAnyPublisher(),
            syncState: PassthroughSubject<GarminSyncState, Never>().eraseToAnyPublisher(),
            discoveredFiles: PassthroughSubject<[GarminSyncFile], Never>().eraseToAnyPublisher(),
            downloadProgress: PassthroughSubject<DownloadProgress?, Never>().eraseToAnyPublisher(),
            batteryLevel: PassthroughSubject<Int?, Never>().eraseToAnyPublisher(),
            lastSyncDate: PassthroughSubject<Date?, Never>().eraseToAnyPublisher()
        )
        let healthStatsUseCase = DashboardHealthStatsUseCaseProtocolMock()
        healthStatsUseCase.executeDeviceIdStringNowDateDashboardHealthStatsSnapshotReturnValue =
            DashboardHealthStatsSnapshot(lastHeartRate: nil, heartRateHistory: [], dailyActivity: [])
        let graphSeriesUseCase = GraphSeriesUseCaseProtocolMock()
        graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReturnValue =
            GraphSeriesSnapshot(metric: .steps, range: .day)
        let sut = ActivityDetailScreenViewModel(
            stateUseCase: stateUseCase,
            healthStatsUseCase: healthStatsUseCase,
            graphSeriesUseCase: graphSeriesUseCase
        )
        return (sut, healthStatsUseCase, graphSeriesUseCase, dataDeviceIdSubject)
    }
}
