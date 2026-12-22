import Combine
import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct HrvDetailScreenViewModelTests {
    @Test
    func loadPopulatesDataForDataDeviceWithoutConnection() async {
        let (sut, myDayStatsUseCase, graphSeriesUseCase, dataDeviceIdSubject) = makeViewModel()
        let deviceId = UUID().uuidString
        let summary = MyDayStatsSnapshot.HrvSummary(lastNightAverage: 48.5)
        myDayStatsUseCase.executeDeviceIdStringNowDateMyDayStatsSnapshotReturnValue = MyDayStatsSnapshot(
            hrv: MyDayStatsSnapshot.HrvStats(summary: summary)
        )
        let series = GraphSeriesSnapshot(metric: .hrv, range: .day)
        graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReturnValue =
            series

        // No device is ever connected: the fallback data device id drives
        // the load while disconnected.
        dataDeviceIdSubject.send(deviceId)
        await sut.load()

        #expect(sut.hrvSummary == summary)
        #expect(sut.series == series)
        let requests = graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReceivedInvocations
        #expect(requests.map { $0.deviceId } == [deviceId])
        #expect(requests[0].metric == .hrv)
    }

    @Test
    func loadWithoutDataDeviceClearsData() async {
        let (sut, _, _, _) = makeViewModel()
        sut.hrvSummary = MyDayStatsSnapshot.HrvSummary(lastNightAverage: 48.5)
        sut.series = GraphSeriesSnapshot(metric: .hrv, range: .day)

        await sut.load()

        #expect(sut.hrvSummary == nil)
        #expect(sut.series == nil)
    }

    private func makeViewModel() -> (
        HrvDetailScreenViewModel,
        MyDayStatsUseCaseProtocolMock,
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
        let myDayStatsUseCase = MyDayStatsUseCaseProtocolMock()
        myDayStatsUseCase.executeDeviceIdStringNowDateMyDayStatsSnapshotReturnValue = MyDayStatsSnapshot()
        let graphSeriesUseCase = GraphSeriesUseCaseProtocolMock()
        graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReturnValue =
            GraphSeriesSnapshot(metric: .hrv, range: .day)
        let sut = HrvDetailScreenViewModel(
            stateUseCase: stateUseCase,
            myDayStatsUseCase: myDayStatsUseCase,
            graphSeriesUseCase: graphSeriesUseCase
        )
        return (sut, myDayStatsUseCase, graphSeriesUseCase, dataDeviceIdSubject)
    }
}
