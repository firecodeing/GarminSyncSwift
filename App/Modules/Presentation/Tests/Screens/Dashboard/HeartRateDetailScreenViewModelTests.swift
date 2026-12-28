import Foundation
import Testing
@testable import Domain
@testable import Presentation

@MainActor
struct HeartRateDetailScreenViewModelTests {
    @Test
    func loadPopulatesDataForDataDeviceWithoutConnection() async {
        let (sut, healthStatsUseCase, graphSeriesUseCase, _, dataDeviceIdSubject) = await makeViewModel()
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
            // swiftlint:disable:next line_length generated mock identifier
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReceivedInvocations
        #expect(requests.map { $0.deviceId } == [deviceId])
        #expect(requests[0].metric == .heartRate)
    }

    @Test
    func loadWithoutDataDeviceClearsData() async {
        let (sut, _, _, _, _) = await makeViewModel()
        sut.sampleDate = Date()
        sut.latestHeartRate = 132
        sut.series = GraphSeriesSnapshot(metric: .heartRate, range: .day)
        sut.restingSnapshot = RestingHeartRateSnapshot(
            latest: nil,
            thirtyDayAverage: nil,
            days: [ChartPoint(date: Date(), value: 60)]
        )

        await sut.load()

        #expect(sut.sampleDate == nil)
        #expect(sut.latestHeartRate == nil)
        #expect(sut.series == nil)
        #expect(sut.restingSnapshot == nil)
    }

    // MARK: - Live chip

    @Test
    func liveChipTextFormatsLatestSampleAndIsNilWithoutOne() async {
        let (sut, _, _, _, _) = await makeViewModel()

        sut.latestHeartRate = 132
        #expect(sut.liveChipText == "132 now")

        sut.latestHeartRate = nil
        #expect(sut.liveChipText == nil)
    }

    @Test
    func liveChipPrefersLiveHeartRateWhileViewingToday() async {
        let (sut, _, _, _, _) = await makeViewModel()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today

        // While today is selected, the live value wins over the persisted
        // sample.
        sut.selectedDate = today
        sut.latestHeartRate = 132
        sut.liveHeartRate = 121
        #expect(sut.liveChipText == "121 now")

        // A live value alone is enough — no persisted sample needed.
        sut.latestHeartRate = nil
        #expect(sut.liveChipText == "121 now")

        // While a previous day is selected, the live value must not leak
        // into the chip; the persisted sample shows.
        sut.selectedDate = yesterday
        sut.latestHeartRate = 132
        #expect(sut.liveChipText == "132 now")
    }

    // MARK: - Resting hero (AC-D4)

    @Test
    func restingHeroFollowsTheSelectedDate() async {
        let (sut, _, _, _, _) = await makeViewModel()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        // The hero derivations read the selected-day-anchored snapshot,
        // independent of the trend chart's paged window.
        sut.heroRestingSnapshot = RestingHeartRateSnapshot(
            latest: nil,
            thirtyDayAverage: 60,
            days: [
                ChartPoint(date: yesterday, value: 58),
                ChartPoint(date: today, value: 61),
            ]
        )
        sut.selectedDate = today

        #expect(sut.restingValueForSelectedDate == 61)

        sut.selectedDate = yesterday
        #expect(sut.restingValueForSelectedDate == 58)

        let longAgo = calendar.date(byAdding: .day, value: -20, to: today) ?? today
        sut.selectedDate = longAgo
        #expect(sut.restingValueForSelectedDate == nil)
    }

