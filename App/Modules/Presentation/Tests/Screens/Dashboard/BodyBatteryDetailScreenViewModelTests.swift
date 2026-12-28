import Foundation
import Testing
@testable import Domain
@testable import Presentation

@MainActor
struct BodyBatteryDetailScreenViewModelTests {
    @Test
    func loadPopulatesSeriesForDataDeviceWithoutConnection() async {
        let (sut, graphSeriesUseCase, dataDeviceIdSubject) = await makeViewModel()
        let deviceId = UUID().uuidString
        let series = GraphSeriesSnapshot(metric: .bodyBattery, range: .day)
        graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReturnValue =
            series

        // No device is ever connected: the fallback data device id drives
        // the load while disconnected.
        dataDeviceIdSubject.yield(deviceId)
        #expect(await waitUntil { sut.dataDeviceId == deviceId })
        await sut.load()

        #expect(sut.series == series)
        let requests = graphSeriesUseCase
            // swiftlint:disable:next line_length generated mock identifier
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReceivedInvocations
        #expect(requests.map { $0.deviceId } == [deviceId])
        #expect(requests[0].metric == .bodyBattery)
    }

    @Test
    func loadWithoutDataDeviceClearsData() async {
        let (sut, _, _) = await makeViewModel()
        sut.series = GraphSeriesSnapshot(metric: .bodyBattery, range: .day)

        await sut.load()

        #expect(sut.series == nil)
    }

    // MARK: - Day navigation (AC-D11)

    @Test
    func loadForAnchorsTheDaySeriesAtTheSelectedDay() async throws {
        let (sut, graphSeriesUseCase, dataDeviceIdSubject) = await makeViewModel()
        let deviceId = UUID().uuidString
        dataDeviceIdSubject.yield(deviceId)
        #expect(await waitUntil { sut.dataDeviceId == deviceId })
        let calendar = Calendar.current
        let selected = calendar.date(byAdding: .day, value: -3, to: Date()) ?? Date()

        await sut.load(for: selected)

        #expect(sut.selectedDate == calendar.startOfDay(for: selected))
        let requests = graphSeriesUseCase
            // swiftlint:disable:next line_length generated mock identifier
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReceivedInvocations
        let last = try #require(requests.last)
        let expectedEnd = calendar.date(
            byAdding: .day,
            value: 1,
            to: calendar.startOfDay(for: selected)
        ) ?? Date()
        #expect(last.now == expectedEnd)
    }

    @Test
    func loadForClampsAtTodayAndTheWindowStart() async {
        let (sut, _, dataDeviceIdSubject) = await makeViewModel()
        dataDeviceIdSubject.yield(UUID().uuidString)
        #expect(await waitUntil { sut.dataDeviceId != nil })

        await sut.load(for: Date().addingTimeInterval(5 * 24 * 3_600))
        #expect(Calendar.current.isDate(sut.selectedDate, inSameDayAs: Date()))
        #expect(sut.canGoNext == false)

        await sut.load(for: Date().addingTimeInterval(-100 * 24 * 3_600))
        #expect(sut.selectedDate == sut.navigationWindowStart)
        #expect(sut.canGoPrevious == false)
    }

    @Test
    func navigatedDayWithoutSamplesRendersEmDashes() async {
        let (sut, _, dataDeviceIdSubject) = await makeViewModel()
        dataDeviceIdSubject.yield(UUID().uuidString)
        #expect(await waitUntil { sut.dataDeviceId != nil })

        await sut.load(for: Date().addingTimeInterval(-2 * 24 * 3_600))

        #expect(sut.dayPoints.isEmpty)
        #expect(sut.currentLevelValue == "—")
        #expect(sut.bodyBatteryBadge == nil)
        #expect(sut.bodyBatteryTakeaway == nil)
        #expect(sut.dayMinValue == "—")
        #expect(sut.dayAverageValue == "—")
        #expect(sut.dayMaxValue == "—")
    }

    // MARK: - Day derivations (AC-D6)

    @Test
    func bodyBatteryBadgeFollowsTheSampleSlope() async {
        let (sut, _, _) = await makeViewModel()
        let start = Date()
        sut.series = series(with: [70, 85])

        #expect(sut.bodyBatteryBadge?.text == "Charging")
        #expect(sut.bodyBatteryBadge?.tint == .good)

        sut.series = series(with: [85, 70])
        #expect(sut.bodyBatteryBadge?.text == "Draining")
        #expect(sut.bodyBatteryBadge?.tint == .warn)

        sut.series = series(with: [70, 70])
        #expect(sut.bodyBatteryBadge == nil)

        sut.series = series(with: [70])
        #expect(sut.bodyBatteryBadge == nil)
    }

    @Test
    func bodyBatteryTakeawayComparesOvernightHighToCurrent() async {
        let (sut, _, _) = await makeViewModel()
        sut.series = series(with: [85, 33])

        #expect(sut.bodyBatteryTakeaway == "Down from your overnight high of 85% so far today.")
        #expect(sut.currentLevelValue == "33")

        // A charging day hides the takeaway.
        sut.series = series(with: [33, 85])
        #expect(sut.bodyBatteryTakeaway == nil)
    }

    @Test
    func dayStatRowDerivationsFollowTheSeries() async {
        let (sut, _, _) = await makeViewModel()
        sut.series = series(with: [40, 80, 60])

        #expect(sut.dayMinValue == "40")
        #expect(sut.dayAverageValue == "60")
        #expect(sut.dayMaxValue == "80")
    }

    // MARK: - Range derivations

    @Test
    func rangeDerivationsFollowTheBucketedSeries() async {
        let (sut, _, _) = await makeViewModel()
        sut.selectedRange = .week
        sut.series = GraphSeriesSnapshot(
            metric: .bodyBattery,
            range: .week,
            points: [
                GraphSeriesSnapshot.Point(date: Date(), value: 30),
                GraphSeriesSnapshot.Point(date: Date(), value: 90),
            ]
        )

        #expect(sut.rangePoints.count == 2)
        #expect(sut.rangeValue == "60")
        #expect(sut.rangeMinValue == "30")
        #expect(sut.rangeMaxValue == "90")
        #expect(sut.rangeLabel == "This week")
    }

    private func series(with levels: [Int]) -> GraphSeriesSnapshot {
        let start = Date()
        return GraphSeriesSnapshot(
            metric: .bodyBattery,
            range: .day,
            points: levels.enumerated().map { index, level in
                GraphSeriesSnapshot.Point(
                    date: start.addingTimeInterval(Double(index) * 3_600),
                    value: Double(level)
                )
            }
        )
    }

    private func makeViewModel() async -> (
        BodyBatteryDetailScreenViewModel,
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
        let graphSeriesUseCase = GraphSeriesUseCaseProtocolMock()
        graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReturnValue =
            GraphSeriesSnapshot(metric: .bodyBattery, range: .day)
        let sut = BodyBatteryDetailScreenViewModel(
            stateUseCase: stateUseCase,
            graphSeriesUseCase: graphSeriesUseCase
        )
        #expect(await dataDeviceIdSubject.waitForSubscription())
        return (sut, graphSeriesUseCase, dataDeviceIdSubject)
    }
}
