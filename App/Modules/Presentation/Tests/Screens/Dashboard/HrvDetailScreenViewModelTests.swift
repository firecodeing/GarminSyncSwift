import Foundation
import Testing
@testable import Domain
@testable import Presentation

@MainActor
struct HrvDetailScreenViewModelTests {
    @Test
    func loadPopulatesDataForDataDeviceWithoutConnection() async {
        let (sut, myDayStatsUseCase, graphSeriesUseCase, hrvNightSummaryUseCase, dataDeviceIdSubject) =
            await makeViewModel()
        let deviceId = UUID().uuidString
        let summary = MyDayStatsSnapshot.HrvSummary(lastNightAverage: 48.5)
        myDayStatsUseCase.executeDeviceIdStringNowDateMyDayStatsSnapshotReturnValue = MyDayStatsSnapshot(
            hrv: MyDayStatsSnapshot.HrvStats(summary: summary)
        )
        let nightSummary = MyDayStatsSnapshot.HrvSummary(lastNightAverage: 47)
        hrvNightSummaryUseCase.forDayDeviceIdStringDayDateMyDayStatsSnapshotHrvSummaryReturnValue =
            nightSummary
        let series = GraphSeriesSnapshot(metric: .hrv, range: .day)
        graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReturnValue =
            series

        // No device is ever connected: the fallback data device id drives
        // the load while disconnected.
        dataDeviceIdSubject.yield(deviceId)
        #expect(await waitUntil { sut.dataDeviceId == deviceId })
        await sut.load()

        #expect(sut.hrvSummary == summary)
        #expect(sut.selectedNightSummary == nightSummary)
        #expect(sut.selectedNightAverage == 47)
        #expect(sut.series == series)
        let requests = graphSeriesUseCase
            // swiftlint:disable:next line_length generated mock identifier
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReceivedInvocations
        // The load fetches the day series (hero chart) and the 30-day
        // trend series.
        #expect(requests.map { $0.deviceId } == [deviceId, deviceId])
        #expect(requests.map { $0.metric } == [.hrv, .hrv])
        #expect(requests.map { $0.range } == [.day, .month])
        let nightRequests = hrvNightSummaryUseCase
            .forDayDeviceIdStringDayDateMyDayStatsSnapshotHrvSummaryReceivedInvocations
        #expect(nightRequests.map { $0.deviceId } == [deviceId])
        #expect(nightRequests.map { $0.day } == [Calendar.current.startOfDay(for: sut.selectedDate)])
    }

    @Test
    func loadWithoutDataDeviceClearsData() async {
        let (sut, _, _, _, _) = await makeViewModel()
        sut.hrvSummary = MyDayStatsSnapshot.HrvSummary(lastNightAverage: 48.5)
        sut.selectedNightSummary = MyDayStatsSnapshot.HrvSummary(lastNightAverage: 47)
        sut.series = GraphSeriesSnapshot(metric: .hrv, range: .day)

        await sut.load()

        #expect(sut.hrvSummary == nil)
        #expect(sut.selectedNightSummary == nil)
        #expect(sut.series == nil)
    }

    // MARK: - Day navigation and derivations (AC-D6/AC-D11)

    @Test
    func loadForAnchorsTheDaySeriesAtTheSelectedDay() async throws {
        let (sut, _, graphSeriesUseCase, hrvNightSummaryUseCase, dataDeviceIdSubject) = await makeViewModel()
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
        let dayRequest = try #require(requests.first { $0.range == .day })
        let expectedEnd = calendar.date(
            byAdding: .day,
            value: 1,
            to: calendar.startOfDay(for: selected)
        ) ?? Date()
        #expect(dayRequest.now == expectedEnd)
        let trendRequest = try #require(requests.first { $0.range == .month })
        #expect(trendRequest.now == sut.trendWindowEnd)
        // The selected night's summary is fetched for the selected day.
        let nightRequests = hrvNightSummaryUseCase
            .forDayDeviceIdStringDayDateMyDayStatsSnapshotHrvSummaryReceivedInvocations
        #expect(nightRequests.map { $0.day } == [calendar.startOfDay(for: selected)])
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
        dataDeviceIdSubject.yield(UUID().uuidString)
        #expect(await waitUntil { sut.dataDeviceId != nil })

        await sut.load(for: Date().addingTimeInterval(-2 * 24 * 3_600))

        #expect(sut.dayPoints.isEmpty)
        #expect(sut.heroValue == "—")
        #expect(sut.hrvBadge == nil)
        #expect(sut.heroTakeaway == nil)
        #expect(sut.insightMessage == nil)
    }

