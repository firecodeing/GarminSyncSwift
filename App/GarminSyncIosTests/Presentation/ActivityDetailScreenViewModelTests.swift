import Foundation
import Testing
@testable import Domain
@testable import Presentation

@MainActor
struct ActivityDetailScreenViewModelTests {
    private struct Fixture {
        let sut: ActivityDetailScreenViewModel
        let healthStatsUseCase: DashboardHealthStatsUseCaseProtocolMock
        let graphSeriesUseCase: GraphSeriesUseCaseProtocolMock
        let dataDeviceId: TestStreamSource<String?>
    }

    @Test
    func loadPopulatesDataForDataDeviceWithoutConnection() async {
        let fixture = await makeViewModel()
        let deviceId = UUID().uuidString
        let total = DailyActivityTotal(date: Date(), steps: 100, calories: 50)
        fixture.healthStatsUseCase
            .executeDeviceIdStringNowDateDashboardHealthStatsSnapshotReturnValue =
            DashboardHealthStatsSnapshot(lastHeartRate: nil, heartRateHistory: [], dailyActivity: [total])
        fixture.graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReturnValue =
            GraphSeriesSnapshot(metric: .steps, range: .day)

        // No device is ever connected: the fallback data device id drives
        // the load while disconnected.
        fixture.dataDeviceId.yield(deviceId)
        #expect(await waitUntil { fixture.sut.dataDeviceId == deviceId })
        await fixture.sut.load()

        #expect(fixture.sut.dailyActivity == [total])
        #expect(fixture.sut.series.count == 4)
        let requests = fixture.graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReceivedInvocations
        #expect(requests.count == 4)
        #expect(requests.map { $0.deviceId } == Array(repeating: deviceId, count: 4))
    }

    @Test
    func loadWithoutDataDeviceClearsData() async {
        let fixture = await makeViewModel()
        fixture.sut.dailyActivity = [DailyActivityTotal(date: Date(), steps: 100, calories: 50)]
        fixture.sut.series = [.steps: GraphSeriesSnapshot(metric: .steps, range: .day)]

        await fixture.sut.load()

        #expect(fixture.sut.dailyActivity.isEmpty)
        #expect(fixture.sut.series.isEmpty)
    }

    private func makeViewModel() async -> Fixture {
        let dataDeviceId = TestStreamSource<String?>()
        let stateUseCase = DashboardStateUseCaseProtocolMock()
        stateUseCase.executeDashboardStateSnapshotReturnValue = DashboardStateSnapshot(
            connectionState: AsyncStream { _ in },
            connectedDevice: AsyncStream { _ in },
            bluetoothState: AsyncStream { _ in },
            dataDeviceId: dataDeviceId.stream,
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
            GraphSeriesSnapshot(metric: .steps, range: .day)
        let sut = ActivityDetailScreenViewModel(
            stateUseCase: stateUseCase,
            healthStatsUseCase: healthStatsUseCase,
            graphSeriesUseCase: graphSeriesUseCase
        )
        #expect(await dataDeviceId.waitForSubscription())
        return Fixture(
            sut: sut,
            healthStatsUseCase: healthStatsUseCase,
            graphSeriesUseCase: graphSeriesUseCase,
            dataDeviceId: dataDeviceId
        )
    }
}
