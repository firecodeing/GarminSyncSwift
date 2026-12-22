import Combine
import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct BodyBatteryDetailScreenViewModelTests {
    @Test
    func loadPopulatesDataForDataDeviceWithoutConnection() async {
        let (sut, myDayStatsUseCase, graphSeriesUseCase, dataDeviceIdSubject) = makeViewModel()
        let deviceId = UUID().uuidString
        myDayStatsUseCase.executeDeviceIdStringNowDateMyDayStatsSnapshotReturnValue = MyDayStatsSnapshot(
            bodyBattery: MyDayStatsSnapshot.BodyBatteryStats(currentLevel: 72)
        )
        let series = GraphSeriesSnapshot(metric: .bodyBattery, range: .day)
        graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReturnValue =
            series

        // No device is ever connected: the fallback data device id drives
        // the load while disconnected.
        dataDeviceIdSubject.send(deviceId)
        await sut.load()

        #expect(sut.currentLevel == 72)
        #expect(sut.series == series)
        let requests = graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReceivedInvocations
        #expect(requests.map { $0.deviceId } == [deviceId])
        #expect(requests[0].metric == .bodyBattery)
    }

    @Test
    func loadWithoutDataDeviceClearsData() async {
        let (sut, _, _, _) = makeViewModel()
        sut.currentLevel = 72
        sut.series = GraphSeriesSnapshot(metric: .bodyBattery, range: .day)

        await sut.load()

        #expect(sut.currentLevel == nil)
        #expect(sut.series == nil)
    }

    private func makeViewModel() -> (
        BodyBatteryDetailScreenViewModel,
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
            GraphSeriesSnapshot(metric: .bodyBattery, range: .day)
        let sut = BodyBatteryDetailScreenViewModel(
            stateUseCase: stateUseCase,
            myDayStatsUseCase: myDayStatsUseCase,
            graphSeriesUseCase: graphSeriesUseCase
        )
        return (sut, myDayStatsUseCase, graphSeriesUseCase, dataDeviceIdSubject)
    }
}
