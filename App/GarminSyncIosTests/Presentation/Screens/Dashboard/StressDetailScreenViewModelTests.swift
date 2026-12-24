import Foundation
import Testing
@testable import Domain
@testable import Presentation

@MainActor
struct StressDetailScreenViewModelTests {
    @Test
    func deriveDayStatsBucketsSamplesIntoGarminRanges() async {
        let (sut, _, _, _) = await makeViewModel()
        let start = Date()
        let samples = [
            stressPoint(at: start, value: 10),
            stressPoint(at: start.addingTimeInterval(10 * 60), value: 30),
            stressPoint(at: start.addingTimeInterval(20 * 60), value: 60),
            stressPoint(at: start.addingTimeInterval(30 * 60), value: 90),
        ]

        let stats = sut.deriveDayStats(samples: samples)

        // Each sample covers the time until the next one; the last covers 5
        // minutes. Ranges: Rest 0-25, Low 26-50, Medium 51-75, High 76-100.
        #expect(stats.restDuration == 10 * 60)
        #expect(stats.lowDuration == 10 * 60)
        #expect(stats.mediumDuration == 10 * 60)
        #expect(stats.highDuration == 5 * 60)
        #expect(stats.unmeasurableDuration == 0)
        #expect(stats.averageScore == 48)
    }

    @Test
    func deriveDayStatsTreatsCoverageLongerThan15MinutesAsUnmeasurable() async {
        let (sut, _, _, _) = await makeViewModel()
        let start = Date()
        let samples = [
            stressPoint(at: start, value: 10),
            stressPoint(at: start.addingTimeInterval(20 * 60), value: 10),
        ]

        let stats = sut.deriveDayStats(samples: samples)

        // The first sample's 20-minute coverage is unmeasurable; the last
        // sample covers 5 minutes of rest.
        #expect(stats.unmeasurableDuration == 20 * 60)
        #expect(stats.restDuration == 5 * 60)
        #expect(stats.lowDuration == 0)
    }

    @Test
    func deriveDayStatsHandlesEmptySamples() async {
        let (sut, _, _, _) = await makeViewModel()

        let stats = sut.deriveDayStats(samples: [])

        #expect(stats.averageScore == nil)
        #expect(stats.restDuration == 0)
        #expect(stats.unmeasurableDuration == 0)
    }

    @Test
    func samplesForFiltersSamplesToTheSelectedDay() async throws {
        let (sut, _, _, _) = await makeViewModel()
        let calendar = Calendar.current
        let day = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 10)))
        let otherDay = day.addingTimeInterval(24 * 3_600)
        sut.stressSamples = [
            stressPoint(at: day.addingTimeInterval(3_600), value: 10),
            stressPoint(at: day.addingTimeInterval(7_200), value: 20),
            stressPoint(at: otherDay.addingTimeInterval(3_600), value: 90),
        ]

        let samples = sut.samples(for: day)

        #expect(samples.count == 2)
        #expect(samples.allSatisfy { $0.value != 90 })
    }

    @Test
    func summarySentenceMapsRestDurationThresholds() async {
        let (sut, _, _, _) = await makeViewModel()

        #expect(
            sut.summarySentence(restDuration: 10 * 60)
                == String(localized: "You had almost no restful moments on this day…")
        )
        #expect(
            sut.summarySentence(restDuration: 60 * 60)
                == String(localized: "You had some restful moments on this day.")
        )
        #expect(
            sut.summarySentence(restDuration: 180 * 60)
                == String(localized: "You had plenty of restful moments on this day.")
        )
    }

    @Test
    func shiftDayMovesTheSelectedDate() async {
        let (sut, _, _, _) = await makeViewModel()
        let start = sut.selectedDate

        sut.shiftDay(by: -1)

        let calendar = Calendar.current
        #expect(calendar.date(byAdding: .day, value: -1, to: start) == sut.selectedDate)

        sut.shiftDay(by: 1)
        #expect(sut.selectedDate == start)
    }

    @Test
    func loadAnchorsTheSeriesOnTheEndOfTheSelectedDay() async throws {
        let (sut, graphSeriesUseCase, myDayStatsUseCase, dataDeviceIdSubject) = await makeViewModel()
        let deviceId = UUID().uuidString
        let calendar = Calendar.current
        let selectedDay = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 10)))
        sut.selectedDate = selectedDay

        // No device is ever connected: the fallback data device id drives
        // the load while disconnected.
        dataDeviceIdSubject.yield(deviceId)
        #expect(await waitUntil { sut.dataDeviceId == deviceId })
        await sut.load()

        let expectedNow = try #require(calendar.date(
            byAdding: .day,
            value: 1,
            to: calendar.startOfDay(for: selectedDay)
        ))
        let requests = graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReceivedInvocations
        #expect(requests.count == 1)
        #expect(requests[0].deviceId == deviceId)
        #expect(requests[0].metric == .stress)
        #expect(requests[0].now == expectedNow)
        #expect(myDayStatsUseCase.executeDeviceIdStringNowDateMyDayStatsSnapshotCallsCount == 1)
    }

    @Test
    func loadPopulatesSamplesForDataDeviceWithoutConnection() async {
        let (sut, graphSeriesUseCase, myDayStatsUseCase, dataDeviceIdSubject) = await makeViewModel()
        let deviceId = UUID().uuidString
        let samples = [stressPoint(at: Date(), value: 50)]
        myDayStatsUseCase.executeDeviceIdStringNowDateMyDayStatsSnapshotReturnValue = MyDayStatsSnapshot(
            stress: MyDayStatsSnapshot.StressStats(samples: samples)
        )
        let series = GraphSeriesSnapshot(metric: .stress, range: .day)
        graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReturnValue =
            series

        dataDeviceIdSubject.yield(deviceId)
        #expect(await waitUntil { sut.dataDeviceId == deviceId })
        await sut.load()

        #expect(sut.stressSamples == samples)
        #expect(sut.series == series)
        let requests = graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReceivedInvocations
        #expect(requests.map { $0.deviceId } == [deviceId])
    }

    @Test
    func loadWithoutDataDeviceClearsData() async {
        let (sut, _, _, _) = await makeViewModel()
        sut.series = GraphSeriesSnapshot(metric: .stress, range: .day)
        sut.stressSamples = [stressPoint(at: Date(), value: 50)]

        await sut.load()

        #expect(sut.series == nil)
        #expect(sut.stressSamples.isEmpty)
    }

    private func stressPoint(at date: Date, value: Int) -> MyDayStatsSnapshot.StressPoint {
        MyDayStatsSnapshot.StressPoint(timestamp: date, value: value)
    }

    private func makeViewModel() async -> (
        StressDetailScreenViewModel,
        GraphSeriesUseCaseProtocolMock,
        MyDayStatsUseCaseProtocolMock,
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
            GraphSeriesSnapshot(metric: .stress, range: .day)
        let myDayStatsUseCase = MyDayStatsUseCaseProtocolMock()
        myDayStatsUseCase.executeDeviceIdStringNowDateMyDayStatsSnapshotReturnValue = MyDayStatsSnapshot()
        let sut = StressDetailScreenViewModel(
            stateUseCase: stateUseCase,
            myDayStatsUseCase: myDayStatsUseCase,
            graphSeriesUseCase: graphSeriesUseCase
        )
        #expect(await dataDeviceIdSubject.waitForSubscription())
        return (sut, graphSeriesUseCase, myDayStatsUseCase, dataDeviceIdSubject)
    }
}
