import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct SleepDetailScreenViewModelTests {
    @Test
    func monthlyBarsAggregatesSessionsPerCalendarMonth() async throws {
        let (sut, _, _) = await makeViewModel()
        let calendar = Calendar.current
        let march = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 10)))
        let marchEnd = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 20)))
        let april = try #require(calendar.date(from: DateComponents(year: 2026, month: 4, day: 5)))
        let sessions = [
            makeSession(startDate: march, endDate: marchEnd, deep: 3_600, light: 7_200, rem: 5_400, awake: 600),
            makeSession(startDate: marchEnd, endDate: nil, deep: 1_800, light: 3_600, rem: 2_700, awake: 300),
            makeSession(startDate: april, endDate: nil, deep: 900, light: 1_800, rem: 1_350, awake: 150),
        ]

        let bars = sut.monthlyBars(sessions: sessions)

        #expect(bars.count == 2)
        // Monthly bars use month-start ids (one bar per calendar month).
        let marchMonth = try #require(calendar.date(from: DateComponents(year: 2026, month: 3)))
        let aprilMonth = try #require(calendar.date(from: DateComponents(year: 2026, month: 4)))
        let marchBar = try #require(bars.first { $0.id == marchMonth })
        #expect(marchBar.deep == 5_400)
        #expect(marchBar.light == 10_800)
        #expect(marchBar.rem == 8_100)
        #expect(marchBar.awake == 900)
        let aprilBar = try #require(bars.first { $0.id == aprilMonth })
        #expect(aprilBar.deep == 900)
        #expect(aprilBar.total == 900 + 1_800 + 1_350 + 150)
    }

    @Test
    func stageAveragesAveragesStageDurations() async {
        let (sut, _, _) = await makeViewModel()
        let sessions = [
            makeSession(startDate: Date(), endDate: nil, deep: 3_600, light: 7_200, rem: 5_400, awake: 600),
            makeSession(startDate: Date(), endDate: nil, deep: 1_800, light: 3_600, rem: 2_700, awake: 300),
        ]

        let averages = sut.stageAverages(sessions: sessions)

        #expect(averages.deep == 2_700)
        #expect(averages.core == 5_400)
        #expect(averages.rem == 4_050)
        #expect(averages.awake == 450)
    }

    @Test
    func averageInBedUsesEndDateWhenPresent() async {
        let (sut, _, _) = await makeViewModel()
        let start = Date()
        let end = start.addingTimeInterval(8 * 3_600)
        let session = makeSession(startDate: start, endDate: end, deep: 1, light: 1, rem: 1, awake: 1)

        #expect(sut.averageInBed(sessions: [session]) == 8 * 3_600)
    }

    @Test
    func averageInBedFallsBackToStageSumWithoutEndDate() async {
        let (sut, _, _) = await makeViewModel()
        let session = makeSession(startDate: Date(), endDate: nil, deep: 3_600, light: 7_200, rem: 5_400, awake: 600)

        #expect(sut.averageInBed(sessions: [session]) == 3_600 + 7_200 + 5_400 + 600)
    }

    @Test
    func averageAsleepExcludesAwakeTime() async {
        let (sut, _, _) = await makeViewModel()
        let session = makeSession(startDate: Date(), endDate: nil, deep: 3_600, light: 7_200, rem: 5_400, awake: 600)

        #expect(sut.averageAsleep(sessions: [session]) == 3_600 + 7_200 + 5_400)
    }

    @Test
    func sleepBarsCreateOneBarPerSessionOutsideYearRange() async {
        let (sut, _, _) = await makeViewModel()
        sut.selectedRange = .week
        let sessions = [
            makeSession(startDate: Date(), endDate: nil, deep: 3_600, light: 7_200, rem: 5_400, awake: 600),
            makeSession(startDate: Date(), endDate: nil, deep: 1_800, light: 3_600, rem: 2_700, awake: 300),
        ]

        let bars = sut.sleepBars(sessions: sessions)

        #expect(bars.count == 2)
        #expect(bars[0].deep == 3_600)
        #expect(bars[1].deep == 1_800)
    }

    @Test
    func sleepBarsUseMonthlyAggregationInYearRange() async throws {
        let (sut, _, _) = await makeViewModel()
        sut.selectedRange = .year
        let calendar = Calendar.current
        let march = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 10)))
        let sessions = [
            makeSession(startDate: march, endDate: nil, deep: 3_600, light: 7_200, rem: 5_400, awake: 600),
        ]

        let bars = sut.sleepBars(sessions: sessions)

        #expect(bars.count == 1)
        let marchMonth = try #require(calendar.date(from: DateComponents(year: 2026, month: 3)))
        #expect(bars[0].id == marchMonth)
    }

    @Test
    func stageSegmentsSortsUnsortedEventsAscending() async {
        let (sut, _, _) = await makeViewModel()
        let nightStart = Date()
        let nightEnd = nightStart.addingTimeInterval(8 * 3_600)
        let later = makeEvent(
            startDate: nightStart.addingTimeInterval(4 * 3_600),
            endDate: nightStart.addingTimeInterval(5 * 3_600),
            stage: "deep"
        )
        let earlier = makeEvent(
            startDate: nightStart.addingTimeInterval(1 * 3_600),
            endDate: nightStart.addingTimeInterval(2 * 3_600),
            stage: "rem"
        )
        sut.series = GraphSeriesSnapshot(
            metric: .sleep,
            range: .day,
            sleepStageEvents: [later, earlier]
        )

        let segments = sut.stageSegments(nightStart: nightStart, nightEnd: nightEnd)

        #expect(segments.count == 2)
        #expect(segments[0].event.startDate == earlier.startDate)
        #expect(segments[1].event.startDate == later.startDate)
    }

    @Test
    func stageSegmentsMapsStagesToChartLevels() async {
        let (sut, _, _) = await makeViewModel()
        let nightStart = Date()
        let nightEnd = nightStart.addingTimeInterval(8 * 3_600)
        sut.series = GraphSeriesSnapshot(
            metric: .sleep,
            range: .day,
            sleepStageEvents: [
                makeEvent(startDate: nightStart, endDate: nightStart.addingTimeInterval(3_600), stage: "awake"),
                makeEvent(
                    startDate: nightStart.addingTimeInterval(3_600),
                    endDate: nightStart.addingTimeInterval(2 * 3_600),
                    stage: "rem"
                ),
                makeEvent(
                    startDate: nightStart.addingTimeInterval(2 * 3_600),
                    endDate: nightStart.addingTimeInterval(5 * 3_600),
                    stage: "light"
                ),
                makeEvent(startDate: nightStart.addingTimeInterval(5 * 3_600), endDate: nightEnd, stage: "deep"),
            ]
        )

        let segments = sut.stageSegments(nightStart: nightStart, nightEnd: nightEnd)

        #expect(segments.map(\.level) == [3, 2, 1, 0])
    }

    @Test
    func stageSegmentsSkipsUnknownStageStrings() async {
        let (sut, _, _) = await makeViewModel()
        let nightStart = Date()
        let nightEnd = nightStart.addingTimeInterval(8 * 3_600)
        sut.series = GraphSeriesSnapshot(
            metric: .sleep,
            range: .day,
            sleepStageEvents: [
                makeEvent(startDate: nightStart, endDate: nightStart.addingTimeInterval(3_600), stage: "deep"),
                makeEvent(
                    startDate: nightStart.addingTimeInterval(3_600),
                    endDate: nightStart.addingTimeInterval(2 * 3_600),
                    stage: "light sleeping"
                ),
            ]
        )

        let segments = sut.stageSegments(nightStart: nightStart, nightEnd: nightEnd)

        #expect(segments.count == 1)
        #expect(segments[0].event.stage == "deep")
    }

    @Test
    func stageSegmentsClipsOverlappingEvents() async {
        let (sut, _, _) = await makeViewModel()
        let nightStart = Date()
        let nightEnd = nightStart.addingTimeInterval(8 * 3_600)
        sut.series = GraphSeriesSnapshot(
            metric: .sleep,
            range: .day,
            sleepStageEvents: [
                makeEvent(
                    startDate: nightStart.addingTimeInterval(3_600),
                    endDate: nightStart.addingTimeInterval(3 * 3_600),
                    stage: "deep"
                ),
                makeEvent(
                    startDate: nightStart.addingTimeInterval(2 * 3_600),
                    endDate: nightStart.addingTimeInterval(4 * 3_600),
                    stage: "rem"
                ),
            ]
        )

        let segments = sut.stageSegments(nightStart: nightStart, nightEnd: nightEnd)

        #expect(segments.count == 2)
        // The overlapping rem event starts where the deep event ends, so
        // segments never overlap.
        #expect(segments[0].event.endDate == nightStart.addingTimeInterval(3 * 3_600))
        #expect(segments[1].event.startDate == nightStart.addingTimeInterval(3 * 3_600))
        #expect(segments[1].event.endDate == nightStart.addingTimeInterval(4 * 3_600))
    }

    @Test
    func stageSegmentsFiltersToTheGivenWindow() async {
        let (sut, _, _) = await makeViewModel()
        let nightStart = Date()
        let windowStart = nightStart.addingTimeInterval(2 * 3_600)
        let windowEnd = nightStart.addingTimeInterval(4 * 3_600)
        sut.series = GraphSeriesSnapshot(
            metric: .sleep,
            range: .day,
            sleepStageEvents: [
                makeEvent(startDate: nightStart, endDate: nightStart.addingTimeInterval(3 * 3_600), stage: "rem"),
                makeEvent(
                    startDate: nightStart.addingTimeInterval(5 * 3_600),
                    endDate: nightStart.addingTimeInterval(6 * 3_600),
                    stage: "deep"
                ),
            ]
        )

        let segments = sut.stageSegments(nightStart: windowStart, nightEnd: windowEnd)

        // The rem event is clipped to the window start; the deep event lies
        // fully outside the window and is dropped.
        #expect(segments.count == 1)
        #expect(segments[0].event.startDate == windowStart)
        #expect(segments[0].event.endDate == nightStart.addingTimeInterval(3 * 3_600))
    }

    @Test
    func hourTicksReturnHourBoundariesWithinTheNight() async throws {
        let (sut, _, _) = await makeViewModel()
        let calendar = Calendar.current
        let nightStart = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: 23, minute: 30))
        )
        let nightEnd = nightStart.addingTimeInterval(3 * 3_600)

        let ticks = sut.hourTicks(nightStart: nightStart, nightEnd: nightEnd)

        #expect(ticks.count == 3)
        #expect(calendar.component(.hour, from: ticks[0]) == 0)
        #expect(calendar.component(.hour, from: ticks[2]) == 2)
    }

    @Test
    func segmentCaptionShowsStageTitleAndTimeRange() async {
        let (sut, _, _) = await makeViewModel()
        let start = Date()
        let end = start.addingTimeInterval(1_800)
        let segment = StageSegment(
            event: makeEvent(startDate: start, endDate: end, stage: "rem"),
            level: 2
        )

        let caption = sut.segmentCaption(segment)

        #expect(
            caption == "REM · \(DateFormatters.timeOfDay(start)) – \(DateFormatters.timeOfDay(end))"
        )
    }

    @Test
    func barCaptionShowsDateAndStageDurations() async {
        let (sut, _, _) = await makeViewModel()
        sut.selectedRange = .week
        let bar = SleepBar(
            id: Date(),
            label: "Mon",
            deep: 3_600,
            light: 7_200,
            rem: 5_400,
            awake: 600
        )

        let caption = sut.barCaption(bar)

        #expect(
            caption == "\(DateFormatters.barCaptionDay(bar.id)) · deep 1h 00m · light 2h 00m · rem 1h 30m · awake 10m"
        )
    }

    @Test
    func loadLoadsSleepSeriesForDataDeviceWithoutConnection() async {
        let (sut, graphSeriesUseCase, dataDeviceIdSubject) = await makeViewModel()
        let deviceId = UUID().uuidString
        let snapshot = GraphSeriesSnapshot(metric: .sleep, range: .day)
        graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReturnValue =
            snapshot

        // No device is ever connected: the fallback data device id drives
        // the load while disconnected.
        dataDeviceIdSubject.yield(deviceId)
        #expect(await waitUntil { sut.dataDeviceId == deviceId })
        await sut.load()

        #expect(sut.series == snapshot)
        let requests = graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReceivedInvocations
        #expect(requests.count == 1)
        #expect(requests[0].deviceId == deviceId)
        #expect(requests[0].metric == .sleep)
    }

    @Test
    func loadWithoutDataDeviceClearsSeries() async {
        let (sut, _, _) = await makeViewModel()
        sut.series = GraphSeriesSnapshot(metric: .sleep, range: .day)

        await sut.load()

        #expect(sut.series == nil)
    }

    private func makeEvent(
        startDate: Date,
        endDate: Date,
        stage: String
    ) -> MyDayStatsSnapshot.SleepStageEvent {
        MyDayStatsSnapshot.SleepStageEvent(startDate: startDate, endDate: endDate, stage: stage)
    }

    private func makeSession(
        startDate: Date,
        endDate: Date?,
        deep: TimeInterval,
        light: TimeInterval,
        rem: TimeInterval,
        awake: TimeInterval
    ) -> MyDayStatsSnapshot.SleepSession {
        MyDayStatsSnapshot.SleepSession(
            startDate: startDate,
            endDate: endDate,
            deepDuration: deep,
            lightDuration: light,
            remDuration: rem,
            awakeDuration: awake,
            overallScore: nil
        )
    }

    private func makeViewModel() async -> (
        SleepDetailScreenViewModel,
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
            GraphSeriesSnapshot(metric: .sleep, range: .day)
        let sut = SleepDetailScreenViewModel(
            stateUseCase: stateUseCase,
            graphSeriesUseCase: graphSeriesUseCase
        )
        #expect(await dataDeviceIdSubject.waitForSubscription())
        return (sut, graphSeriesUseCase, dataDeviceIdSubject)
    }
}