    @Test
    func restingDeltaBadgeFollowsThePreviousDay() async {
        let (sut, _, _, _, _) = await makeViewModel()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        let dayBefore = calendar.date(byAdding: .day, value: -2, to: today) ?? today
        // The hero derivations read the selected-day-anchored snapshot,
        // independent of the trend chart's paged window.
        sut.selectedDate = today
        sut.heroRestingSnapshot = RestingHeartRateSnapshot(
            latest: nil,
            thirtyDayAverage: 60,
            days: [
                ChartPoint(date: dayBefore, value: 61),
                ChartPoint(date: yesterday, value: 58),
                ChartPoint(date: today, value: 55),
            ]
        )

        // Down 3 vs yesterday.
        #expect(sut.restingDeltaBadge?.text == "Down 3")
        #expect(sut.restingDeltaBadge?.tint == .good)

        // Up 3 vs the day before (a lower previous day).
        sut.heroRestingSnapshot = RestingHeartRateSnapshot(
            latest: nil,
            thirtyDayAverage: 60,
            days: [
                ChartPoint(date: dayBefore, value: 55),
                ChartPoint(date: yesterday, value: 58),
                ChartPoint(date: today, value: 61),
            ]
        )
        sut.selectedDate = yesterday
        #expect(sut.restingDeltaBadge?.text == "Up 3")
        #expect(sut.restingDeltaBadge?.tint == .warn)

        // Flat day renders the em-dash badge.
        sut.heroRestingSnapshot = RestingHeartRateSnapshot(
            latest: nil,
            thirtyDayAverage: 60,
            days: [
                ChartPoint(date: yesterday, value: 58),
                ChartPoint(date: today, value: 58),
            ]
        )
        sut.selectedDate = today
        #expect(sut.restingDeltaBadge?.text == "—")

        // No previous-day point → no badge.
        sut.heroRestingSnapshot = RestingHeartRateSnapshot(
            latest: nil,
            thirtyDayAverage: 60,
            days: [ChartPoint(date: today, value: 58)]
        )
        #expect(sut.restingDeltaBadge == nil)
    }

    @Test
    func restingTakeawayFollowsTheThirtyDayAverage() async {
        let (sut, _, _, _, _) = await makeViewModel()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        // The hero derivations read the selected-day-anchored snapshot,
        // independent of the trend chart's paged window.
        sut.selectedDate = today
        sut.heroRestingSnapshot = RestingHeartRateSnapshot(
            latest: nil,
            thirtyDayAverage: 61,
            days: [ChartPoint(date: today, value: 58)]
        )
        #expect(sut.restingTakeaway == "Lower than your 30-day average of 61.")

        sut.heroRestingSnapshot = RestingHeartRateSnapshot(
            latest: nil,
            thirtyDayAverage: 55,
            days: [ChartPoint(date: today, value: 58)]
        )
        #expect(sut.restingTakeaway == "Higher than your 30-day average of 55.")

        sut.heroRestingSnapshot = RestingHeartRateSnapshot(
            latest: nil,
            thirtyDayAverage: 58,
            days: [ChartPoint(date: today, value: 58)]
        )
        #expect(sut.restingTakeaway == "In line with your 30-day average of 58.")

        // No resting value → the line is hidden.
        sut.heroRestingSnapshot = RestingHeartRateSnapshot(latest: nil, thirtyDayAverage: 61, days: [])
        #expect(sut.restingTakeaway == nil)
    }

    // MARK: - Day navigation (AC-D11)

