import Combine
import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct SleepDetailScreenViewModelTests {
    @Test
    func monthlyBarsAggregatesSessionsPerCalendarMonth() throws {
        let (sut, _, _) = makeViewModel()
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
        let marchBar = try #require(bars.first { $0.id == calendar.startOfDay(for: march) })
        #expect(marchBar.deep == 5_400)
        #expect(marchBar.light == 10_800)
        #expect(marchBar.rem == 8_100)
        #expect(marchBar.awake == 900)
        let aprilBar = try #require(bars.first { $0.id == calendar.startOfDay(for: april) })
        #expect(aprilBar.deep == 900)
        #expect(aprilBar.total == 900 + 1_800 + 1_350 + 150)
    }

    @Test
    func stageAveragesAveragesStageDurations() {
        let (sut, _, _) = makeViewModel()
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
    func averageInBedUsesEndDateWhenPresent() {
        let (sut, _, _) = makeViewModel()
        let start = Date()
        let end = start.addingTimeInterval(8 * 3_600)
        let session = makeSession(startDate: start, endDate: end, deep: 1, light: 1, rem: 1, awake: 1)

        #expect(sut.averageInBed(sessions: [session]) == 8 * 3_600)
    }

    @Test
    func averageInBedFallsBackToStageSumWithoutEndDate() {
        let (sut, _, _) = makeViewModel()
        let session = makeSession(startDate: Date(), endDate: nil, deep: 3_600, light: 7_200, rem: 5_400, awake: 600)

        #expect(sut.averageInBed(sessions: [session]) == 3_600 + 7_200 + 5_400 + 600)
    }

    @Test
    func averageAsleepExcludesAwakeTime() {
        let (sut, _, _) = makeViewModel()
        let session = makeSession(startDate: Date(), endDate: nil, deep: 3_600, light: 7_200, rem: 5_400, awake: 600)

        #expect(sut.averageAsleep(sessions: [session]) == 3_600 + 7_200 + 5_400)
    }

    @Test
    func sleepBarsCreateOneBarPerSessionOutsideYearRange() {
        let (sut, _, _) = makeViewModel()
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
    func sleepBarsUseMonthlyAggregationInYearRange() throws {
        let (sut, _, _) = makeViewModel()
        sut.selectedRange = .year
        let calendar = Calendar.current
        let march = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 10)))
        let sessions = [
            makeSession(startDate: march, endDate: nil, deep: 3_600, light: 7_200, rem: 5_400, awake: 600),
        ]

        let bars = sut.sleepBars(sessions: sessions)

        #expect(bars.count == 1)
        #expect(bars[0].id == calendar.startOfDay(for: march))
    }

    @Test
    func blocksFilterStageEventsAndPositionThemAlongTheTimeline() {
        let (sut, _, _) = makeViewModel()
        let nightStart = Date()
        let span: TimeInterval = 8 * 3_600
        let remStart = nightStart.addingTimeInterval(2 * 3_600)
        let remEnd = remStart.addingTimeInterval(1_800)
        let deepStart = nightStart.addingTimeInterval(4 * 3_600)
        let deepEnd = deepStart.addingTimeInterval(3_600)
        sut.series = GraphSeriesSnapshot(
            metric: .sleep,
            range: .day,
            sleepStageEvents: [
                MyDayStatsSnapshot.SleepStageEvent(startDate: remStart, endDate: remEnd, stage: "rem"),
                MyDayStatsSnapshot.SleepStageEvent(startDate: deepStart, endDate: deepEnd, stage: "deep"),
            ]
        )

        let blocks = sut.blocks(for: "rem", nightStart: nightStart, span: span, width: 800)

        #expect(blocks.count == 1)
        #expect(blocks[0].event.stage == "rem")
        #expect(blocks[0].x == 2 * 3_600 / span * 800)
        #expect(blocks[0].width == 1_800 / span * 800)
    }

    @Test
    func hourTicksReturnHourBoundariesWithinTheNight() throws {
        let (sut, _, _) = makeViewModel()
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
    func blockCaptionShowsStageTitleAndTimeRange() {
        let (sut, _, _) = makeViewModel()
        let start = Date()
        let end = start.addingTimeInterval(1_800)
        let block = StageBlock(
            event: MyDayStatsSnapshot.SleepStageEvent(startDate: start, endDate: end, stage: "rem"),
            x: 0,
            width: 10
        )

        let caption = sut.blockCaption(block)

        #expect(
            caption == "REM · \(DateFormatters.timeOfDay(start)) – \(DateFormatters.timeOfDay(end))"
        )
    }

    @Test
    func barCaptionShowsDateAndStageDurations() {
        let (sut, _, _) = makeViewModel()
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
        let (sut, graphSeriesUseCase, dataDeviceIdSubject) = makeViewModel()
        let deviceId = UUID().uuidString
        let snapshot = GraphSeriesSnapshot(metric: .sleep, range: .day)
        graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReturnValue =
            snapshot

        // No device is ever connected: the fallback data device id drives
        // the load while disconnected.
        dataDeviceIdSubject.send(deviceId)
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
        let (sut, _, _) = makeViewModel()
        sut.series = GraphSeriesSnapshot(metric: .sleep, range: .day)

        await sut.load()

        #expect(sut.series == nil)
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

    private func makeViewModel() -> (
        SleepDetailScreenViewModel,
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
        let graphSeriesUseCase = GraphSeriesUseCaseProtocolMock()
        graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReturnValue =
            GraphSeriesSnapshot(metric: .sleep, range: .day)
        let sut = SleepDetailScreenViewModel(
            stateUseCase: stateUseCase,
            graphSeriesUseCase: graphSeriesUseCase
        )
        return (sut, graphSeriesUseCase, dataDeviceIdSubject)
    }
}
