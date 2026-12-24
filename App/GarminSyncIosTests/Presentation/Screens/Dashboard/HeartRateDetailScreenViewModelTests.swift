import Foundation
import Testing
@testable import Domain
@testable import Presentation

@MainActor
struct HeartRateDetailScreenViewModelTests {
    @Test
    func loadPopulatesDataForDataDeviceWithoutConnection() async {
        let (sut, healthStatsUseCase, graphSeriesUseCase, dataDeviceIdSubject) = await makeViewModel()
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
        dataDeviceIdSubject.yield(deviceId)
        #expect(await waitUntil { sut.dataDeviceId == deviceId })
        await sut.load()

        #expect(sut.sampleDate == point.timestamp)
        #expect(sut.latestHeartRate == 132)
        #expect(sut.series == series)
        let requests = graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReceivedInvocations
        #expect(requests.map { $0.deviceId } == [deviceId])
        #expect(requests[0].metric == .heartRate)
    }

    @Test
    func loadWithoutDataDeviceClearsData() async {
        let (sut, _, _, _) = await makeViewModel()
        sut.sampleDate = Date()
        sut.latestHeartRate = 132
        sut.series = GraphSeriesSnapshot(metric: .heartRate, range: .day)

        await sut.load()

        #expect(sut.sampleDate == nil)
        #expect(sut.latestHeartRate == nil)
        #expect(sut.series == nil)
    }

    private func makeViewModel() async -> (
        HeartRateDetailScreenViewModel,
        DashboardHealthStatsUseCaseProtocolMock,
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
        #expect(await dataDeviceIdSubject.waitForSubscription())
        return (sut, healthStatsUseCase, graphSeriesUseCase, dataDeviceIdSubject)
    }
}
