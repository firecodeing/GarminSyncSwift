import Combine
import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct HeartRateDetailScreenViewModelTests {
    @Test
    func loadPopulatesDataForDataDeviceWithoutConnection() async {
        let (sut, healthStatsUseCase, graphSeriesUseCase, dataDeviceIdSubject) = makeViewModel()
        let deviceId = UUID().uuidString
        let point = HeartRatePoint(timestamp: Date(), heartRate: 132)
        healthStatsUseCase.executeDeviceIdStringNowDateDashboardHealthStatsSnapshotReturnValue =
            DashboardHealthStatsSnapshot(lastHeartRate: point, heartRateHistory: [point], dailyActivity: [])
        let series = GraphSeriesSnapshot(metric: .heartRate, range: .day)
        graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReturnValue =
            series

        // No device is ever connected: the fallback data device id drives
        // the load while disconnected.
        dataDeviceIdSubject.send(deviceId)
        await sut.load()

        #expect(sut.sampleDate == point.timestamp)
        #expect(sut.series == series)
        let requests = graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReceivedInvocations
        #expect(requests.map { $0.deviceId } == [deviceId])
        #expect(requests[0].metric == .heartRate)
    }

    @Test
    func loadWithoutDataDeviceClearsData() async {
        let (sut, _, _, _) = makeViewModel()
        sut.sampleDate = Date()
        sut.series = GraphSeriesSnapshot(metric: .heartRate, range: .day)

        await sut.load()

        #expect(sut.sampleDate == nil)
        #expect(sut.series == nil)
    }

    private func makeViewModel() -> (
        HeartRateDetailScreenViewModel,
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
            GraphSeriesSnapshot(metric: .heartRate, range: .day)
        let sut = HeartRateDetailScreenViewModel(
            stateUseCase: stateUseCase,
            healthStatsUseCase: healthStatsUseCase,
            graphSeriesUseCase: graphSeriesUseCase
        )
        return (sut, healthStatsUseCase, graphSeriesUseCase, dataDeviceIdSubject)
    }
}