    @Test
    func heroDerivationsFollowTheSelectedNight() async {
        let (sut, _, _, _, _) = await makeViewModel()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        sut.selectedDate = today
        sut.hrvSummary = MyDayStatsSnapshot.HrvSummary(
            weeklyAverage: 52,
            lastNightAverage: nil,
            baselineBalancedLower: 45,
            baselineBalancedUpper: 60
        )
        // The watch-reported night average comes from the persisted
        // summary, not from the plotted raw samples.
        sut.selectedNightSummary = MyDayStatsSnapshot.HrvSummary(lastNightAverage: 48)

        #expect(sut.heroValue == "48")
        #expect(sut.hrvBadge?.text == "balanced")
        #expect(sut.hrvBadge?.tint == .good)
        #expect(
            sut.heroTakeaway
                == "Last night's average sits inside your baseline zone — recovery is on track."
        )
        #expect(sut.weeklyAverageValue == "52")
        #expect(sut.baselineLowValue == "45")
        #expect(sut.baselineHighValue == "60")
        #expect(sut.insightMessage?.contains("inside your baseline band") == true)
    }

    @Test
    func rawSamplesWithoutPersistedSummaryRenderEmDash() async {
        let (sut, _, _, _, _) = await makeViewModel()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        sut.selectedDate = today
        sut.hrvSummary = MyDayStatsSnapshot.HrvSummary(
            baselineBalancedLower: 45,
            baselineBalancedUpper: 60
        )
        // Raw samples exist for the selected night, but the watch reported
        // no summary for it: no local-computation fallback of any kind.
        sut.series = GraphSeriesSnapshot(
            metric: .hrv,
            range: .day,
            points: [GraphSeriesSnapshot.Point(date: today.addingTimeInterval(3_600), value: 46)]
        )

        #expect(sut.heroValue == "—")
        #expect(sut.hrvBadge == nil)
        #expect(sut.heroTakeaway == nil)
        #expect(sut.insightMessage == nil)
    }

    @Test
    func statRowRendersEmDashesWithoutSummary() async {
        let (sut, _, _, _, _) = await makeViewModel()

        #expect(sut.weeklyAverageValue == "—")
        #expect(sut.baselineLowValue == "—")
        #expect(sut.baselineHighValue == "—")
    }

    @Test
    func insightFollowsTheBaselinePosition() async {
        let (sut, _, _, _, _) = await makeViewModel()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        sut.selectedDate = today
        sut.hrvSummary = MyDayStatsSnapshot.HrvSummary(
            baselineBalancedLower: 45,
            baselineBalancedUpper: 60
        )

        sut.selectedNightSummary = MyDayStatsSnapshot.HrvSummary(lastNightAverage: 30)
        #expect(sut.insightMessage?.contains("below your baseline band") == true)

        sut.selectedNightSummary = MyDayStatsSnapshot.HrvSummary(lastNightAverage: 90)
        #expect(sut.insightMessage?.contains("above your baseline band") == true)

        // No baseline → no insight.
        sut.hrvSummary = nil
        #expect(sut.insightMessage == nil)
    }

    // MARK: - Trend window paging (AC-D13)

    @Test
    func pagingStepsTheTrendWindowBack() async throws {
        let (sut, _, graphSeriesUseCase, _, dataDeviceIdSubject) = await makeViewModel()
        let deviceId = UUID().uuidString
        dataDeviceIdSubject.yield(deviceId)
        #expect(await waitUntil { sut.dataDeviceId == deviceId })
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        sut.trendWindowEnd = today

        await sut.pageTrend(direction: .previous)

        let expectedEnd = today.addingTimeInterval(-30 * 24 * 3_600)
        #expect(sut.trendWindowEnd == expectedEnd)
        #expect(sut.trendWindowLabel != "Last 30 days")
        let requests = graphSeriesUseCase
            // swiftlint:disable:next line_length generated mock identifier
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReceivedInvocations
        let trendRequest = try #require(requests.last { $0.range == .month })
        #expect(trendRequest.now == expectedEnd)
    }

    @Test
    func pagingClampsForwardAtToday() async {
        let (sut, _, graphSeriesUseCase, _, dataDeviceIdSubject) = await makeViewModel()
        let deviceId = UUID().uuidString
        dataDeviceIdSubject.yield(deviceId)
        #expect(await waitUntil { sut.dataDeviceId != nil })
        let before = sut.trendWindowEnd
        let callsBefore = graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotCallsCount

        await sut.pageTrend(direction: .next)

        #expect(sut.trendWindowEnd == before)
        #expect(
            graphSeriesUseCase
                .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotCallsCount
                == callsBefore
        )
    }

    @Test
    func pagingStopsAfterAnEmptyPagedWindow() async {
        let (sut, _, graphSeriesUseCase, _, dataDeviceIdSubject) = await makeViewModel()
        let deviceId = UUID().uuidString
        dataDeviceIdSubject.yield(deviceId)
        #expect(await waitUntil { sut.dataDeviceId != nil })
        // The paged window comes back empty — the history edge.
        graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReturnValue =
            GraphSeriesSnapshot(metric: .hrv, range: .month)

        await sut.pageTrend(direction: .previous)
        #expect(sut.trendPoints.isEmpty)
        let endAfterFirstPage = sut.trendWindowEnd

        await sut.pageTrend(direction: .previous)
        #expect(sut.trendWindowEnd == endAfterFirstPage)
    }

    private func makeViewModel() async -> (
        HrvDetailScreenViewModel,
        MyDayStatsUseCaseProtocolMock,
        GraphSeriesUseCaseProtocolMock,
        HrvNightSummaryUseCaseProtocolMock,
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
            GraphSeriesSnapshot(metric: .hrv, range: .day)
        let hrvNightSummaryUseCase = HrvNightSummaryUseCaseProtocolMock()
        let sut = HrvDetailScreenViewModel(
            stateUseCase: stateUseCase,
            myDayStatsUseCase: myDayStatsUseCase,
            graphSeriesUseCase: graphSeriesUseCase,
            hrvNightSummaryUseCase: hrvNightSummaryUseCase
        )
        #expect(await dataDeviceIdSubject.waitForSubscription())
        return (sut, myDayStatsUseCase, graphSeriesUseCase, hrvNightSummaryUseCase, dataDeviceIdSubject)
    }
}
