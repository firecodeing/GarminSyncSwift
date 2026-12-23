import Foundation
import Testing
@testable import Domain
@testable import Presentation

@MainActor
struct BodyBatteryDetailScreenViewModelTests {
    @Test
    func loadPopulatesDataForDataDeviceWithoutConnection() async {
        let (sut, myDayStatsUseCase, graphSeriesUseCase, dataDeviceIdSubject) = await makeViewModel()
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
        dataDeviceIdSubject.yield(deviceId)
        #expect(await waitUntil { sut.dataDeviceId == deviceId })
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
        let (sut, _, _, _) = await makeViewModel()
        sut.currentLevel = 72
        sut.series = GraphSeriesSnapshot(metric: .bodyBattery, range: .day)

        await sut.load()

        #expect(sut.currentLevel == nil)
        #expect(sut.series == nil)
    }

    private func makeViewModel() async -> (
        BodyBatteryDetailScreenViewModel,
        MyDayStatsUseCaseProtocolMock,
        GraphSeriesUseCaseProtocolMock,
        TestStreamSource<String?>
    ) {
        let dataDeviceIdSubject = TestStreamSource<String?>()
        let stateUseCase = DashboardStateUseCaseProtocolMock()
        stateUseCase.executeDashboardStateSnapshotReturnValue = DashboardStateSnapshot(
            connectionState: AsyncStream { _ in },
            connectedDevice: AsyncStream { _ in },
            bluetoothState: AsyncStream { _ in },
            dataDeviceId: dataDeviceIdSubject.stream,
            error: AsyncStream { _ in },
            syncState: AsyncStream { _ in },
            discoveredFiles: AsyncStream { _ in },
            downloadProgress: AsyncStream { _ in },
            batteryLevel: AsyncStream { _ in },
            lastSyncDate: AsyncStream { _ in }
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
        #expect(await dataDeviceIdSubject.waitForSubscription())
        return (sut, myDayStatsUseCase, graphSeriesUseCase, dataDeviceIdSubject)
    }
}
