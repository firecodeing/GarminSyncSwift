import Foundation
import Testing
@testable import Domain
@testable import Presentation

@MainActor
struct SleepDetailScreenViewModelTests {
    @Test
    func monthlyBarsAggregatesSessionsPerCalendarMonth() async throws {
        let (sut, _, _, _) = await makeViewModel()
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
        let (sut, _, _, _) = await makeViewModel()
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
        let (sut, _, _, _) = await makeViewModel()
        let start = Date()
        let end = start.addingTimeInterval(8 * 3_600)
        let session = makeSession(startDate: start, endDate: end, deep: 1, light: 1, rem: 1, awake: 1)

        #expect(sut.averageInBed(sessions: [session]) == 8 * 3_600)
    }

    @Test
    func averageInBedFallsBackToStageSumWithoutEndDate() async {
        let (sut, _, _, _) = await makeViewModel()
        let session = makeSession(startDate: Date(), endDate: nil, deep: 3_600, light: 7_200, rem: 5_400, awake: 600)

        #expect(sut.averageInBed(sessions: [session]) == 3_600 + 7_200 + 5_400 + 600)
    }

    @Test
    func averageAsleepExcludesAwakeTime() async {
        let (sut, _, _, _) = await makeViewModel()
        let session = makeSession(startDate: Date(), endDate: nil, deep: 3_600, light: 7_200, rem: 5_400, awake: 600)

        #expect(sut.averageAsleep(sessions: [session]) == 3_600 + 7_200 + 5_400)
    }