    @Test
    func loadForAnchorsTheDaySeriesAtTheSelectedDay() async throws {
        let (sut, _, graphSeriesUseCase, _, dataDeviceIdSubject) = await makeViewModel()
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
        // The day range is anchored at the end of the selected day so it
        // covers exactly that calendar day.
        let expectedEnd = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: selected)) ?? Date()
        #expect(last.now == expectedEnd)
    }

    @Test
    func loadForClampsAtTodayAndTheWindowStart() async {
        let (sut, _, _, _, dataDeviceIdSubject) = await makeViewModel()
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
        let (sut, _, _, _, dataDeviceIdSubject) = await makeViewModel()
        let deviceId = UUID().uuidString
        // The graph series mock returns an empty day snapshot.
        dataDeviceIdSubject.yield(deviceId)
        #expect(await waitUntil { sut.dataDeviceId == deviceId })

        await sut.load(for: Date().addingTimeInterval(-2 * 24 * 3_600))

        #expect(sut.dayPoints.isEmpty)
        #expect(sut.dayMinValue == "—")
        #expect(sut.dayAverageValue == "—")
        #expect(sut.dayMaxValue == "—")
        #expect(sut.peakTakeaway == nil)
    }

    // MARK: - Minute-by-minute card (AC-D10)

    @Test
    func peakTakeawayNamesValueTimeAndZone() async {
        let (sut, _, _, _, _) = await makeViewModel()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let peakDate = today.addingTimeInterval(14.5 * 3_600)
        sut.series = GraphSeriesSnapshot(
            metric: .heartRate,
            range: .day,
            points: [
                GraphSeriesSnapshot.Point(date: today.addingTimeInterval(6 * 3_600), value: 48),
                GraphSeriesSnapshot.Point(date: peakDate, value: 142),
                GraphSeriesSnapshot.Point(date: today.addingTimeInterval(20 * 3_600), value: 90),
            ]
        )

        #expect(
            sut.peakTakeaway
                == String(
                    format: "Peak of %d bpm around %@ (%@).",
                    142,
                    DateFormatters.timeOfDay(peakDate),
                    HeartRateZoneMapper.name(forBpm: 142)
                )
        )
        #expect(sut.peakTakeaway?.contains("High") == true)
        #expect(sut.dayMinValue == "48")
        #expect(sut.dayMaxValue == "142")
    }

    // MARK: - Resting trend paging (AC-D13)

    @Test
    func pagingStepsTheTrendWindowBack() async {
        let (sut, _, _, restingUseCase, dataDeviceIdSubject) = await makeViewModel()
        let deviceId = UUID().uuidString
        dataDeviceIdSubject.yield(deviceId)
        #expect(await waitUntil { sut.dataDeviceId == deviceId })
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        sut.trendWindowEnd = today
        // The paged window carries an earlier series.
        let pagedDays = [
            ChartPoint(date: calendar.date(byAdding: .day, value: -40, to: today) ?? today, value: 62),
            ChartPoint(date: calendar.date(byAdding: .day, value: -31, to: today) ?? today, value: 60),
        ]
        restingUseCase.executeDeviceIdStringNowDateRestingHeartRateSnapshotReturnValue = RestingHeartRateSnapshot(
            latest: nil,
            thirtyDayAverage: 61,
            days: pagedDays
        )

        await sut.pageTrend(direction: .previous)

        // The component steps the window by 30 * 24 h (its locked
        // arithmetic).
        let expectedEnd = today.addingTimeInterval(-30 * 24 * 3_600)
        #expect(sut.trendWindowEnd == expectedEnd)
        #expect(sut.restingTrendPoints == pagedDays)
        // The window label switches from "Last 30 days" to a range label.
        #expect(sut.restingTrendWindowLabel != "Last 30 days")
        let calls = restingUseCase.executeDeviceIdStringNowDateRestingHeartRateSnapshotReceivedInvocations
        #expect(calls.last?.now == expectedEnd)
    }

    @Test
    func pagingClampsForwardAtToday() async {
        let (sut, _, _, restingUseCase, dataDeviceIdSubject) = await makeViewModel()
        let deviceId = UUID().uuidString
        dataDeviceIdSubject.yield(deviceId)
        #expect(await waitUntil { sut.dataDeviceId == deviceId })
        let before = sut.trendWindowEnd
        let callsBefore = restingUseCase.executeDeviceIdStringNowDateRestingHeartRateSnapshotCallsCount

        await sut.pageTrend(direction: .next)

        #expect(sut.trendWindowEnd == before)
        #expect(
            restingUseCase.executeDeviceIdStringNowDateRestingHeartRateSnapshotCallsCount == callsBefore
        )
    }

    @Test
    func pagingStopsAfterAnEmptyPagedWindow() async {
        let (sut, _, _, restingUseCase, dataDeviceIdSubject) = await makeViewModel()
        let deviceId = UUID().uuidString
        dataDeviceIdSubject.yield(deviceId)
        #expect(await waitUntil { sut.dataDeviceId == deviceId })
        // The paged window comes back empty — the history edge.
        restingUseCase.executeDeviceIdStringNowDateRestingHeartRateSnapshotReturnValue = RestingHeartRateSnapshot(
            latest: nil,
            thirtyDayAverage: nil,
            days: []
        )

        await sut.pageTrend(direction: .previous)
        #expect(sut.restingTrendPoints.isEmpty)
        let endAfterFirstPage = sut.trendWindowEnd

        // Further backward paging does nothing at the edge.
        await sut.pageTrend(direction: .previous)
        #expect(sut.trendWindowEnd == endAfterFirstPage)
    }

    // MARK: - Trend takeaway and insight

    @Test
    func trendTakeawayFollowsTheSlope() async {
        let (sut, _, _, _, _) = await makeViewModel()
        let start = Date()
        sut.restingSnapshot = RestingHeartRateSnapshot(
            latest: nil,
            thirtyDayAverage: nil,
            days: (0..<10).map { index in
                ChartPoint(date: start.addingTimeInterval(-Double(9 - index) * 86_400), value: 62 - Double(index))
            }
        )
        // Slope: 53 - 62 = -9 → trending down.
        #expect(sut.trendTakeaway == "Trending down over this 30-day window.")

        sut.restingSnapshot = RestingHeartRateSnapshot(
            latest: nil,
            thirtyDayAverage: nil,
            days: (0..<10).map { index in
                ChartPoint(date: start.addingTimeInterval(-Double(9 - index) * 86_400), value: 53 + Double(index))
            }
        )
        #expect(sut.trendTakeaway == "Trending up over this 30-day window.")

        sut.restingSnapshot = RestingHeartRateSnapshot(
            latest: nil,
            thirtyDayAverage: nil,
            days: (0..<10).map { _ in ChartPoint(date: start, value: 60) }
        )
        #expect(sut.trendTakeaway == nil)
    }

    @Test
    func insightIsHiddenWhenTheSeriesIsTooShort() async {
        let (sut, _, _, _, _) = await makeViewModel()
        let start = Date()
        // Six days is below the seven-day requirement.
        sut.restingSnapshot = RestingHeartRateSnapshot(
            latest: nil,
            thirtyDayAverage: nil,
            days: (0..<6).map { index in
                ChartPoint(date: start.addingTimeInterval(-Double(5 - index) * 86_400), value: 62 - Double(index) * 2)
            }
        )
        #expect(sut.insightMessage == nil)

        // Seven days with a clear downward slope shows the insight.
        sut.restingSnapshot = RestingHeartRateSnapshot(
            latest: nil,
            thirtyDayAverage: nil,
            days: (0..<7).map { index in
                ChartPoint(date: start.addingTimeInterval(-Double(6 - index) * 86_400), value: 62 - Double(index) * 2)
            }
        )
        #expect(sut.insightMessage != nil)
        #expect(sut.insightMessage?.contains("trending down") == true)
    }

    // MARK: - Minute card title

    @Test
    func minuteCardTitleIsTodayWhenSelectedDateIsToday() async {
        let (sut, _, _, _, _) = await makeViewModel()
        sut.selectedDate = Date()

        #expect(sut.minuteCardTitle == "Today, minute by minute")
    }

    @Test
    func minuteCardTitleNamesTheNavigatedDay() async {
        let (sut, _, _, _, _) = await makeViewModel()
        let calendar = Calendar.current
        let yesterday = calendar.date(byAdding: .day, value: -1, to: Date()) ?? Date()
        sut.selectedDate = yesterday

        #expect(
            sut.minuteCardTitle
                == "\(DateFormatters.dayTitle(yesterday)), minute by minute"
        )
    }

    private func makeViewModel() async -> (
        HeartRateDetailScreenViewModel,
        DashboardHealthStatsUseCaseProtocolMock,
        GraphSeriesUseCaseProtocolMock,
        RestingHeartRateUseCaseProtocolMock,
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
        let restingUseCase = RestingHeartRateUseCaseProtocolMock()
        restingUseCase.executeDeviceIdStringNowDateRestingHeartRateSnapshotReturnValue = RestingHeartRateSnapshot(
            latest: nil,
            thirtyDayAverage: nil,
            days: []
        )
        let sut = HeartRateDetailScreenViewModel(
            stateUseCase: stateUseCase,
            healthStatsUseCase: healthStatsUseCase,
            graphSeriesUseCase: graphSeriesUseCase,
            restingHeartRateUseCase: restingUseCase
        )
        #expect(await dataDeviceIdSubject.waitForSubscription())
        return (sut, healthStatsUseCase, graphSeriesUseCase, restingUseCase, dataDeviceIdSubject)
    }
}
