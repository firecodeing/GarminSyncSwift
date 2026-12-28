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
            // swiftlint:disable:next line_length generated mock identifier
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
            // swiftlint:disable:next line_length generated mock identifier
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

    // MARK: - Day navigation and derivations (AC-D6/AC-D7/AC-D11)

    @Test
    func loadForClampsAtTodayAndTheWindowStart() async {
        let (sut, _, _, dataDeviceIdSubject) = await makeViewModel()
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
        let (sut, _, _, dataDeviceIdSubject) = await makeViewModel()
        dataDeviceIdSubject.yield(UUID().uuidString)
        #expect(await waitUntil { sut.dataDeviceId != nil })

        await sut.load(for: Date().addingTimeInterval(-2 * 24 * 3_600))

        #expect(sut.samples(for: sut.selectedDate).isEmpty)
        #expect(sut.stressValue == "—")
        #expect(sut.stressBadge == nil)
        #expect(sut.spikeTakeaway == nil)
        #expect(sut.dayChartPoints.isEmpty)
    }

    @Test
    func spikeTakeawayNamesTheLargestSpikeTimeBucket() async {
        let (sut, _, _, _) = await makeViewModel()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let peakDate = today.addingTimeInterval(14.5 * 3_600)
        sut.selectedDate = today
        sut.stressSamples = [
            stressPoint(at: today.addingTimeInterval(10 * 3_600), value: 20),
            stressPoint(at: peakDate, value: 85),
            stressPoint(at: today.addingTimeInterval(18 * 3_600), value: 40),
        ]

        #expect(
            sut.spikeTakeaway
                == String(format: "Stress peaked around %@.", DateFormatters.timeOfDay(peakDate))
        )
    }

    @Test
    func dayMarkersAreFilteredToTheSelectedDay() async {
        let (sut, _, _, _) = await makeViewModel()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        sut.selectedDate = today
        sut.stressMarkers = [
            MyDayStatsSnapshot.ActivityMarker(date: yesterday.addingTimeInterval(3_600), title: "Run"),
            MyDayStatsSnapshot.ActivityMarker(date: today.addingTimeInterval(3_600), title: "Walk"),
        ]

        #expect(sut.dayMarkers.count == 1)
        #expect(sut.dayMarkers.first?.title == "Walk")
    }

    @Test
    func stressBadgeFollowsTheCategoryMapper() async {
        let (sut, _, _, _) = await makeViewModel()
        let start = Date()
        sut.selectedDate = start
        sut.stressSamples = [stressPoint(at: start, value: 30)]

        #expect(sut.stressValue == "30")
        #expect(sut.stressBadge?.text == "low")
        #expect(sut.stressBadge?.tint == .info)

        sut.stressSamples = [stressPoint(at: start, value: 90)]
        #expect(sut.stressBadge?.text == "high")
        #expect(sut.stressBadge?.tint == .accent(.heartRate))

        sut.stressSamples = []
        #expect(sut.stressBadge == nil)
    }

    @Test
    func rangeDerivationsFollowTheBucketedSeries() async {
        let (sut, _, _, _) = await makeViewModel()
        sut.selectedRange = .month
        sut.series = GraphSeriesSnapshot(
            metric: .stress,
            range: .month,
            points: [
                GraphSeriesSnapshot.Point(date: Date(), value: 20),
                GraphSeriesSnapshot.Point(date: Date(), value: 40),
                GraphSeriesSnapshot.Point(date: Date(), value: 60),
            ]
        )

        #expect(sut.rangePoints.count == 3)
        #expect(sut.rangeMinValue == "20")
        #expect(sut.rangeAverageValue == "40")
        #expect(sut.rangeMaxValue == "60")
        #expect(sut.rangeLabel == "This month")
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