    @Test
    func sleepBarsCreateOneBarPerSessionOutsideYearRange() async {
        let (sut, _, _, _) = await makeViewModel()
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
        let (sut, _, _, _) = await makeViewModel()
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
    func barCaptionShowsDateAndStageDurations() async {
        let (sut, _, _, _) = await makeViewModel()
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

    // MARK: - Day loading and navigation (AC-D3/AC-D11)

    @Test
    func loadDayLoadsTheSelectedNightsSessionAndStageEvents() async {
        let (sut, _, repository, dataDeviceIdSubject) = await makeViewModel()
        let deviceId = UUID().uuidString
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let nightStart = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        let night = makeSession(
            startDate: nightStart,
            endDate: today.addingTimeInterval(6 * 3_600),
            deep: 3_600,
            light: 7_200,
            rem: 5_400,
            awake: 600
        )
        repository.recentSleepSessionsDeviceIdStringSinceDateMyDayStatsSnapshotSleepSessionReturnValue = [night]
        repository.latestSleepAssessmentDeviceIdStringMyDayStatsSnapshotSleepAssessmentReturnValue =
            MyDayStatsSnapshot.SleepAssessment(
                overallScore: 84,
                deepScore: nil,
                lightScore: nil,
                remScore: nil,
                awakeScore: nil
            )
        repository
            .sleepStageEventsDeviceIdStringSessionMyDayStatsSnapshotSleepSessionMyDayStatsSnapshotSleepStageEventReturnValue =
            [
                makeStageEvent(startDate: nightStart, endDate: nightStart.addingTimeInterval(3_600), stage: "deep"),
            ]

        dataDeviceIdSubject.yield(deviceId)
        #expect(await waitUntil { sut.dataDeviceId == deviceId })
        await sut.load()

        #expect(sut.nightSession == night)
        #expect(sut.nightStageEvents.count == 1)
        #expect(sut.recentSessions == [night])
        #expect(sut.sleepAssessment?.overallScore == 84)
        #expect(sut.scoreValue == "84")
    }

    @Test
    func loadRangeLoadsTheGraphSeriesForNonDayRanges() async {
        let (sut, graphSeriesUseCase, _, dataDeviceIdSubject) = await makeViewModel()
        sut.selectedRange = .week
        let deviceId = UUID().uuidString
        let snapshot = GraphSeriesSnapshot(metric: .sleep, range: .week)
        graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReturnValue =
            snapshot

        dataDeviceIdSubject.yield(deviceId)
        #expect(await waitUntil { sut.dataDeviceId == deviceId })
        await sut.load()

        #expect(sut.series == snapshot)
        let requests = graphSeriesUseCase
            .executeDeviceIdStringMetricGraphSeriesSnapshotMetricRangeGraphRangeNowDateGraphSeriesSnapshotReceivedInvocations
        #expect(requests.count == 1)
        #expect(requests[0].deviceId == deviceId)
        #expect(requests[0].metric == .sleep)
        #expect(requests[0].range == .week)
    }

    @Test
    func loadForSelectsTheNightsSessionOfTheNavigatedDate() async {
        let (sut, _, repository, dataDeviceIdSubject) = await makeViewModel()
        let deviceId = UUID().uuidString
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        // The night of two days ago: started the evening before, spans
        // its midnight.
        let nightDay = calendar.date(byAdding: .day, value: -2, to: today) ?? today
        let nightStart = calendar.date(byAdding: .day, value: -1, to: nightDay) ?? nightDay
        let navigatedNight = makeSession(
            startDate: nightStart,
            endDate: nightDay.addingTimeInterval(6 * 3_600),
            deep: 3_600,
            light: 7_200,
            rem: 5_400,
            awake: 600
        )
        // A different night must not be picked.
        let otherNight = makeSession(
            startDate: calendar.date(byAdding: .day, value: -4, to: today) ?? today,
            endDate: calendar.date(byAdding: .day, value: -3, to: today) ?? today,
            deep: 1_800,
            light: 3_600,
            rem: 2_700,
            awake: 300
        )
        repository.recentSleepSessionsDeviceIdStringSinceDateMyDayStatsSnapshotSleepSessionReturnValue = [
            otherNight,
            navigatedNight,
        ]
        repository
            .sleepStageEventsDeviceIdStringSessionMyDayStatsSnapshotSleepSessionMyDayStatsSnapshotSleepStageEventReturnValue =
            []

        dataDeviceIdSubject.yield(deviceId)
        #expect(await waitUntil { sut.dataDeviceId == deviceId })
        await sut.load(for: nightDay)

        #expect(sut.selectedDate == nightDay)
        #expect(sut.nightSession == navigatedNight)
    }

    @Test
    func loadForClampsAtToday() async {
        let (sut, _, _, dataDeviceIdSubject) = await makeViewModel()
        dataDeviceIdSubject.yield(UUID().uuidString)
        #expect(await waitUntil { sut.dataDeviceId != nil })
        let future = Date().addingTimeInterval(3 * 24 * 3_600)

        await sut.load(for: future)

        #expect(Calendar.current.isDate(sut.selectedDate, inSameDayAs: Date()))
        #expect(sut.canGoNext == false)
    }

    @Test
    func loadForClampsAtTheWindowStart() async {
        let (sut, _, _, dataDeviceIdSubject) = await makeViewModel()
        dataDeviceIdSubject.yield(UUID().uuidString)
        #expect(await waitUntil { sut.dataDeviceId != nil })
        let longAgo = Date().addingTimeInterval(-400 * 24 * 3_600)

        await sut.load(for: longAgo)

        #expect(sut.selectedDate == sut.navigationWindowStart)
        #expect(sut.canGoPrevious == false)
    }

    @Test
    func navigatedDayWithoutSessionRendersTheEmptyState() async {
        let (sut, _, repository, dataDeviceIdSubject) = await makeViewModel()
        let deviceId = UUID().uuidString
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        // A session from a different night only — nothing spans the
        // selected day's midnight.
        repository.recentSleepSessionsDeviceIdStringSinceDateMyDayStatsSnapshotSleepSessionReturnValue = [
            makeSession(
                startDate: calendar.date(byAdding: .day, value: -10, to: today) ?? today,
                endDate: calendar.date(byAdding: .day, value: -9, to: today) ?? today,
                deep: 3_600,
                light: 7_200,
                rem: 5_400,
                awake: 600
            ),
        ]

        dataDeviceIdSubject.yield(deviceId)
        #expect(await waitUntil { sut.dataDeviceId == deviceId })
        await sut.load(for: today)

        #expect(sut.nightSession == nil)
        #expect(sut.nightStageEvents.isEmpty)
        #expect(sut.asleepValue == "—")
        #expect(sut.scoreValue == "—")
        #expect(sut.stripSegments.isEmpty)
        #expect(sut.sleepInsight == nil)
    }

    @Test
    func vsAverageValueShowsTheSignedDelta() async {
        let (sut, _, _, _) = await makeViewModel()
        let start = Date()
        // The selected night: 8 h asleep. The other nights average
        // 7 h 30 m → +30 min.
        let night = makeSession(startDate: start, endDate: nil, deep: 3_600, light: 14_400, rem: 10_800, awake: 600)
        sut.nightSession = night
        sut.recentSessions = [
            night,
            makeSession(
                startDate: start.addingTimeInterval(-86_400),
                endDate: nil,
                deep: 3_600,
                light: 13_500,
                rem: 9_900,
                awake: 600
            ),
            makeSession(
                startDate: start.addingTimeInterval(-172_800),
                endDate: nil,
                deep: 3_600,
                light: 13_500,
                rem: 9_900,
                awake: 600
            ),
        ]

        #expect(sut.vsAverageValue == "+30 min")
    }

    @Test
    func vsAverageValueIsNegativeWhenBelowAverage() async {
        let (sut, _, _, _) = await makeViewModel()
        let start = Date()
        let night = makeSession(startDate: start, endDate: nil, deep: 1_800, light: 7_200, rem: 5_400, awake: 600)
        sut.nightSession = night
        sut.recentSessions = [
            night,
            makeSession(
                startDate: start.addingTimeInterval(-86_400),
                endDate: nil,
                deep: 3_600,
                light: 14_400,
                rem: 10_800,
                awake: 600
            ),
        ]

        // Night asleep 14,400 s vs the other night's 28,800 s
        // → −14,400 s = −240 min.
        #expect(sut.vsAverageValue == "-240 min")
    }

    @Test
    func vsAverageValueIsNilWithoutHistory() async {
        let (sut, _, _, _) = await makeViewModel()
        let start = Date()
        let night = makeSession(startDate: start, endDate: nil, deep: 3_600, light: 7_200, rem: 5_400, awake: 600)
        sut.nightSession = night
        sut.recentSessions = [night]

        #expect(sut.vsAverageValue == nil)
    }

    @Test
    func bedtimeVariationValueFollowsTheRegularityComputation() async {
        let (sut, _, repository, dataDeviceIdSubject) = await makeViewModel()
        let deviceId = UUID().uuidString
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        // Twelve nights alternating 22:00 and 01:00 starts: population
        // std dev 630 minutes, above the 90-minute requirement.
        let sessions = (0..<12).map { index -> MyDayStatsSnapshot.SleepSession in
            let night = calendar.date(byAdding: .day, value: -index, to: today) ?? today
            let offset = index % 2 == 0 ? 22.0 * 3_600 : 3_600
            return makeSession(
                startDate: night.addingTimeInterval(offset),
                endDate: nil,
                deep: 3_600,
                light: 7_200,
                rem: 5_400,
                awake: 600
            )
        }
        repository.recentSleepSessionsDeviceIdStringSinceDateMyDayStatsSnapshotSleepSessionReturnValue = sessions

        dataDeviceIdSubject.yield(deviceId)
        #expect(await waitUntil { sut.dataDeviceId == deviceId })
        await sut.load()

        #expect(sut.sleepRegularity != nil)
        #expect(sut.bedtimeVariationValue == "±630 min")
    }

    @Test
    func bedtimeVariationValueIsEmDashBelowTheNightRequirement() async {
        let (sut, _, repository, dataDeviceIdSubject) = await makeViewModel()
        let deviceId = UUID().uuidString
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        // Five nights is below the ten-night requirement.
        repository.recentSleepSessionsDeviceIdStringSinceDateMyDayStatsSnapshotSleepSessionReturnValue = (0..<5)
            .map { index in
                let night = calendar.date(byAdding: .day, value: -index, to: today) ?? today
                return makeSession(
                    startDate: night.addingTimeInterval(22.0 * 3_600),
                    endDate: nil,
                    deep: 3_600,
                    light: 7_200,
                    rem: 5_400,
                    awake: 600
                )
            }

        dataDeviceIdSubject.yield(deviceId)
        #expect(await waitUntil { sut.dataDeviceId == deviceId })
        await sut.load()

        #expect(sut.sleepRegularity == nil)
        #expect(sut.bedtimeVariationValue == "—")
    }

    @Test
    func stageDistributionSumsDurationsAndShares() async {
        let (sut, _, _, _) = await makeViewModel()
        let start = Date()
        sut.nightStageEvents = [
            makeStageEvent(startDate: start, endDate: start.addingTimeInterval(3_600), stage: "deep"),
            makeStageEvent(
                startDate: start.addingTimeInterval(3_600),
                endDate: start.addingTimeInterval(10_800),
                stage: "light"
            ),
            makeStageEvent(
                startDate: start.addingTimeInterval(10_800),
                endDate: start.addingTimeInterval(14_400),
                stage: "rem"
            ),
            makeStageEvent(
                startDate: start.addingTimeInterval(14_400),
                endDate: start.addingTimeInterval(15_000),
                stage: "awake"
            ),
            makeStageEvent(
                startDate: start.addingTimeInterval(15_000),
                endDate: start.addingTimeInterval(15_600),
                stage: "unknown"
            ),
        ]

        let distribution = sut.stageDistribution

        #expect(distribution.map(\.stage) == [.deep, .light, .rem, .awake])
        #expect(distribution[0].duration == 3_600)
        #expect(distribution[1].duration == 7_200)
        #expect(distribution[2].duration == 3_600)
        #expect(distribution[3].duration == 600)
        // Shares of the 15,000 s known-stage total.
        #expect(distribution[0].share == 3_600.0 / 15_000.0)
        #expect(distribution[1].share == 7_200.0 / 15_000.0)
        let shareSum = distribution.reduce(0.0) { $0 + $1.share }
        #expect(abs(shareSum - 1) < 0.0001)
    }

    @Test
    func stripCaptionShowsStageAndTimeRange() async {
        let (sut, _, _, _) = await makeViewModel()
        let start = Date()
        let end = start.addingTimeInterval(1_800)
        let segment = SleepStageStripView.Segment(
            stage: .rem,
            start: start,
            end: end
        )

        #expect(
            sut.stripCaption(for: segment)
                == "REM · \(DateFormatters.timeOfDay(start)) – \(DateFormatters.timeOfDay(end))"
        )
    }

    @Test
    func weekTakeawayNamesTheWeakestNightBelowAverage() async throws {
        let (sut, _, _, _) = await makeViewModel()
        let start = Date()
        let calendar = Calendar.current
        let sessions = [
            makeSession(startDate: start, endDate: nil, deep: 3_600, light: 14_400, rem: 10_800, awake: 600),
            makeSession(
                startDate: start.addingTimeInterval(-86_400),
                endDate: nil,
                deep: 3_600,
                light: 14_400,
                rem: 10_800,
                awake: 600
            ),
            // Weakest night: 4 h asleep — 4 h below the 8 h average.
            makeSession(
                startDate: calendar.date(byAdding: .day, value: -2, to: start) ?? start,
                endDate: nil,
                deep: 1_800,
                light: 7_200,
                rem: 3_600,
                awake: 600
            ),
        ]

        let takeaway = try #require(sut.weekTakeaway(sessions: sessions))
        #expect(takeaway.contains("min below your average"))
        #expect(takeaway.contains("180"))
    }

    @Test
    func weekTakeawayIsNilWhenNightsAreEven() async {
        let (sut, _, _, _) = await makeViewModel()
        let start = Date()
        let sessions = (0..<3).map { index in
            makeSession(
                startDate: start.addingTimeInterval(-Double(index) * 86_400),
                endDate: nil,
                deep: 3_600,
                light: 14_400,
                rem: 10_800,
                awake: 600
            )
        }

        #expect(sut.weekTakeaway(sessions: sessions) == nil)
        #expect(sut.weekTakeaway(sessions: []) == nil)
    }

    @Test
    func sleepInsightFollowsTheDeepEarlyRemLatePattern() async {
        let (sut, _, _, _) = await makeViewModel()
        let nightStart = Date(timeIntervalSince1970: 1_772_000_000)
        let hour = 3_600.0
        // Deep sleep in the first half, REM in the second half of an
        // 8-hour night.
        sut.nightStageEvents = [
            makeStageEvent(startDate: nightStart, endDate: nightStart.addingTimeInterval(2 * hour), stage: "deep"),
            makeStageEvent(
                startDate: nightStart.addingTimeInterval(2 * hour),
                endDate: nightStart.addingTimeInterval(5 * hour),
                stage: "light"
            ),
            makeStageEvent(
                startDate: nightStart.addingTimeInterval(5 * hour),
                endDate: nightStart.addingTimeInterval(8 * hour),
                stage: "rem"
            ),
        ]

        #expect(sut.sleepInsight != nil)
        #expect(sut.sleepInsight?.contains("Deep sleep came early") == true)
    }

    @Test
    func sleepInsightIsNilWhenThePatternDoesNotHold() async {
        let (sut, _, _, _) = await makeViewModel()
        let nightStart = Date(timeIntervalSince1970: 1_772_000_000)
        let hour = 3_600.0
        // REM early, deep late — the pattern does not hold.
        sut.nightStageEvents = [
            makeStageEvent(startDate: nightStart, endDate: nightStart.addingTimeInterval(2 * hour), stage: "rem"),
            makeStageEvent(
                startDate: nightStart.addingTimeInterval(2 * hour),
                endDate: nightStart.addingTimeInterval(5 * hour),
                stage: "light"
            ),
            makeStageEvent(
                startDate: nightStart.addingTimeInterval(5 * hour),
                endDate: nightStart.addingTimeInterval(8 * hour),
                stage: "deep"
            ),
        ]

        #expect(sut.sleepInsight == nil)
    }

    @Test
    func scoreBadgeFollowsTheNightScore() async {
        let (sut, _, _, _) = await makeViewModel()
        let start = Date()

        func session(score: Int?) -> MyDayStatsSnapshot.SleepSession {
            MyDayStatsSnapshot.SleepSession(
                startDate: start,
                endDate: nil,
                deepDuration: 3_600,
                lightDuration: 7_200,
                remDuration: 5_400,
                awakeDuration: 600,
                overallScore: score
            )
        }

        sut.nightSession = session(score: 85)
        #expect(sut.scoreBadge?.text == "Good")
        #expect(sut.scoreBadge?.tint == .good)

        sut.nightSession = session(score: 70)
        #expect(sut.scoreBadge?.text == "Fair")
        #expect(sut.scoreBadge?.tint == .info)

        sut.nightSession = session(score: 50)
        #expect(sut.scoreBadge?.text == "Poor")
        #expect(sut.scoreBadge?.tint == .warn)

        sut.nightSession = nil
        sut.sleepAssessment = nil
        #expect(sut.scoreBadge == nil)
    }

    @Test
    func loadWithoutDataDeviceClearsEverything() async {
        let (sut, _, _, _) = await makeViewModel()
        sut.series = GraphSeriesSnapshot(metric: .sleep, range: .day)
        sut.nightSession = makeSession(startDate: Date(), endDate: nil, deep: 1, light: 1, rem: 1, awake: 1)
        sut.nightStageEvents = [makeStageEvent(
            startDate: Date(),
            endDate: Date().addingTimeInterval(60),
            stage: "deep"
        )]

        await sut.load()

        #expect(sut.series == nil)
        #expect(sut.nightSession == nil)
        #expect(sut.nightStageEvents.isEmpty)
        #expect(sut.recentSessions.isEmpty)
        #expect(sut.sleepRegularity == nil)
    }

    private func makeStageEvent(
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
        MyDayStatsRepositoryMock,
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
        let repository = MyDayStatsRepositoryMock()
        repository.recentSleepSessionsDeviceIdStringSinceDateMyDayStatsSnapshotSleepSessionReturnValue = []
        repository.latestSleepAssessmentDeviceIdStringMyDayStatsSnapshotSleepAssessmentReturnValue = nil
        repository
            .sleepStageEventsDeviceIdStringSessionMyDayStatsSnapshotSleepSessionMyDayStatsSnapshotSleepStageEventReturnValue =
            []
        let sut = SleepDetailScreenViewModel(
            stateUseCase: stateUseCase,
            graphSeriesUseCase: graphSeriesUseCase,
            myDayStatsRepository: repository
        )
        #expect(await dataDeviceIdSubject.waitForSubscription())
        return (sut, graphSeriesUseCase, repository, dataDeviceIdSubject)
    }
}
